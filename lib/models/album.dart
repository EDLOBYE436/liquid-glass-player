import 'track.dart';

/// A group of tracks that share an album id (or album name + artist when the
/// platform does not expose an album id).
class Album {
  const Album({
    required this.id,
    required this.name,
    required this.artist,
    required this.tracks,
    this.artPath,
  });

  final String id;
  final String name;
  final String artist;
  final List<Track> tracks;
  final String? artPath;

  int get trackCount => tracks.length;

  Duration get totalDuration =>
      tracks.fold(Duration.zero, (sum, track) => sum + track.duration);
}

/// A group of tracks by one artist.
class ArtistGroup {
  const ArtistGroup({
    required this.name,
    required this.tracks,
    required this.albumCount,
    this.artPath,
  });

  final String name;
  final List<Track> tracks;
  final int albumCount;
  final String? artPath;

  int get trackCount => tracks.length;
}
