import 'package:flutter/scheduler.dart';
import 'package:flutter/foundation.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/motion_service.dart';
import '../theme/palette.dart';

/// Slow-drifting colour field behind the glass, modelled on the reference
/// "Glass Music" backdrop: three large fields with soft edges
/// on a deep violet canvas, breathing with the beat.
///
/// The frame clock freezes when the route is hidden or motion is disabled.
class LiquidBackground extends StatefulWidget {
  const LiquidBackground({
    super.key,
    this.intensity = 1.0,
    this.accents = defaultAccents,
    this.beat = false,
    this.motion,
    this.moving = true,
  });

  static const List<Color> defaultAccents = <Color>[
    Pal.amber,
    Pal.violet,
    Pal.rose
  ];

  final double intensity;
  final List<Color> accents;

  /// True while audio plays: the blobs swell and the scrim breathes.
  final bool beat;

  /// Device tilt used for a few pixels of parallax.
  final MotionService? motion;

  /// When false the field holds still and the clock stops ticking.
  final bool moving;

  @override
  State<LiquidBackground> createState() => _LiquidBackgroundState();
}

class _LiquidBackgroundState extends State<LiquidBackground>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _clock = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker(_tick);
  Duration? _last;

  void _tick(Duration elapsed) {
    final last = _last;
    _last = elapsed;
    if (last != null) _clock.value += (elapsed - last).inMicroseconds / 1e6;
  }

  void _sync() {
    final active = widget.moving && TickerMode.of(context);
    if (_ticker.isActive == active) return;
    _last = null;
    if (active) {
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant LiquidBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moving != widget.moving) _sync();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: TweenAnimationBuilder<List<Color>>(
        tween: _AccentsTween(widget.accents),
        duration: const Duration(milliseconds: 1600),
        curve: Curves.ease,
        builder: (context, colors, _) => CustomPaint(
          painter: _AuroraPainter(
            clock: _clock,
            intensity: widget.intensity,
            accents: colors,
            beat: widget.beat && widget.moving,
            motion: widget.motion,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _AccentsTween extends Tween<List<Color>> {
  _AccentsTween(List<Color> colors) : super(begin: colors, end: colors);
  @override
  List<Color> lerp(double t) => [
        for (var i = 0; i < math.min(begin!.length, end!.length); i++)
          Color.lerp(begin![i], end![i], t)!,
      ];
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.clock,
    required this.intensity,
    required this.accents,
    required this.beat,
    this.motion,
  }) : super(repaint: Listenable.merge(<Listenable?>[clock, motion]));

  final ValueNotifier<double> clock;
  final double intensity;
  final List<Color> accents;
  final bool beat;
  final MotionService? motion;

  Color get _top => accents.isNotEmpty ? accents[0] : Pal.amber;
  Color get _mid => accents.length > 1 ? accents[1] : Pal.violet;
  Color get _low => accents.length > 2 ? accents[2] : Pal.rose;

  // Independent alternating cycles avoid a jump when the longest one ends.
  double _phase(double seconds, double duration) {
    final turns = (seconds / duration) % 2;
    return Curves.easeInOut.transform(turns <= 1 ? turns : 2 - turns);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = Pal.bg);
    final t = clock.value;
    final a = _phase(t, 10), b = _phase(t, 13), c = _phase(t, 16);
    final w = size.width, h = size.height;
    final tilt = Offset((motion?.x ?? 0) * 10, (motion?.y ?? 0) * 10);
    final pulse = beat
        ? math.pow((1 - math.cos(4 * math.pi * t)) / 2, 3).toDouble()
        : 0.0;
    final radius = 170 * (1 + .11 * pulse) * (.85 + .15 * intensity);
    final opacity = .58 + .06 * pulse;
    _blob(canvas, Offset(80 + .45 * w * a, h * (.06 + .45 * a) + 170) + tilt,
        radius, _top, opacity);
    _blob(
        canvas,
        Offset(w - 50 - .45 * w * b, h * (.34 - .30 * b) + 170) - tilt,
        radius,
        _mid,
        opacity);
    _blob(
        canvas,
        Offset(w * (.10 + .40 * c) + 170, h - 80 - .45 * h * c) + tilt,
        radius,
        _low,
        opacity);
  }

  // Approximate a 60 px Gaussian edge directly in the gradient to avoid a
  // full-screen blur pass on each display refresh.
  void _blob(
      Canvas canvas, Offset center, double radius, Color color, double alpha) {
    final bounds = Rect.fromCircle(center: center, radius: radius + 112);
    canvas.drawOval(
        bounds,
        Paint()
          ..shader = RadialGradient(
            colors: [
              for (final weight in const [1.0, .97, .82, .50, .16, .03, 0.0])
                inkA(color, alpha * weight)
            ],
            stops: const [0, .28, .46, .60, .76, .90, 1],
          ).createShader(bounds));
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.intensity != intensity ||
      oldDelegate.beat != beat ||
      oldDelegate.clock != clock ||
      oldDelegate.motion != motion ||
      !listEquals(accents, oldDelegate.accents);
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
            colors: [
              inkA(Pal.bg, 0.0),
              inkA(Pal.bg, 0.45),
              inkA(Pal.bgDeep, 0.88)
            ],
            stops: const [0.35, 0.78, 1.0],
          ),
        ),
      ),
    );
  }
}
