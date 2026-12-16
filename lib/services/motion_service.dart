import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'bridge.dart';

/// Device tilt, normalised to -1..1 on both axes.
///
/// Fed by the native accelerometer over an event channel. Widgets use it for
/// small parallax offsets so the floating chrome reacts when the phone moves.
class MotionService extends ChangeNotifier {
  MotionService({bool autoStart = true}) {
    if (autoStart) start();
  }

  StreamSubscription<dynamic>? _subscription;
  double _x = 0;
  double _y = 0;
  bool _available = false;

  double get x => _x;
  double get y => _y;
  bool get available => _available;

  void start() {
    if (_subscription != null) return;
    try {
      _subscription = kMotionChannel.receiveBroadcastStream().listen(
        (event) {
          if (event is! Map) return;
          final nx = (event['x'] as num?)?.toDouble() ?? 0;
          final ny = (event['y'] as num?)?.toDouble() ?? 0;
          _available = true;
          if ((nx - _x).abs() < 0.004 && (ny - _y).abs() < 0.004) return;
          _x = nx.clamp(-1.0, 1.0);
          _y = ny.clamp(-1.0, 1.0);
          notifyListeners();
        },
        onError: (_) {},
        cancelOnError: false,
      );
    } on MissingPluginException {
      // Tests / desktop hosts have no sensor channel.
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}
