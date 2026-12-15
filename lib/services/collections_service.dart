import 'package:flutter/foundation.dart';

import '../models/track.dart';

/// Session-scoped user collections: liked tracks and a short play history.
///
/// Ids are stored rather than [Track] objects so a rescan can replace the
/// library without leaving stale rows behind.
class CollectionsService extends ChangeNotifier {
  final Set<String> _liked = <String>{};
  final List<String> _recent = <String>[];

  static const int _recentLimit = 20;

  Set<String> get likedIds => Set<String>.unmodifiable(_liked);
  bool isLiked(String id) => _liked.contains(id);
  int get likedCount => _liked.length;

  bool toggleLike(Track track) {
    final liked = _liked.remove(track.id);
    if (!liked) _liked.add(track.id);
    notifyListeners();
    return !liked;
  }

  /// Records a track in the history, most recent first.
  void remember(Track track) {
    if (_recent.isNotEmpty && _recent.first == track.id) return;
    _recent.remove(track.id);
    _recent.insert(0, track.id);
    if (_recent.length > _recentLimit) {
      _recent.removeRange(_recentLimit, _recent.length);
    }
    notifyListeners();
  }

  void clearHistory() {
    if (_recent.isEmpty) return;
    _recent.clear();
    notifyListeners();
  }

  /// Resolves stored ids against the current library, newest first.
  List<Track> recents(List<Track> library) {
    if (_recent.isEmpty) return const <Track>[];
    final byId = <String, Track>{for (final t in library) t.id: t};
    final out = <Track>[];
    for (final id in _recent) {
      final track = byId[id];
      if (track != null) out.add(track);
    }
    return out;
  }

  List<Track> liked(List<Track> library) =>
      library.where((t) => _liked.contains(t.id)).toList(growable: false);
}
