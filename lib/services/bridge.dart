import 'package:flutter/services.dart';

/// The single platform channel that backs the whole native side.
///
/// Android implementation: `android/app/src/main/kotlin/.../MainActivity.kt`.
/// iOS implementation: `ios/Runner/AppDelegate.swift`.
const MethodChannel kMusicChannel = MethodChannel('com.worldis391/liquidmusic');

/// Device tilt stream (normalised -1..1) for the parallax details.
const EventChannel kMotionChannel = EventChannel('com.worldis391/motion');

/// Snapshot of native playback state, polled by [PlayerService].
class PlaybackState {
  const PlaybackState({
    required this.playing,
    required this.position,
    required this.duration,
    required this.completed,
    this.error,
  });

  final bool playing;
  final Duration position;
  final Duration duration;
  final bool completed;
  final String? error;
}

/// Thin, failure-tolerant wrapper around the native audio player.
///
/// Every call is best-effort: if the channel is missing (e.g. running the Dart
/// code in a plain Flutter test host) the app stays alive and simply reports
/// nothing playing instead of throwing.
class PlaybackBridge {
  const PlaybackBridge();

  Future<bool> play(String uri, {String? id}) async {
    try {
      final ok =
          await kMusicChannel.invokeMethod<bool>('play', <String, Object?>{
        'uri': uri,
        'id': id,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> pause() => _fire('pause');
  Future<void> resume() async {
    await kMusicChannel.invokeMethod<Object?>('resume');
  }

  Future<void> stop() => _fire('stop');

  Future<void> seek(Duration position) =>
      _fire('seek', position.inMilliseconds);

  /// Player output level, 0..1. Used both by the volume slider and by the
  /// Dart-side crossfade ramp.
  Future<void> setVolume(double volume) =>
      _fire('setVolume', volume.clamp(0.0, 1.0));

  /// Describes the equalizer the platform can attach to the audio session.
  /// Returns null when the channel is missing; `{'available': false}` when the
  /// platform has no equalizer (iOS).
  Future<Map<String, Object?>?> eqInfo() async {
    try {
      return await kMusicChannel.invokeMapMethod<String, Object?>('eqInfo');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Pushes the whole equalizer state as millibel offsets per band.
  Future<void> setEq({required bool enabled, required List<int> millibels}) =>
      _fire(
          'setEq', <String, Object?>{'enabled': enabled, 'levels': millibels});

  /// A successful handoff says nothing about the user's Google account.
  Future<bool> openYouTube(String url,
      {bool website = false,
      bool listening = false,
      List<String> queue = const []}) async {
    try {
      final ok = await kMusicChannel
          .invokeMethod<bool>('openYouTube', <String, Object?>{
        'url': url,
        'website': website,
        if (listening) 'listening': true,
        if (queue.isNotEmpty) 'queue': queue
      });
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<PlaybackState?> state() async {
    try {
      final map = await kMusicChannel.invokeMapMethod<String, Object?>('state');
      if (map == null) return null;
      return PlaybackState(
        playing: map['playing'] == true,
        position:
            Duration(milliseconds: (map['positionMs'] as num?)?.toInt() ?? 0),
        duration:
            Duration(milliseconds: (map['durationMs'] as num?)?.toInt() ?? 0),
        completed: map['completed'] == true,
        error: map['error'] as String?,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _fire(String method, [Object? arguments]) async {
    try {
      await kMusicChannel.invokeMethod<Object?>(method, arguments);
    } on PlatformException {
      // Native reported a failure; the polling loop will correct the UI.
    } on MissingPluginException {
      // No native host.
    }
  }
}
