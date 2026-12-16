import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/album.dart';
import '../models/track.dart';
import 'bridge.dart';

/// Owns the scanned media library and the permission state around it.
class MusicLibrary extends ChangeNotifier {
  List<Track> _tracks = const <Track>[];
  List<Album> _albums = const <Album>[];
  List<ArtistGroup> _artists = const <ArtistGroup>[];

  bool _loading = false;
  bool _checked = false;
  bool _permission = false;
  String? _error;

  List<Track> get tracks => _tracks;
  List<Album> get albums => _albums;
  List<ArtistGroup> get artists => _artists;
  bool get loading => _loading;

  /// True once the permission question has been answered at least once.
  bool get checked => _checked;
  bool get hasPermission => _permission;
  String? get error => _error;

  /// Reads the current permission, asks for it when missing, then scans.
  Future<void> bootstrap() async {
    try {
      _permission =
          await kMusicChannel.invokeMethod<bool>('hasMediaPermission') ?? false;
    } on PlatformException {
      _permission = false;
    } on MissingPluginException {
      _permission = false;
    }
    if (!_permission) {
      await requestPermission();
      return;
    }
    _checked = true;
    notifyListeners();
    if (_permission) await refresh();
  }

  Future<bool> requestPermission() async {
    bool granted;
    try {
      granted =
          await kMusicChannel.invokeMethod<bool>('requestMediaPermission') ??
              false;
    } on PlatformException {
      granted = false;
    } on MissingPluginException {
      granted = false;
    }
    _permission = granted;
    _checked = true;
    notifyListeners();
    if (granted) await refresh();
    return granted;
  }

  Future<List<Track>> importFromFiles() async {
    var imported = const <Track>[];
    _error = null;
    try {
      final raw = await kMusicChannel
              .invokeListMethod<Map<Object?, Object?>>('importAudioFiles') ??
          const <Map<Object?, Object?>>[];
      if (raw.isNotEmpty) {
        // Keep picker order for playback. The library remains alphabetical.
        imported = List.unmodifiable(
            raw.map(Track.fromMap).where((t) => t.uri.isNotEmpty));
        final byId = <String, Track>{
          for (final track in _tracks) track.id: track
        };
        for (final track in imported) {
          byId[track.id] = track;
        }
        final merged = byId.values.toList()
          ..sort((a, b) => _cmp(a.title, b.title));
        _tracks = List.unmodifiable(merged);
        _rebuildGroups();
      }
    } on PlatformException catch (e) {
      _error = e.message ?? e.code;
    } on MissingPluginException {
      _error = 'File import is not available in this build.';
    } catch (e) {
      _error = e.toString();
    }
    notifyListeners();
    return _error == null ? imported : const <Track>[];
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      final raw = await kMusicChannel
              .invokeListMethod<Map<Object?, Object?>>('scanSongs') ??
          const <Map<Object?, Object?>>[];
      final parsed =
          raw.map(Track.fromMap).where((t) => t.uri.isNotEmpty).toList();
      parsed.sort((a, b) => _cmp(a.title, b.title));
      _tracks = List.unmodifiable(parsed);
      _rebuildGroups();
    } on PlatformException catch (e) {
      _error = e.message ?? e.code;
    } on MissingPluginException {
      _error = 'The native media bridge is not available in this build.';
    } catch (e) {
      _error = e.toString();
    }

    _loading = false;
    notifyListeners();
  }

  Future<void> openSettings() async {
    try {
      await kMusicChannel.invokeMethod<void>('openSettings');
    } on PlatformException {
      // Nothing to do; the user can open settings manually.
    } on MissingPluginException {
      // No native host.
    }
  }

  void _rebuildGroups() {
    final byAlbum = <String, List<Track>>{};
    for (final track in _tracks) {
      byAlbum.putIfAbsent(track.albumKey, () => <Track>[]).add(track);
    }

    final albums = <Album>[];
    for (final entry in byAlbum.entries) {
      final list = entry.value;
      list.sort((a, b) => _cmp(a.title, b.title));
      final first = list.first;
      albums.add(
        Album(
          id: entry.key,
          name: first.album,
          artist: first.artist,
          artPath: list
              .map((t) => t.artPath)
              .firstWhere((p) => p != null, orElse: () => null),
          tracks: List.unmodifiable(list),
        ),
      );
    }
    albums.sort((a, b) => _cmp(a.name, b.name));
    _albums = List.unmodifiable(albums);

    final byArtist = <String, List<Track>>{};
    for (final track in _tracks) {
      byArtist
          .putIfAbsent(track.artist.toLowerCase(), () => <Track>[])
          .add(track);
    }

    final artists = <ArtistGroup>[];
    for (final list in byArtist.values) {
      final albumKeys = list.map((t) => t.albumKey).toSet();
      artists.add(
        ArtistGroup(
          name: list.first.artist,
          tracks: List.unmodifiable(list),
          albumCount: albumKeys.length,
          artPath: list
              .map((t) => t.artPath)
              .firstWhere((p) => p != null, orElse: () => null),
        ),
      );
    }
    artists.sort((a, b) => _cmp(a.name, b.name));
    _artists = List.unmodifiable(artists);
  }

  static int _cmp(String a, String b) =>
      a.toLowerCase().compareTo(b.toLowerCase());
}
