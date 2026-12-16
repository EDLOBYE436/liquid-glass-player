import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/palette.dart';

/// Animate only the first screenful. Off-screen items never wait in a long queue.
class RiseIn extends StatelessWidget {
  const RiseIn(
      {super.key,
      required this.index,
      required this.child,
      this.sheet = false});
  final int index;
  final Widget child;
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    if (index >= 12 || MediaQuery.disableAnimationsOf(context)) return child;
    final delay = sheet
        ? const [0, 70, 140, 200, 260, 320, 380, 440][index.clamp(0, 7)]
        : index * 55;
    final total = delay + (sheet ? 900 : 800);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Pal.out),
      child: child,
      builder: (_, t, item) =>
          motionFrame(item!, t, rise: 22, scale: .96, blur: 8),
    );
  }
}

Widget motionFrame(
  Widget child,
  double t, {
  required double rise,
  required double scale,
  required double blur,
  double? opacity,
}) {
  final sigma = blur * (1 - t);
  return Opacity(
    opacity: opacity ?? t,
    child: Transform.translate(
      offset: Offset(0, rise * (1 - t)),
      child: Transform.scale(
        scale: scale + (1 - scale) * t,
        child: ImageFiltered(
          enabled: sigma > .05,
          imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: child,
        ),
      ),
    ),
  );
}

/// Use pointer events for the press feedback so the parent tap and scroll
/// recognizers remain in charge of the actual action.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.down = .92});
  final Widget child;
  final double down;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;
  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerCancel: (_) => _set(false),
      onPointerUp: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed ? widget.down : 1,
        duration: Duration(milliseconds: widget.down == .96 ? 500 : 550),
        curve: Pal.spring,
        child: widget.child,
      ),
    );
  }
}

class PlayGlyph extends StatelessWidget {
  const PlayGlyph({super.key, required this.playing, required this.size});
  final bool playing;
  final double size;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(playing),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.linear,
      child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          size: size,
          color: Pal.ink,
          semanticLabel: playing ? 'Pause' : 'Play'),
      builder: (_, t, child) {
        final scale = t < .6
            ? .4 + .78 * Pal.spring.transform(t / .6)
            : 1.18 - .18 * Pal.spring.transform((t - .6) / .4);
        return Opacity(
          opacity: (t * 4).clamp(0.0, 1.0),
          child: Transform.rotate(
            angle: (Pal.spring.transform(t) - 1) * math.pi * 40 / 180,
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
    );
  }
}

Route<void> playerSheet(Widget child, {bool compact = false}) {
  return PageRouteBuilder<void>(
    opaque: !compact,
    barrierDismissible: compact,
    barrierLabel: compact ? 'Close' : null,
    barrierColor: compact ? Colors.black38 : null,
    transitionDuration: const Duration(milliseconds: 900),
    reverseTransitionDuration: const Duration(milliseconds: 900),
    pageBuilder: (_, animation, secondary) => Align(
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        widthFactor: 1,
        heightFactor: compact ? .72 : 1,
        child: ClipRRect(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(compact ? 40 : 0)),
          child: child,
        ),
      ),
    ),
    transitionsBuilder: (_, animation, secondary, page) {
      final progress = animation.drive(CurveTween(curve: Pal.out));
      return SlideTransition(
        position:
            Tween(begin: Offset(0, compact ? .76 : 1.05), end: Offset.zero)
                .animate(progress),
        child: ScaleTransition(
          scale: Tween(begin: .96, end: 1.0).animate(progress),
          child: page,
        ),
      );
    },
  );
}
