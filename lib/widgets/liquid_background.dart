import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/palette.dart';

/// Slow-drifting colour field behind the glass.
///
/// Four soft radial gradients move on independent sine paths. Repaints are
/// driven by a 14 Hz [ValueNotifier] rather than a full frame ticker: every
/// repaint invalidates the backdrop filters layered on top, so the background
/// is deliberately cheaper than the content it sits behind.
class LiquidBackground extends StatefulWidget {
  const LiquidBackground({
    super.key,
    this.intensity = 1.0,
    this.cycle = const Duration(seconds: 48),
    this.accents = defaultAccents,
  });

  static const List<Color> defaultAccents = <Color>[Pal.amber, Pal.violet, Pal.rose];

  final double intensity;
  final Duration cycle;

  /// Three hues, top to bottom. The player swaps these for the album palette.
  final List<Color> accents;

  @override
  State<LiquidBackground> createState() => _LiquidBackgroundState();
}

class _LiquidBackgroundState extends State<LiquidBackground> {
  static const Duration _step = Duration(milliseconds: 70);

  final ValueNotifier<double> _clock = ValueNotifier<double>(0);
  Timer? _timer;
  double _elapsedMs = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_step, (timer) {
      _elapsedMs += _step.inMilliseconds;
      _clock.value = (_elapsedMs % widget.cycle.inMilliseconds) / widget.cycle.inMilliseconds;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _AuroraPainter(clock: _clock, intensity: widget.intensity, accents: widget.accents),
        size: Size.infinite,
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({required this.clock, required this.intensity, required this.accents})
      : super(repaint: clock);

  final ValueNotifier<double> clock;
  final double intensity;
  final List<Color> accents;

  Color get _top => accents.isNotEmpty ? accents[0] : Pal.amber;
  Color get _mid => accents.length > 1 ? accents[1] : Pal.violet;
  Color get _low => accents.length > 2 ? accents[2] : Pal.rose;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Pal.bgDeep, Pal.bg, Color(0xFF080A13)],
        ).createShader(rect),
    );

    final t = clock.value * math.pi * 2;
    final w = size.width;
    final h = size.height;

    _blob(canvas, Offset(w * (0.18 + 0.12 * math.sin(t * 0.7)), h * (0.10 + 0.05 * math.cos(t * 0.9))),
        w * 0.95, _mid, 0.52);
    _blob(canvas, Offset(w * (0.92 + 0.08 * math.cos(t * 0.6)), h * (0.32 + 0.08 * math.sin(t * 0.8))),
        w * 0.78, _top, 0.30);
    _blob(canvas, Offset(w * (0.48 + 0.22 * math.sin(t * 0.5 + 1.7)), h * (0.88 + 0.05 * math.cos(t * 0.4))),
        w * 0.90, _low, 0.24);
    _blob(canvas, Offset(w * (0.76 + 0.10 * math.sin(t * 0.35 + 3.1)), h * 0.03),
        w * 0.55, _top, 0.16);
  }

  void _blob(Canvas canvas, Offset center, double radius, Color color, double alpha) {
    final peak = alpha * intensity;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [inkA(color, peak), inkA(color, peak * 0.36), inkA(color, 0)],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.intensity != intensity || !_sameAccents(oldDelegate.accents);

  bool _sameAccents(List<Color> other) {
    for (var i = 0; i < 3; i++) {
      final a = i < accents.length ? accents[i] : null;
      final b = i < other.length ? other[i] : null;
      if (a != b) return false;
    }
    return true;
  }
}

/// Darkens the edges so text always keeps contrast over the moving colour.
class Vignette extends StatelessWidget {
  const Vignette({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 1.1,
            colors: [inkA(Pal.bg, 0.0), inkA(Pal.bg, 0.55), inkA(Pal.bgDeep, 0.92)],
            stops: const [0.35, 0.75, 1.0],
          ),
        ),
      ),
    );
  }
}
