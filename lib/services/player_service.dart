import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/track.dart';
import 'bridge.dart';

enum RepeatMode { off, one, all }

/// Playback controller.
///
/// The queue lives in Dart; the native side only knows how to play one URI at a
/// time. Native state is polled instead of pushed, which keeps the platform
/// code small and identical on both platforms.
class PlayerService extends ChangeNotifier {
  PlayerService({PlaybackBridge? bridge})
      : _bridge = bridge ?? const PlaybackBridge();

  final PlaybackBridge _bridge;
  final List<Track> _queue = <Track>[];
  final List<int> _keys = <int>[];
  final List<int> _history = <int>[];
  final math.Random _random = math.Random();
  final ValueNotifier<Duration> position =
      ValueNotifier<Duration>(Duration.zero);
  int _nextKey = 0;

  static const Duration _pollInterval = Duration(milliseconds: 280);

  Timer? _ticker;
  bool _ticking = false;
  int _generation = 0;
  bool _loading = false;

  int _index = -1;
  bool _playing = false;
  bool _shuffle = false;
  RepeatMode _repeat = RepeatMode.off;
  Duration _duration = Duration.zero;
  String? _error;
  double _volume = 0.85;
  double _appliedVolume = -1;
  Duration _crossfade = Duration.zero;

  List<Track> get queue => List<Track>.unmodifiable(_queue);

  /// Stable identity per queue slot, so reordering rows keeps their keys even
  /// when the same track is queued twice.
  List<int> get queueKeys => List<int>.unmodifiable(_keys);

  int get index => _index;
  Track? get current =>
      (_index >= 0 && _index < _queue.length) ? _queue[_index] : null;
  bool get isPlaying => _playing;
  bool get hasQueue => _queue.isNotEmpty;
  bool get shuffle => _shuffle;
  RepeatMode get repeat => _repeat;
  Duration get duration => _duration > Duration.zero
      ? _duration
      : (current?.duration ?? Duration.zero);
  String? get error => _error;
  double get volume => _volume;
  Duration get crossfade => _crossfade;

  set volume(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if ((next - _volume).abs() < 0.001) return;
    _volume = next;
    _appliedVolume = -1;
    _applyFade(force: true);
    notifyListeners();
  }

  /// Fade-out / fade-in length. The current backend is a single native player,
  /// so this is a dip-to-silence crossfade rather than an overlapping one.
  set crossfade(Duration value) {
    final next = Duration(seconds: value.inSeconds.clamp(0, 12));
    if (next == _crossfade) return;
    _crossfade = next;
    _appliedVolume = -1;
    _applyFade(force: true);
  }

  /// Replaces the queue and starts at [startIndex].
  Future<void> playTracks(List<Track> tracks, {int startIndex = 0}) async {
    if (tracks.isEmpty) return;
    final safeIndex = math.min(math.max(startIndex, 0), tracks.length - 1);
    _queue
      ..clear()
      ..addAll(tracks);
    _keys
      ..clear()
      ..addAll(tracks.map((_) => _nextKey++));
    _history.clear();
    await _load(safeIndex);
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= _queue.length) return;
    if (index != _index) _history.add(_index);
    await _load(index);
  }

  Future<void> toggle() async {
    if (current == null || _loading) return;
    if (_playing) {
      await pause();
      return;
    }
    if (_ticker == null || _error != null) {
      await _load(_index);
      return;
    }
    final token = ++_generation;
    try {
      if (duration > Duration.zero &&
          position.value >= duration - const Duration(milliseconds: 100)) {
        await _bridge.seek(Duration.zero);
        if (token != _generation) return;
        position.value = Duration.zero;
      }
      _applyFade(force: true);
      await _bridge.resume();
      if (token != _generation) return;
      _playing = true;
      notifyListeners();
    } on PlatformException catch (e) {
      if (token == _generation) _failed(e.message ?? e.code);
    } on MissingPluginException {
      if (token == _generation) {
        _failed('Playback is not available on this device.');
      }
    }
  }

  Future<void> pause() async {
    if (!_playing && !_loading) return;
    ++_generation;
    _loading = false;
    _playing = false;
    notifyListeners();
    await _bridge.pause();
  }

  Future<void> next() => _advance(auto: false);

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (position.value > const Duration(seconds: 3)) {
      position.value = Duration.zero;
      await _bridge.seek(Duration.zero);
      return;
    }
    if (_history.isNotEmpty) {
      final target = _history.removeLast();
      if (target >= 0 && target < _queue.length) {
        await _load(target);
        return;
      }
    }
    final fallback = _index - 1;
    await _load(fallback >= 0 ? fallback : _queue.length - 1);
  }

  Future<void> seek(Duration target) async {
    if (current == null) return;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);
    position.value = clamped;
    notifyListeners();
    await _bridge.seek(clamped);
    _appliedVolume = -1;
    _applyFade(force: true);
  }

  Future<void> seekFraction(double fraction) => seek(Duration(
      milliseconds:
          (duration.inMilliseconds * fraction.clamp(0.0, 1.0)).round()));

  void toggleShuffle() {
    _shuffle = !_shuffle;
    _history.clear();
    notifyListeners();
  }

  void cycleRepeat() {
    _repeat = switch (_repeat) {
      RepeatMode.off => RepeatMode.all,
      RepeatMode.all => RepeatMode.one,
      RepeatMode.one => RepeatMode.off,
    };
    notifyListeners();
  }

  Future<void> stop() async {
    ++_generation;
    _loading = false;
    _ticker?.cancel();
    _ticker = null;
    _playing = false;
    position.value = Duration.zero;
    notifyListeners();
    await _bridge.stop();
  }

  /// Appends [track] to the queue.
  void enqueue(Track track) {
    _queue.add(track);
    _keys.add(_nextKey++);
    notifyListeners();
  }

  /// Inserts [track] directly after the current one.
  void playNext(Track track) {
    final at =
        _index < 0 ? _queue.length : (_index + 1).clamp(0, _queue.length);
    _queue.insert(at, track);
    _keys.insert(at, _nextKey++);
    notifyListeners();
  }

  /// Moves a queue row. The playing track keeps playing: its index follows it.
  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target < 0) target = 0;
    if (target >= _queue.length) target = _queue.length - 1;
    if (target == oldIndex) return;

    final playing = current;
    final moved = _queue.removeAt(oldIndex);
    final movedKey = _keys.removeAt(oldIndex);
    _queue.insert(target, moved);
    _keys.insert(target, movedKey);
    if (playing != null) {
      final found = _queue.indexWhere((t) => t.id == playing.id);
      if (found >= 0) _index = found;
    }
    _history.clear();
    notifyListeners();
  }

  /// Removes one row. Removing the playing row advances to the next track.
  Future<void> removeAt(int index) async {
    if (index < 0 || index >= _queue.length) return;
    if (index == _index) {
      _queue.removeAt(index);
      _keys.removeAt(index);
      _history.clear();
      if (_queue.isEmpty) {
        _index = -1;
        await stop();
        notifyListeners();
        return;
      }
      await _load(index.clamp(0, _queue.length - 1));
      return;
    }
    _queue.removeAt(index);
    _keys.removeAt(index);
    if (index < _index) _index -= 1;
    notifyListeners();
  }

  void clearQueue() {
    _queue.clear();
    _keys.clear();
    _history.clear();
    _index = -1;
    ++_generation;
    _loading = false;
    _ticker?.cancel();
    _ticker = null;
    _playing = false;
    position.value = Duration.zero;
    notifyListeners();
    _bridge.stop();
  }

  /// Volume ramp used for the crossfade dip.
  double get _effectiveVolume {
    final fadeMs = _crossfade.inMilliseconds;
    if (fadeMs <= 0) return _volume;
    final total = duration.inMilliseconds;
    final pos = position.value.inMilliseconds;
    if (total <= fadeMs * 2) return _volume;
    if (pos < fadeMs) {
      final f = (pos / fadeMs).clamp(0.0, 1.0);
      return _volume * (0.12 + 0.88 * f);
    }
    final remaining = total - pos;
    if (remaining < fadeMs) {
      return _volume * (remaining / fadeMs).clamp(0.0, 1.0);
    }
    return _volume;
  }

  void _applyFade({bool force = false}) {
    if (current == null) return;
    final target = _effectiveVolume;
    if (!force && (target - _appliedVolume).abs() < 0.02) return;
    _appliedVolume = target;
    _bridge.setVolume(target);
  }

  void _failed(String reason) {
    _ticker?.cancel();
    _ticker = null;
    _playing = false;
    _loading = false;
    _error = reason;
    notifyListeners();
  }

  Future<void> _load(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final token = ++_generation;
    _ticker?.cancel();
    _ticker = null;
    final track = _queue[index];
    _index = index;
    _error = null;
    _playing = false;
    _loading = true;
    _duration = track.duration;
    position.value = Duration.zero;
    notifyListeners();
    // The previous track may have ended at zero volume.
    _applyFade(force: true);
    try {
      final ok = await _bridge.play(track.uri, id: track.id);
      if (token != _generation) return;
      _loading = false;
      if (!ok) {
        _failed('Could not play "${track.title}". Check the file in Files.');
        return;
      }
      _playing = true;
      _startTicker();
      _applyFade(force: true);
      notifyListeners();
    } on PlatformException catch (error) {
      if (token == _generation) _failed(error.message ?? error.code);
    } on MissingPluginException {
      if (token == _generation) {
        _failed('Playback is not available on this device.');
      }
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(_pollInterval, (_) => _sync());
  }

  Future<void> _sync() async {
    if (_ticking || _index < 0) return;
    _ticking = true;
    final token = _generation;
    try {
      final state = await _bridge.state();
      if (token != _generation || state == null) return;
      if (state.error != null) {
        _failed(state.error!);
        return;
      }
      if (state.duration > Duration.zero && state.duration != _duration) {
        _duration = state.duration;
      }
      if (position.value != state.position) {
        position.value = state.position;
        _applyFade();
      }
      if (state.playing != _playing && !state.completed) {
        _playing = state.playing;
        notifyListeners();
      }
      if (state.completed) {
        await _onCompleted();
      }
    } finally {
      _ticking = false;
    }
  }

  Future<void> _onCompleted() async {
    if (_repeat == RepeatMode.one) {
      await _load(_index);
      return;
    }
    await _advance(auto: true);
  }

  Future<void> _advance({required bool auto}) async {
    if (_queue.isEmpty) return;

    if (_shuffle) {
      if (_queue.length == 1) {
        await _load(0);
        return;
      }
      var target = _index;
      while (target == _index) {
        target = _random.nextInt(_queue.length);
      }
      if (_index >= 0) _history.add(_index);
      await _load(target);
      return;
    }

    final nextIndex = _index + 1;
    if (nextIndex < _queue.length) {
      await _load(nextIndex);
      return;
    }
    if (!auto || _repeat == RepeatMode.all) {
      await _load(0);
      return;
    }

    // End of queue with repeat off: stop cleanly and keep the last track visible.
    ++_generation;
    _loading = false;
    _ticker?.cancel();
    _ticker = null;
    _playing = false;
    position.value = Duration.zero;
    notifyListeners();
    await _bridge.stop();
  }

  @override
  void dispose() {
    ++_generation;
    _ticker?.cancel();
    position.dispose();
    super.dispose();
  }
}
