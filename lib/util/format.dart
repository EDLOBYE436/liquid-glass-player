/// Formats a duration the way a player does: `3:07`, or `1:04:22` past an hour.
String formatDuration(Duration d) {
  final total = d.inSeconds;
  if (total <= 0) return '0:00';
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:$ss';
  }
  return '$minutes:$ss';
}

/// `128 tracks`, `1 track`.
String trackCount(int count) => count == 1 ? '1 track' : '$count tracks';

/// `14 albums`, `1 album`.
String albumCount(int count) => count == 1 ? '1 album' : '$count albums';
