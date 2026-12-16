import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/track.dart';
import 'bridge.dart';

enum RepeatMode { off, one, all }

/// Shared queue for device audio and visible YouTube playback.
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

  // Both sources use the same queue and transport controls. Only a mounted,
  // visible platform view may service an online slot.
  bool get online => current?.isYouTube == true;
  int videoSerial = 0;
  VoidCallback? requestPlayer;
  ValueChanged<String>? reportSkip;
  final Set<int> _unavailable = {};
  bool playerOpen = false;
  MethodChannel? _video;
  bool _autoplay = false;
  bool _expanded = false;

  Map<String, Object?> get videoSource {
    final params = Uri.parse(current!.uri).queryParameters;
    final time = params['t'] ?? '';
    final seconds = RegExp(r'(\d+)([hms]?)').allMatches(time).fold<int>(
        0,
        (sum, part) =>
            sum +
            (int.tryParse(part[1]!) ?? 0) *
                (part[2] == 'h'
                    ? 3600
                    : part[2] == 'm'
                        ? 60
                        : 1));
    return {
      'video': params['v'],
      'list': params['list'],
      'index': (int.tryParse(params['index'] ?? '') ?? 0) - 1,
      'start':
          position.value > Duration.zero ? position.value.inSeconds : seconds,
      'autoplay': _autoplay,
    };
  }

  void attachVideo(int id, int serial) {
    if (!online || videoSerial != serial) return;
    _video = MethodChannel('com.worldis391/inline/$id');
    _autoplay = false;
    _startTicker();
  }

  void detachVideo(int serial) {
    if (serial != videoSerial || !online) return;
    _disconnect();
    scheduleMicrotask(() {
      if (serial == videoSerial && _video == null && _playing && !_disposed) {
        _playing = false;
        notifyListeners();
      }
    });
  }

  bool _disposed = false;
  void _disconnect() {
    final old = _video;
    _video = null;
    if (old != null) {
      unawaited(old.invokeMethod<void>('pause').catchError((Object _) {}));
      _ticker?.cancel();
      _ticker = null;
    }
  }

  Future<Map?> _command(String method, [double? seconds]) async {
    final channel = _video;
    if (channel == null) return null;
    try {
      final value = await channel.invokeMethod<Object?>(method, seconds);
      if (_video != channel || _disposed) return null;
      final map = value is String ? jsonDecode(value) : value;
      return map is Map ? map : null;
    } on Exception catch (e) {
      if (_video == channel && !_disposed) _failed('YouTube $method · $e');
      return null;
    }
  }

  Future<void> _syncVideo(int token) async {
    final state = await _command('state');
    if (state == null || token != _generation || !online) return;
    if (state['ready'] == false && state['error'] == '') return;
    var changed = false;
    final ids = state['catalog'];
    if (!_expanded &&
        ids is List &&
        ids.isNotEmpty &&
        ids.every(
            (v) => v is String && RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(v))) {
      final list = current!;
      final selected =
          ((state['index'] as num?)?.toInt() ?? 0).clamp(0, ids.length - 1);
      final tracks = <Track>[
        for (var i = 0; i < ids.length; i++)
          Track.youtube(
              Uri.https('www.youtube.com', '/watch', {'v': ids[i] as String}),
              album: list.title,
              group: list.id,
              title: 'Track ${i + 1}'),
      ];
      final slot = _keys[_index];
      _queue.replaceRange(_index, _index + 1, tracks);
      _keys.replaceRange(_index, _index + 1, [
        for (var i = 0; i < tracks.length; i++)
          i == selected ? slot : _nextKey++
      ]);
      _index += selected;
      _expanded = true;
      changed = true;
    }
    final length =
        Duration(milliseconds: (state['durationMs'] as num?)?.toInt() ?? 0);
    final names = state['names'];
    if (names is Map && names.isNotEmpty) {
      for (var i = 0; i < _queue.length; i++) {
        final track = _queue[i];
        if (!track.id.startsWith('yt:')) continue;
        final info = names[track.id.substring(3)];
        if (info is! List || info.length < 2) continue;
        final ms = i == _index && length > Duration.zero
            ? length.inMilliseconds
            : track.durationMs;
        if (track.title == info.first &&
            track.artist == info[1] &&
            track.durationMs == ms) {
          continue;
        }
        _queue[i] = Track.youtube(Uri.parse(track.uri),
            title: info.first.toString(),
            artist: info[1].toString(),
            album: track.album,
            group: track.albumId,
            durationMs: ms);
        changed = true;
      }
    }
    final error = state['error'];
    if (error is String && error.isNotEmpty) {
      final code = state['errorCode'];
      if (const {5, 100, 101, 150}.contains(code) &&
          _repeat != RepeatMode.one) {
        _unavailable.add(_keys[_index]);
        final order = [
          for (int step = 1; step < _queue.length; step++)
            if (_index + step < _queue.length ||
                _repeat == RepeatMode.all ||
                _shuffle)
              (_index + step) % _queue.length
        ]..removeWhere((i) => _unavailable.contains(_keys[i]));
        if (order.isNotEmpty) {
          if (_shuffle) order.shuffle(_random);
          final name = current!.title;
          reportSkip?.call('Skipped "$name" (YouTube $code).');
          await _load(order.first);
          return;
        }
      }
      _failed(error);
      return;
    }
    if (length > Duration.zero && _duration != length) {
      _duration = length;
      changed = true;
    }
    position.value =
        Duration(milliseconds: (state['positionMs'] as num?)?.toInt() ?? 0);
    if (state['completed'] == true) {
      await _onCompleted();
      return;
    }
    final playing = state['playing'] == true;
    if (changed || playing != _playing) {
      _playing = playing;
      notifyListeners();
    }
  }

  Map<String, Object> get _plan => {
        'key': _keys[_index],
        'repeat': _repeat.name,
        'shuffle': _shuffle,
        'volume': _volume,
        'rows': [
          for (var i = 0; i < _queue.length; i++)
            {
              'key': _keys[i],
              'uri': _queue[i].uri,
              'title': _queue[i].title,
              'artist': _queue[i].artist
            }
        ],
      };

  void _updatePlan() {
    if (current != null &&
        !online &&
        _ticker != null &&
        defaultTargetPlatform == TargetPlatform.iOS) {
      _bridge.queuePlan(_plan);
    }
  }

  set volume(double value) {
    final next = value.clamp(0.0, 1.0).toDouble();
    if ((next - _volume).abs() < 0.001) return;
    _volume = next;
    _updatePlan();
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
    _unavailable.clear();
    await _load(safeIndex);
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= _queue.length) return;
    if (_index >= 0 && index != _index) _history.add(_keys[_index]);
    await _load(index);
  }

  Future<void> toggle() async {
    if (current == null || _loading) return;
    if (_playing) {
      await pause();
      return;
    }
    if (online && _error == null) {
      if (_video == null) {
        _autoplay = true;
        requestPlayer?.call();
      } else if (_ticker == null) {
        await _load(_index);
      } else {
        await _command('play');
      }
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
    if (online) {
      _autoplay = false;
      await _command('pause');
      if (online && !_disposed) {
        _playing = false;
        notifyListeners();
      }
      return;
    }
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
      await seek(Duration.zero);
      return;
    }
    if (_history.isNotEmpty) {
      final target = _keys.indexOf(_history.removeLast());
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
    if (online) {
      await _command('seek', clamped.inMilliseconds / 1000.0);
      return;
    }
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
    _updatePlan();
    notifyListeners();
  }

  void cycleRepeat() {
    _repeat = switch (_repeat) {
      RepeatMode.off => RepeatMode.all,
      RepeatMode.all => RepeatMode.one,
      RepeatMode.one => RepeatMode.off,
    };
    _updatePlan();
    notifyListeners();
  }

  Future<void> stop() async {
    _disconnect();
    _autoplay = false;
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
    _updatePlan();
    notifyListeners();
  }

  /// Inserts [track] directly after the current one.
  void playNext(Track track) {
    final at =
        _index < 0 ? _queue.length : (_index + 1).clamp(0, _queue.length);
    _queue.insert(at, track);
    _keys.insert(at, _nextKey++);
    _updatePlan();
    notifyListeners();
  }

  /// Moves a queue row. The playing track keeps playing: its index follows it.
  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _queue.length) return;
    var target = newIndex;
    // onReorderItem already supplies the final index.
    if (target < 0) target = 0;
    if (target >= _queue.length) target = _queue.length - 1;
    if (target == oldIndex) return;

    final playing = current == null ? null : _keys[_index];
    final moved = _queue.removeAt(oldIndex);
    final movedKey = _keys.removeAt(oldIndex);
    _queue.insert(target, moved);
    _keys.insert(target, movedKey);
    if (playing != null) {
      final found = _keys.indexOf(playing);
      if (found >= 0) _index = found;
    }
    _history.clear();
    _updatePlan();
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
    _updatePlan();
    notifyListeners();
  }

  void clearQueue() {
    _disconnect();
    _autoplay = false;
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
    if (current == null || online) return;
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
    _disconnect();
    ++videoSerial;
    final track = _queue[index];
    _autoplay = track.isYouTube;
    _expanded = false;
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
      if (track.isYouTube) {
        await _bridge.stop();
        if (token != _generation) return;
        _loading = false;
        requestPlayer?.call();
        return;
      }
      final ok = await _bridge.play(track.uri,
          id: track.id,
          plan: defaultTargetPlatform == TargetPlatform.iOS ? _plan : null);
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
      if (online) {
        await _syncVideo(token);
        return;
      }
      final state = await _bridge.state();
      if (token != _generation || state == null) return;
      if (state.error != null) {
        _failed(state.error!);
        return;
      }
      if (state.handoff != null) {
        final target = _keys.indexOf(state.handoff!);
        if (target >= 0) await _load(target);
        return;
      }
      if (state.slot != null && state.slot != _keys[_index]) {
        final target = _keys.indexOf(state.slot!);
        if (target < 0) return;
        _history.add(_keys[_index]);
        _index = target;
        _appliedVolume = -1;
        _duration = state.duration;
        _playing = state.playing;
        notifyListeners();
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
    _unavailable.clear();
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
      if (_index >= 0) _history.add(_keys[_index]);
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
    _disposed = true;
    _disconnect();
    ++_generation;
    _ticker?.cancel();
    position.dispose();
    super.dispose();
  }
}
