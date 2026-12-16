import 'package:flutter/foundation.dart';

import 'bridge.dart';
import 'youtube_library.dart';
import 'youtube_links.dart';
export 'youtube_links.dart';

/// Session-local query history. Google credentials and account state stay in
/// YouTube. Opening a URL never implies that authentication succeeded.
class AccountsService extends ChangeNotifier {
  AccountsService({PlaybackBridge? bridge})
      : _bridge = bridge ?? const PlaybackBridge();
  final PlaybackBridge _bridge;
  final library = YouTubeLibrary();

  @override
  void dispose() {
    library.dispose();
    super.dispose();
  }

  bool _busy = false;
  final List<String> _recentSearches = [];

  List<String> get recentSearches => List.unmodifiable(_recentSearches);

  Future<bool> open(Uri uri,
      {bool website = false,
      bool listening = false,
      List<String> queue = const []}) async {
    if (_busy ||
        uri.scheme != 'https' ||
        (uri.authority != YouTubeLinks.host && uri != YouTubeLinks.register)) {
      return false;
    }
    _busy = true;
    try {
      return await _bridge.openYouTube(uri.toString(),
          website: website, listening: listening, queue: queue);
    } finally {
      _busy = false;
    }
  }

  void rememberSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _recentSearches
        .removeWhere((term) => term.toLowerCase() == trimmed.toLowerCase());
    _recentSearches.insert(0, trimmed);
    if (_recentSearches.length > 8) _recentSearches.removeLast();
    notifyListeners();
  }

  void clearSearches() {
    if (_recentSearches.isEmpty) return;
    _recentSearches.clear();
    notifyListeners();
  }
}
