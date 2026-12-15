import 'package:flutter/foundation.dart';

/// Where lyric text comes from.
enum LyricsSource {
  lrclib('LRCLIB'),
  local('Local .lrc files'),
  off('Off');

  const LyricsSource(this.label);

  final String label;
}

/// User preferences that shape playback and the surface look.
///
/// Nothing is persisted: like the queue, these live for the session. Adding
/// `shared_preferences` would drag a plugin (and a platform build) into an app
/// that is otherwise a single hand-written channel.
class SettingsService extends ChangeNotifier {
  bool _autoLyrics = true;
  LyricsSource _lyricsSource = LyricsSource.lrclib;
  bool _showTranslation = false;

  Duration _crossfade = const Duration(seconds: 6);
  bool _normalize = false;

  bool _albumColorBackground = true;
  double _glassIntensity = 1.0;

  bool get autoLyrics => _autoLyrics;
  LyricsSource get lyricsSource => _lyricsSource;
  bool get showTranslation => _showTranslation;

  Duration get crossfade => _crossfade;
  bool get normalize => _normalize;

  bool get albumColorBackground => _albumColorBackground;
  double get glassIntensity => _glassIntensity;

  set autoLyrics(bool value) {
    if (value == _autoLyrics) return;
    _autoLyrics = value;
    notifyListeners();
  }

  set lyricsSource(LyricsSource value) {
    if (value == _lyricsSource) return;
    _lyricsSource = value;
    notifyListeners();
  }

  set showTranslation(bool value) {
    if (value == _showTranslation) return;
    _showTranslation = value;
    notifyListeners();
  }

  set crossfade(Duration value) {
    final next = Duration(seconds: value.inSeconds.clamp(0, 12));
    if (next == _crossfade) return;
    _crossfade = next;
    notifyListeners();
  }

  set normalize(bool value) {
    if (value == _normalize) return;
    _normalize = value;
    notifyListeners();
  }

  set albumColorBackground(bool value) {
    if (value == _albumColorBackground) return;
    _albumColorBackground = value;
    notifyListeners();
  }

  set glassIntensity(double value) {
    final next = value.clamp(0.55, 1.4).toDouble();
    if ((next - _glassIntensity).abs() < 0.001) return;
    _glassIntensity = next;
    notifyListeners();
  }
}
