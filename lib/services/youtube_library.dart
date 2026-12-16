import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'bridge.dart';
import 'youtube_links.dart';

/// One canonical list or video, independent of the time and share token in
/// the pasted link. Only YouTube references and display metadata are saved.
class SavedYouTube {
  const SavedYouTube._(this.url, this.title, this.coverId);

  final Uri url;
  final String title;
  final String? coverId;
  String? get list => url.queryParameters['list'];
  String? get video => url.queryParameters['v'];
  bool get isPlaylist => list != null;

  static SavedYouTube parse(String text, {String? name, String? cover}) {
    final link = YouTubeLinks.parse(text);
    if (link == null) {
      throw const FormatException('Paste a YouTube playlist or video link.');
    }
    final list = link.queryParameters['list'];
    final video = link.queryParameters['v'];
    final url = list != null
        ? Uri.https(YouTubeLinks.host, '/playlist', {'list': list})
        : Uri.https(YouTubeLinks.host, '/watch', {'v': video!});
    final label = name?.trim() ?? '';
    final fallback = list == null ? 'Video · $video' : 'Playlist · $list';
    final validCover =
        cover != null && RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(cover);
    return SavedYouTube._(
        url,
        label.isEmpty || label.length > 200 ? fallback : label,
        validCover ? cover : video);
  }

  Map<String, String> toJson() => {
        'url': url.toString(),
        'title': title,
        if (coverId != null) 'cover': coverId!,
      };
}

/// Fetch a display name and cover without requiring a Data API key. Private
/// lists and offline saves can still be opened in the signed-in YouTube site.
Future<SavedYouTube> describeYouTube(SavedYouTube item) async {
  if (const {'WL', 'LL'}.contains(item.list)) return item;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    Future<SavedYouTube> fetch() async {
      final req = await client.getUrl(Uri.https(YouTubeLinks.host, '/oembed',
          {'url': item.url.toString(), 'format': 'json'}));
      req.followRedirects = false;
      final response = await req.close();
      if (response.statusCode != 200) return item;
      final bytes = BytesBuilder();
      await for (final chunk in response) {
        if (bytes.length + chunk.length > 65536) return item;
        bytes.add(chunk);
      }
      final map = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (map is! Map || map['title'] is! String) return item;
      final thumb = Uri.tryParse(map['thumbnail_url']?.toString() ?? '');
      final path = thumb?.pathSegments ?? const <String>[];
      return SavedYouTube.parse(item.url.toString(),
          name: map['title'] as String,
          cover: path.length >= 2 && path.first == 'vi' ? path[1] : null);
    }

    return await fetch().timeout(const Duration(seconds: 4));
  } on Exception {
    return item;
  } finally {
    client.close(force: true);
  }
}

enum SaveResult { added, duplicate, failed }

class YouTubeLibrary extends ChangeNotifier {
  YouTubeLibrary({this.describe = describeYouTube});
  final Future<SavedYouTube> Function(SavedYouTube) describe;
  List<SavedYouTube> _items = const [];
  bool _screenOff = false;
  bool get screenOff => _screenOff;
  bool _ready = false;
  bool _busy = false;
  bool _disposed = false;
  String? _error;
  bool get busy => _busy;
  bool get ready => _ready;
  String? get error => _error;
  List<SavedYouTube> get playlists =>
      _items.where((e) => e.isPlaylist).toList(growable: false);
  List<SavedYouTube> get videos =>
      _items.where((e) => !e.isPlaylist).toList(growable: false);
  int get count => playlists.length + (videos.isEmpty ? 0 : 1);
  bool contains(SavedYouTube item) => _items.any((e) => e.url == item.url);

  void _setBusy(bool value) {
    _busy = value;
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (_busy || _ready) return;
    _error = null;
    _setBusy(true);
    try {
      final raw =
          await kMusicChannel.invokeMethod<String>('readYouTubeLibrary');
      final record = raw == null ? [] : jsonDecode(raw);
      final data = record is Map ? record['items'] : record;
      _screenOff = record is Map && record['screenOff'] == true;
      if (data is! List) throw const FormatException();
      final entries = <Uri, SavedYouTube>{};
      for (final row in data) {
        if (row is! Map || row['url'] is! String) continue;
        try {
          final item = SavedYouTube.parse(row['url'] as String,
              name: row['title']?.toString(), cover: row['cover']?.toString());
          entries[item.url] = item;
        } on FormatException {
          continue;
        }
      }
      _items = entries.values.toList();
      _ready = true;
    } on Exception {
      _error = 'Could not read your playlists. Try again.';
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> setScreenOff(bool enabled) async {
    if (!_ready || _busy) return false;
    _setBusy(true);
    _error = null;
    try {
      return await _write(_items, screenOff: enabled);
    } on Exception {
      _error = 'Could not save the playback setting.';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> _write(List<SavedYouTube> next, {bool? screenOff}) async {
    final preference = screenOff ?? _screenOff;
    final saved = await kMusicChannel.invokeMethod<bool>('writeYouTubeLibrary',
        jsonEncode({'items': next, 'screenOff': preference}));
    if (saved != true) {
      throw const FileSystemException('Could not save playlists.');
    }
    _items = next;
    _screenOff = preference;
    return true;
  }

  Future<SaveResult> add(SavedYouTube item) async {
    if (!_ready) await load();
    if (!_ready || _busy) return SaveResult.failed;
    if (contains(item)) return SaveResult.duplicate;
    _error = null;
    _setBusy(true);
    try {
      final entry = await describe(item);
      await _write([..._items, entry]);
      return SaveResult.added;
    } on Exception {
      _error = 'Could not save to this device. Try again.';
      return SaveResult.failed;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> update(SavedYouTube item, {String? newTitle}) async {
    if (!_ready || _busy || !contains(item)) return false;
    _error = null;
    _setBusy(true);
    try {
      return await _write([
        for (final current in _items)
          if (current.url != item.url)
            current
          else if (newTitle != null)
            SavedYouTube.parse(current.url.toString(),
                name: newTitle, cover: current.coverId),
      ]);
    } on Exception {
      _error = 'Could not update your library. Try again.';
      return false;
    } finally {
      _setBusy(false);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
