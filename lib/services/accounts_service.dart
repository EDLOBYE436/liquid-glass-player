import 'package:flutter/foundation.dart';

import 'bridge.dart';

/// Only canonical YouTube links cross the platform channel. Keep the video,
/// playlist position and timestamp, and discard tracking or redirect fields.
class YouTubeLinks {
  static const host = 'www.youtube.com';
  static final home = Uri.https(host, '/');
  static final signIn = Uri.https(host, '/signin', {'next': '/feed/playlists'});
  static final register = Uri.https('accounts.google.com', '/SignUp',
      {'continue': 'https://www.youtube.com/'});
  static final library = Uri.https(host, '/feed/library');
  static final playlists = Uri.https(host, '/feed/playlists');
  static final liked = Uri.https(host, '/playlist', {'list': 'LL'});
  static Uri search(String text) =>
      Uri.https(host, '/results', {'search_query': text.trim()});

  static final _video = RegExp(r'^[a-zA-Z0-9_-]{11}$');
  static final _playlist = RegExp(r'^[a-zA-Z0-9_-]{2,128}$');
  static final _time = RegExp(r'^(?:\d+h)?(?:\d+m)?(?:\d+s?)?$');
  static final _link = RegExp(
    r'^(?:[a-z][a-z\d+.-]*:|//|(?:[\w-]+\.)*(?:youtube\.com|youtu\.be)(?:[/?#]|$)|www\.)',
    caseSensitive: false,
  );

  /// Null is a search query. A malformed or unrelated link must never be
  /// forwarded to a platform app or submitted to the search endpoint.
  static Uri? parse(String input) {
    final text = input.trim().replaceAll('&amp;', '&');
    if (!_link.hasMatch(text)) return null;
    const error = FormatException('Paste a YouTube video or playlist link.');
    final url = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (url == null ||
        !const {'http', 'https'}.contains(url.scheme) ||
        url.hasPort ||
        url.userInfo.isNotEmpty ||
        !const {
          host,
          'youtube.com',
          'm.youtube.com',
          'music.youtube.com',
          'youtu.be'
        }.contains(url.host)) {
      throw error;
    }
    final parts = url.pathSegments.where((part) => part.isNotEmpty).toList();
    final args = url.queryParameters;
    final list = args['list'];
    if (list != null && !_playlist.hasMatch(list)) throw error;
    String? id;
    if (url.host == 'youtu.be' && parts.length == 1) {
      id = parts.first;
    } else if (url.host != 'youtu.be') {
      if (parts.length == 1 && parts.first == 'playlist' && list != null) {
        final index = args['index'];
        return Uri.https(host, '/playlist', {
          'list': list,
          if (index != null && RegExp(r'^[1-9]\d{0,5}$').hasMatch(index))
            'index': index,
        });
      }
      if (parts.length == 1 && parts.first == 'watch') {
        id = args['v'];
      } else if (parts.length == 2 &&
          const {'shorts', 'live', 'embed'}.contains(parts.first)) {
        id = parts.last;
      }
    }
    if (id == null || !_video.hasMatch(id)) throw error;
    final index = args['index'];
    final time = args['t'] ??
        args['start'] ??
        (url.fragment.startsWith('t=') ? url.fragment.substring(2) : null);
    return Uri.https(host, '/watch', {
      'v': id,
      if (list != null) 'list': list,
      if (list != null && index != null && RegExp(r'^\d{1,6}$').hasMatch(index))
        'index': index,
      if (time != null &&
          time.isNotEmpty &&
          time.length <= 18 &&
          _time.hasMatch(time))
        't': time,
    });
  }
}

/// Session-local query history. Google credentials and account state stay in
/// YouTube. Opening a URL never implies that authentication succeeded.
class AccountsService extends ChangeNotifier {
  AccountsService({PlaybackBridge? bridge})
      : _bridge = bridge ?? const PlaybackBridge();
  final PlaybackBridge _bridge;
  bool _busy = false;
  final List<String> _recentSearches = [];

  List<String> get recentSearches => List.unmodifiable(_recentSearches);

  Future<bool> open(Uri uri, {bool website = false}) async {
    if (_busy ||
        uri.scheme != 'https' ||
        (uri.authority != YouTubeLinks.host && uri != YouTubeLinks.register)) {
      return false;
    }
    _busy = true;
    try {
      return await _bridge.openYouTube(uri.toString(), website: website);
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
