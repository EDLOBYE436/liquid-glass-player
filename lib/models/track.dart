import '../util/format.dart';

/// One playable audio file discovered in the platform media library.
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
  String get albumKey =>
      albumId.isNotEmpty && albumId != '0' ? 'album:$albumId' : 'album:$album::$artist';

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
