import '../util/format.dart';

/// One device track or an online queue entry.
class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.uri,
    required this.durationMs,
    required this.albumId,
    this.artPath,
  });

  bool get isYouTube => uri.startsWith('https://www.youtube.com/');
  String get localKey => uri.contains('/Documents/')
      ? 'documents:${uri.split('/Documents/').last}'
      : id;

  factory Track.youtube(Uri url,
      {String? title,
      String artist = 'YouTube',
      String album = 'YouTube',
      String? group,
      int durationMs = 0}) {
    final list = url.queryParameters['list'];
    final video = url.queryParameters['v'];
    return Track(
        id: list == null ? 'yt:$video' : 'yt-list:$list',
        title: title ?? (list == null ? 'YouTube video' : 'YouTube playlist'),
        artist: artist,
        album: album,
        albumId: group ?? 'youtube',
        durationMs: durationMs,
        uri: url.toString());
  }

  final String id;
  final String title;
  final String artist;
  final String album;

  /// Platform media handle: `content://media/external/audio/media/123` on
  /// Android, `ipod-library://item/item.m4a?id=…` on iOS.
  final String uri;
  final int durationMs;
  final String albumId;
  final String? artPath;

  Duration get duration => Duration(milliseconds: durationMs);
  String get durationLabel => formatDuration(duration);

  /// Groups tracks that belong to the same album across the whole library.
  String get albumKey => albumId.isNotEmpty && albumId != '0'
      ? 'album:$albumId'
      : 'album:$album::$artist';

  factory Track.fromMap(Map<Object?, Object?> map) {
    String text(Object? value, [String fallback = '']) {
      if (value == null) return fallback;
      final s = value.toString().trim();
      return s.isEmpty ? fallback : s;
    }

    final art = text(map['artPath']);
    return Track(
      id: text(map['id']),
      title: text(map['title'], 'Unknown title'),
      artist: text(map['artist'], 'Unknown artist'),
      album: text(map['album'], 'Unknown album'),
      uri: text(map['uri']),
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      albumId: text(map['albumId']),
      artPath: art.isEmpty ? null : art,
    );
  }
}
