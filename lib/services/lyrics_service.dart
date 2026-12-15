import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/track.dart';
import 'settings_service.dart';

/// One timed lyric line. [translation] is filled in by bilingual LRC files
/// that repeat the same timestamp for the translated text.
@immutable
class LyricLine {
  const LyricLine({required this.time, required this.text, this.translation});

  final Duration time;
  final String text;
  final String? translation;

  LyricLine withTranslation(String? value) =>
      LyricLine(time: time, text: text, translation: value);
}

@immutable
class Lyrics {
  const Lyrics(
      {required this.lines, required this.synced, required this.source});

  final List<LyricLine> lines;
  final bool synced;
  final String source;

  bool get isEmpty => lines.isEmpty;
  bool get hasTranslation => lines.any((l) => (l.translation ?? '').isNotEmpty);

  /// Index of the line that is on screen at [position], or -1 before the first.
  int indexAt(Duration position) {
    if (lines.isEmpty || !synced) return -1;
    var low = 0;
    var high = lines.length - 1;
    var found = -1;
    while (low <= high) {
      final mid = (low + high) ~/ 2;
      if (lines[mid].time <= position) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found;
  }
}

/// Fetches and parses synced lyrics.
///
/// Two sources: LRCLIB (free, no key) and `.lrc` sidecars next to the audio
/// file, which only works when the platform returned a real file path.
class LyricsService {
  LyricsService({HttpClient? client}) : _client = client;

  HttpClient? _client;
  final Map<String, Lyrics?> _cache = <String, Lyrics?>{};
  final Map<String, Future<Lyrics?>> _inflight = <String, Future<Lyrics?>>{};

  static const Duration _timeout = Duration(seconds: 10);
  static const String _userAgent = 'LiquidGlassPlayer/1.0 (local music player)';

  Future<Lyrics?> lyricsFor(Track track, {required LyricsSource source}) {
    if (source == LyricsSource.off) return Future<Lyrics?>.value();
    final key = '${source.name}:${track.id}';
    if (_cache.containsKey(key)) return Future<Lyrics?>.value(_cache[key]);
    return _inflight.putIfAbsent(key, () async {
      Lyrics? result;
      try {
        result = switch (source) {
          LyricsSource.lrclib => await _fromLrclib(track),
          LyricsSource.local => await _fromSidecar(track),
          LyricsSource.off => null,
        };
      } on Exception {
        result = null;
      } finally {
        _inflight.remove(key);
      }
      _cache[key] = result;
      return result;
    });
  }

  /// Drops cached answers, e.g. after the user switches source.
  void clearCache() => _cache.clear();

  // --- LRCLIB -------------------------------------------------------------

  Future<Lyrics?> _fromLrclib(Track track) async {
    final exact = Uri.https('lrclib.net', '/api/get', <String, String>{
      'artist_name': track.artist,
      'track_name': track.title,
      'album_name': track.album,
      'duration': (track.durationMs / 1000).round().toString(),
    });
    final exactBody = await _get(exact);
    final exactLyrics = _parsePayload(exactBody, 'LRCLIB');
    if (exactLyrics != null) return exactLyrics;

    final search = Uri.https('lrclib.net', '/api/search', <String, String>{
      'track_name': track.title,
      'artist_name': track.artist,
    });
    final searchBody = await _get(search);
    if (searchBody == null) return null;
    try {
      final list = jsonDecode(searchBody);
      if (list is! List) return null;
      for (final entry in list) {
        if (entry is! Map) continue;
        final synced = entry['syncedLyrics'];
        if (synced is String && synced.trim().isNotEmpty) {
          final parsed = parseLrc(synced, source: 'LRCLIB');
          if (parsed != null) return parsed;
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Lyrics? _parsePayload(String? body, String source) {
    if (body == null) return null;
    try {
      final map = jsonDecode(body);
      if (map is! Map) return null;
      final synced = map['syncedLyrics'];
      if (synced is String && synced.trim().isNotEmpty) {
        return parseLrc(synced, source: source);
      }
      final plain = map['plainLyrics'];
      if (plain is String && plain.trim().isNotEmpty) {
        return parsePlain(plain, source: source);
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<String?> _get(Uri uri) async {
    final client = _client ??= HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(uri).timeout(_timeout);
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      return await utf8.decodeStream(response).timeout(_timeout);
    } on Exception {
      return null;
    }
  }

  // --- Local sidecar ------------------------------------------------------

  Future<Lyrics?> _fromSidecar(Track track) async {
    final uri = Uri.tryParse(track.uri);
    if (uri == null || uri.scheme != 'file') return null;
    final audio = File.fromUri(uri);
    final dot = audio.path.lastIndexOf('.');
    final stem = dot > 0 ? audio.path.substring(0, dot) : audio.path;
    final lrc = File('$stem.lrc');
    if (!await lrc.exists()) return null;
    final text = await lrc.readAsString();
    return parseLrc(text, source: 'Local .lrc') ??
        parsePlain(text, source: 'Local .lrc');
  }

  void dispose() {
    _client?.close(force: true);
    _client = null;
  }
}

/// Parses extended LRC: `[mm:ss.xx]` timestamps, multiple tags per line, and
/// bilingual files that put two texts on the same timestamp.
Lyrics? parseLrc(String raw, {String source = 'LRC'}) {
  final timestamp = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');
  final entries = <LyricLine>[];

  for (final rawLine in const LineSplitter().convert(raw)) {
    final matches = timestamp.allMatches(rawLine).toList();
    if (matches.isEmpty) continue;
    final text = rawLine.substring(matches.last.end).trim();
    if (text.isEmpty) continue;
    for (final match in matches) {
      final minutes = int.parse(match.group(1)!);
      final seconds = int.parse(match.group(2)!);
      final fractionRaw = match.group(3);
      var millis = 0;
      if (fractionRaw != null) {
        final value = int.parse(fractionRaw);
        millis = fractionRaw.length == 1
            ? value * 100
            : fractionRaw.length == 2
                ? value * 10
                : value;
      }
      entries.add(LyricLine(
        time:
            Duration(minutes: minutes, seconds: seconds, milliseconds: millis),
        text: text,
      ));
    }
  }

  if (entries.isEmpty) return null;
  entries.sort((a, b) => a.time.compareTo(b.time));

  // Two lines within 350 ms are treated as original + translation.
  final merged = <LyricLine>[];
  for (final entry in entries) {
    if (merged.isNotEmpty) {
      final previous = merged.last;
      final delta = (entry.time - previous.time).inMilliseconds.abs();
      if (delta <= 350 &&
          previous.translation == null &&
          previous.text != entry.text) {
        merged[merged.length - 1] = previous.withTranslation(entry.text);
        continue;
      }
      if (delta == 0 && previous.text == entry.text) continue;
    }
    merged.add(entry);
  }

  return Lyrics(
      lines: List<LyricLine>.unmodifiable(merged),
      synced: true,
      source: source);
}

/// Plain lyrics: no timestamps, shown as one scrollable block.
Lyrics? parsePlain(String raw, {String source = 'LRC'}) {
  final lines = const LineSplitter()
      .convert(raw)
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('['))
      .map((l) => LyricLine(time: Duration.zero, text: l))
      .toList(growable: false);
  if (lines.isEmpty) return null;
  return Lyrics(lines: lines, synced: false, source: source);
}
