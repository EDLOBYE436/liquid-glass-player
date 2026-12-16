import 'package:flutter/foundation.dart';

import '../theme/glass_tuning.dart';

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
  GlassTuning _glassTuning = const GlassTuning();
  bool _movingBackground = true;
  bool _beatPulse = true;

  bool get autoLyrics => _autoLyrics;
  LyricsSource get lyricsSource => _lyricsSource;
  bool get showTranslation => _showTranslation;

  Duration get crossfade => _crossfade;
  bool get normalize => _normalize;

  bool get albumColorBackground => _albumColorBackground;

  /// Live glass material parameters, mirrored by the Library tuner.
  GlassTuning get glassTuning => _glassTuning;

  /// The aurora drifts on its own. Turning this off freezes the field.
  bool get movingBackground => _movingBackground;

  /// Background blobs swell with the beat while audio plays.
  bool get beatPulse => _beatPulse;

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

  set glassTuning(GlassTuning value) {
    if (value == _glassTuning) return;
    _glassTuning = value;
    notifyListeners();
  }

  void resetGlassTuning() => glassTuning = const GlassTuning();

  set movingBackground(bool value) {
    if (value == _movingBackground) return;
    _movingBackground = value;
    notifyListeners();
  }

  set beatPulse(bool value) {
    if (value == _beatPulse) return;
    _beatPulse = value;
    notifyListeners();
  }
}
