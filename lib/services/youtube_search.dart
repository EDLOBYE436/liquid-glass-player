import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A real YouTube search result, fetched with the Data API when a key is
/// supplied at build time:
///
///   flutter build apk --dart-define=YOUTUBE_API_KEY=...
///
/// Without a key the YouTube tab stays honest: it opens the query in the real
/// YouTube site instead of inventing demo rows.
class YouTubeVideo {
  const YouTubeVideo({
    required this.id,
    required this.title,
    required this.channel,
    required this.duration,
    required this.thumbnailUrl,
  });

  final String id;
  final String title;
  final String channel;
  final String duration;
  final String thumbnailUrl;
}

class YouTubeSearchException implements Exception {
  const YouTubeSearchException(this.message);

  final String message;

  @override
  String toString() => message;
}

class YouTubeSearchService {
  YouTubeSearchService({this.timeout = const Duration(seconds: 12)});

  /// Set with `--dart-define=YOUTUBE_API_KEY=...`. Kept out of source control.
  static const String apiKey = String.fromEnvironment('YOUTUBE_API_KEY');

  final Duration timeout;

  bool get liveEnabled => apiKey.trim().isNotEmpty;

  Future<List<YouTubeVideo>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const <YouTubeVideo>[];
    if (!liveEnabled) {
      throw const YouTubeSearchException(
        'No YouTube Data API key was compiled into this build.',
      );
    }

    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final searchUri = Uri.https(
        'www.googleapis.com',
        '/youtube/v3/search',
        <String, String>{
          'part': 'snippet',
          'type': 'video',
          'maxResults': '12',
          'q': trimmed,
          'key': apiKey,
        },
      );
      final searchJson = await _getJson(client, searchUri);
      final rawItems = searchJson['items'];
      if (rawItems is! List) return const <YouTubeVideo>[];

      final videos = <YouTubeVideo>[];
      final ids = <String>[];
      for (final item in rawItems) {
        if (item is! Map) continue;
        final id = item['id'];
        final snippet = item['snippet'];
        if (id is! Map || snippet is! Map) continue;
        final videoId = id['videoId']?.toString();
        if (videoId == null ||
            !RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(videoId)) {
          continue;
        }
        ids.add(videoId);
        videos.add(
          YouTubeVideo(
            id: videoId,
            title: _clean(snippet['title']),
            channel: _clean(snippet['channelTitle']),
            duration: '',
            thumbnailUrl: _thumbnail(snippet),
          ),
        );
      }
      if (ids.isEmpty) return const <YouTubeVideo>[];

      final durations = await _durations(client, ids);
      return <YouTubeVideo>[
        for (final video in videos)
          YouTubeVideo(
            id: video.id,
            title: video.title,
            channel: video.channel,
            duration: durations[video.id] ?? '',
            thumbnailUrl: video.thumbnailUrl,
          ),
      ];
    } on YouTubeSearchException {
      rethrow;
    } on TimeoutException {
      throw const YouTubeSearchException(
        'The YouTube request timed out. Try again or open YouTube directly.',
      );
    } on IOException {
      throw const YouTubeSearchException(
        'No network connection for the YouTube search.',
      );
    } on FormatException {
      throw const YouTubeSearchException(
        'YouTube returned an unexpected response.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _getJson(HttpClient client, Uri uri) async {
    final request = await client.getUrl(uri).timeout(timeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(timeout);
    final body = await response.transform(utf8.decoder).join().timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw YouTubeSearchException(
          'Search unavailable (HTTP ${response.statusCode}).');
    }
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw const FormatException('Expected a JSON object');
    }
    final map = Map<String, dynamic>.from(decoded);
    return map;
  }

  Future<Map<String, String>> _durations(
    HttpClient client,
    List<String> ids,
  ) async {
    final uri = Uri.https(
      'www.googleapis.com',
      '/youtube/v3/videos',
      <String, String>{
        'part': 'contentDetails',
        'id': ids.join(','),
        'key': apiKey,
      },
    );
    try {
      final json = await _getJson(client, uri);
      final items = json['items'];
      if (items is! List) return const <String, String>{};
      final out = <String, String>{};
      for (final item in items) {
        if (item is! Map) continue;
        final details = item['contentDetails'];
        if (details is! Map) continue;
        final raw = details['duration']?.toString();
        final id = item['id']?.toString();
        if (raw == null || id == null) continue;
        out[id] = _formatDuration(raw);
      }
      return out;
    } on Exception {
      // Titles and channels are still useful without durations.
      return const <String, String>{};
    }
  }

  static String _thumbnail(Map snippet) {
    final thumbs = snippet['thumbnails'];
    if (thumbs is Map) {
      for (final key in const <String>[
        'medium',
        'high',
        'standard',
        'default'
      ]) {
        final entry = thumbs[key];
        if (entry is Map && entry['url'] != null) {
          return entry['url'].toString();
        }
      }
    }
    return '';
  }

  static String _clean(Object? value) {
    if (value == null) return '';
    return value
        .toString()
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  static String _formatDuration(String raw) {
    final match =
        RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?').firstMatch(raw);
    if (match == null) return '';
    final hours = int.tryParse(match.group(1) ?? '') ?? 0;
    final minutes = int.tryParse(match.group(2) ?? '') ?? 0;
    final seconds = int.tryParse(match.group(3) ?? '') ?? 0;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
