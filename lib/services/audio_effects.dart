import 'package:flutter/foundation.dart';

import 'bridge.dart';

/// One adjustable band as reported by the platform effect chain.
@immutable
class EqBand {
  const EqBand({
    required this.index,
    required this.frequencyHz,
    required this.minDb,
    required this.maxDb,
    this.label,
  });

  final int index;
  final double frequencyHz;
  final double minDb;
  final double maxDb;
  final String? label;

  String get frequencyLabel {
    if (label != null) return label!;
    if (frequencyHz >= 1000) {
      final k = frequencyHz / 1000;
      return '${k.toStringAsFixed(k >= 10 ? 0 : 1)}k';
    }
    return frequencyHz.round().toString();
  }
}

/// Equalizer state.
///
/// Android implements this with `android.media.audiofx.Equalizer` attached to
/// the MediaPlayer audio session, so the bands are the ones the device really
/// exposes (usually five, sometimes more). iOS/AVPlayer has no equalizer in
/// this build: [available] stays false and the screen explains it instead of
/// pretending the sliders do something.
class AudioEffectsService extends ChangeNotifier {
  AudioEffectsService({PlaybackBridge bridge = const PlaybackBridge()})
      : _bridge = bridge;

  final PlaybackBridge _bridge;

  static const List<double> _standardFrequencies = <double>[
    60,
    230,
    910,
    3600,
    14000
  ];

  /// Curves are written against [_standardFrequencies] and resampled onto the
  /// bands the device actually reports.
  static const Map<String, List<double>> presets = <String, List<double>>{
    'Flat': <double>[0, 0, 0, 0, 0],
    'Bass Boost': <double>[7, 4, 0, 0, -1],
    'Vocal': <double>[-3, 0, 4, 5, 2],
    'Electronic': <double>[5, 2, -1, 3, 5],
    'Acoustic': <double>[3, 1, 1, 3, 4],
    'Loudness': <double>[6, 0, -2, 0, 6],
  };

  List<EqBand> _bands = const <EqBand>[
    EqBand(index: 0, frequencyHz: 60, minDb: -12, maxDb: 12, label: '60'),
    EqBand(index: 1, frequencyHz: 230, minDb: -12, maxDb: 12, label: '230'),
    EqBand(index: 2, frequencyHz: 910, minDb: -12, maxDb: 12, label: '910'),
    EqBand(index: 3, frequencyHz: 3600, minDb: -12, maxDb: 12, label: '3.6k'),
    EqBand(index: 4, frequencyHz: 14000, minDb: -12, maxDb: 12, label: '14k'),
  ];

  List<double> _gains = List<double>.filled(5, 0);
  bool _enabled = true;
  bool _available = false;
  bool _loaded = false;
  String _preset = 'Flat';

  bool get available => _available;
  bool get loaded => _loaded;
  bool get enabled => _enabled;
  String get preset => _preset;
  List<EqBand> get bands => List<EqBand>.unmodifiable(_bands);
  List<double> get gains => List<double>.unmodifiable(_gains);

  /// Asks the platform what it can do. Safe to call more than once.
  Future<void> load() async {
    final info = await _bridge.eqInfo();
    _loaded = true;
    if (info != null && info['available'] == true) {
      _available = true;
      final raw = info['bands'];
      if (raw is List) {
        final parsed = <EqBand>[];
        for (final entry in raw) {
          if (entry is! Map) continue;
          final hz = (entry['frequencyHz'] as num?)?.toDouble() ?? 0;
          final min = (entry['minMillibels'] as num?)?.toDouble() ?? -1500;
          final max = (entry['maxMillibels'] as num?)?.toDouble() ?? 1500;
          parsed.add(EqBand(
            index: (entry['index'] as num?)?.toInt() ?? parsed.length,
            frequencyHz: hz,
            minDb: min / 100,
            maxDb: max / 100,
          ));
        }
        if (parsed.isNotEmpty) {
          parsed.sort((a, b) => a.frequencyHz.compareTo(b.frequencyHz));
          _bands = List<EqBand>.unmodifiable(parsed);
          _gains = List<double>.filled(_bands.length, 0);
        }
      }
    }
    notifyListeners();
    await _apply();
  }

  Future<void> setEnabled(bool value) async {
    if (value == _enabled) return;
    _enabled = value;
    notifyListeners();
    await _apply();
  }

  Future<void> setGain(int index, double db) async {
    if (index < 0 || index >= _gains.length) return;
    final band = _bands[index];
    final clamped = db.clamp(band.minDb, band.maxDb).toDouble();
    if ((clamped - _gains[index]).abs() < 0.05) return;
    _gains[index] = clamped;
    _preset = 'Custom';
    notifyListeners();
    await _apply();
  }

  Future<void> applyPreset(String name) async {
    final curve = presets[name];
    if (curve == null) return;
    _preset = name;
    _gains = List<double>.generate(_bands.length, (i) {
      final hz = _bands[i].frequencyHz;
      final target = _curveValue(curve, hz);
      return target.clamp(_bands[i].minDb, _bands[i].maxDb).toDouble();
    });
    notifyListeners();
    await _apply();
  }

  Future<void> reset() async {
    _preset = 'Flat';
    _gains = List<double>.filled(_bands.length, 0);
    notifyListeners();
    await _apply();
  }

  /// Interpolates the five-point curve in log-frequency space.
  double _curveValue(List<double> curve, double hz) {
    if (hz <= _standardFrequencies.first) return curve.first;
    if (hz >= _standardFrequencies.last) return curve.last;
    for (var i = 0; i < _standardFrequencies.length - 1; i++) {
      final a = _standardFrequencies[i];
      final b = _standardFrequencies[i + 1];
      if (hz >= a && hz <= b) {
        final t = (hz - a) / (b - a);
        return curve[i] + (curve[i + 1] - curve[i]) * t;
      }
    }
    return 0;
  }

  Future<void> _apply() async {
    if (!_available) return;
    await _bridge.setEq(
      enabled: _enabled,
      millibels: _gains.map((db) => (db * 100).round()).toList(growable: false),
    );
  }
}
