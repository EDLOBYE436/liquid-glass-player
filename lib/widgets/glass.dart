import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/glass_tuning.dart';
import 'transitions.dart';
import '../theme/palette.dart';

/// Live glass parameters, driven by the tuner in the Library tab. Panels read
/// the object from the widget tree so every surface responds to the same
/// values without threading parameters through each call site.
class GlassScope extends InheritedWidget {
  const GlassScope({super.key, required this.tuning, required super.child});

  final GlassTuning tuning;

  static GlassTuning of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassScope>()?.tuning ??
      const GlassTuning();

  @override
  bool updateShouldNotify(GlassScope oldWidget) => oldWidget.tuning != tuning;
}

/// A frosted glass surface, modelled on the reference "Glass Music" material.
///
/// Layering, top to bottom:
///   1. soft outer shadow (unclipped)
///   2. BackdropFilter — the actual blur of whatever sits behind
///   3. 135° white gradient tint (16% → 3% → 10% at the reference defaults)
///   4. radial specular highlight in the upper-left
///   5. a 1 px inner top highlight and a short inner bottom glow
///   6. a hairline border that is brighter than the fill
///
/// [pressable] adds the spring scale-down used by cards and buttons. Backdrop
/// filters are the expensive part of the look, so list rows should pass
/// `blur: 0` and rely on the tint only.
class GlassPanel extends StatefulWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.blur = 10,
    this.tint = 0.16,
    this.padding = EdgeInsets.zero,
    this.glow = true,
    this.edgeOpacity = 0.5,
    this.sheen = false,
    this.specular = 0.45,
    this.pressable = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final double tint;
  final EdgeInsets padding;
  final bool glow;
  final double edgeOpacity;
  final bool sheen;
  final double specular;
  final bool pressable;

  @override
  State<GlassPanel> createState() => _GlassPanelState();
}

class _GlassPanelState extends State<GlassPanel> {
  Offset? _light;

  @override
  Widget build(BuildContext context) {
    final tuning = GlassScope.of(context);
    final tintScale = tuning.tint / 0.16;
    final tint = (widget.tint * tintScale).clamp(0.0, 0.42).toDouble();
    final blur = (widget.blur * (tuning.frost / 8)).clamp(0.0, 40.0).toDouble();
    final edge = (widget.edgeOpacity * (0.82 + 0.18 * tintScale))
        .clamp(0.0, 0.8)
        .toDouble();
    final radius = widget.borderRadius;
    final refract = tuning.refract;
    final light = tuning.lightAlignment;
    final specular = widget.specular *
        (tuning.specular / 0.45).clamp(0.0, 2.2).toDouble() *
        (refract > 0 ? 1.0 : 0.0);

    final inner = Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: light,
                end: tuning.shadeAlignment,
                colors: [
                  inkA(Colors.white, tint),
                  inkA(Colors.white, tint * 0.2),
                  inkA(Colors.white, tint * 0.65),
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),
        ),
        if (specular > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(builder: (_, bounds) {
                final w = bounds.maxWidth;
                final h = bounds.maxHeight;
                if (w <= 0 || h <= 0) return const SizedBox.shrink();
                final spot = _light;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: RadialGradient(
                      center: spot == null
                          ? Alignment(light.x * .566, light.y * 1.414)
                          : Alignment(2 * spot.dx / w - 1, 2 * spot.dy / h - 1),
                      radius: 78 / bounds.biggest.shortestSide,
                      colors: [
                        inkA(Colors.white, .8 * specular),
                        Colors.transparent
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        if (widget.sheen)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: light,
                    end: tuning.shadeAlignment,
                    colors: [inkA(Colors.white, 0.10), Colors.transparent],
                    stops: const [0.0, 0.55],
                  ),
                ),
              ),
            ),
          ),
        // Inner top highlight: the bright rim light of the material.
        Positioned(
          left: radius.topLeft.x.clamp(0, 32) * 0.6,
          right: radius.topRight.x.clamp(0, 32) * 0.6,
          top: 0.6,
          height: 1.2 * (0.85 + 0.15 * refract),
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  colors: [
                    inkA(Colors.white, 0.06),
                    inkA(
                        Colors.white,
                        (0.55 * (0.75 + 0.25 * refract))
                            .clamp(0.0, 0.8)
                            .toDouble()),
                    inkA(Colors.white, 0.10),
                  ],
                  stops: const [0.0, 0.4, 1.0],
                ),
              ),
            ),
          ),
        ),
        // Inner bottom bounce light.
        Positioned(
          left: 3,
          right: 3,
          bottom: 1,
          height: 7,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    inkA(
                      Colors.white,
                      (0.10 * (0.6 + 0.4 * refract))
                          .clamp(0.0, 0.18)
                          .toDouble(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Refraction rim: a soft inner band that thickens with the slider.
        if (refract > 0.02)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: inkA(Colors.white, 0.035 * refract),
                    width: 2.0 + refract,
                  ),
                ),
              ),
            ),
          ),
        Padding(padding: widget.padding, child: widget.child),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _GlassEdgePainter(radius, edge, specular > 0, refract),
            ),
          ),
        ),
      ],
    );

    final panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: widget.glow
            ? [
                BoxShadow(
                  color: inkA(const Color(0xFF07030F), 0.5),
                  blurRadius: 36,
                  spreadRadius: -14,
                  offset: const Offset(0, 18),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: blur > 0
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: inner,
              )
            : inner,
      ),
    );

    final surface = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => setState(() => _light = e.localPosition),
      onPointerMove: (e) => setState(() => _light = e.localPosition),
      onPointerUp: (_) => setState(() => _light = null),
      onPointerCancel: (_) => setState(() => _light = null),
      child: panel,
    );
    return widget.pressable ? PressScale(child: surface) : surface;
  }
}

class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter(this.radius, this.opacity, this.bright, this.refract);

  final BorderRadius radius;
  final double opacity;
  final bool bright;
  final double refract;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 + refract * 0.18
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          inkA(Colors.white, (bright ? 1.35 : 0.6) * opacity.clamp(0.0, 1.0)),
          inkA(Colors.white, 0.68 * opacity.clamp(0.0, 1.0)),
          inkA(Colors.white, 0.48 * opacity.clamp(0.0, 1.0)),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawRRect(radius.toRRect(rect.deflate(0.5)).scaleRadii(), paint);
  }

  @override
  bool shouldRepaint(covariant _GlassEdgePainter oldDelegate) =>
      oldDelegate.opacity != opacity ||
      oldDelegate.radius != radius ||
      oldDelegate.bright != bright ||
      oldDelegate.refract != refract;
}

/// Small selectable pill — sort order, filters, queue shortcut.
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.active = false,
    this.activeColor = Pal.teal,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final color = active ? Pal.ink : Pal.inkSoft;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 420),
        curve: Pal.spring,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(
          color: active ? inkA(Colors.white, 0.26) : inkA(Colors.white, 0.08),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? inkA(Colors.white, 0.38) : inkA(Colors.white, 0.14),
            width: 1,
          ),
          boxShadow: active
              ? [BoxShadow(color: inkA(Colors.white, 0.10), blurRadius: 12)]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
            ],
            Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.caption.copyWith(
                        color: color,
                        fontWeight: FontWeight.w600,
                        fontSize: 14))),
          ],
        ),
      ),
    );
  }
}

/// Circular glass button used for transport controls and toolbar actions.
class GlassIconButton extends StatefulWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 46,
    this.iconSize = 20,
    this.active = false,
    this.activeColor = Pal.teal,
    this.iconColor,
    this.tint = 0.10,
    this.blur = 12,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final bool active;
  final Color activeColor;
  final Color? iconColor;
  final double tint;
  final double blur;

  @override
  State<GlassIconButton> createState() => _GlassIconButtonState();
}

class _GlassIconButtonState extends State<GlassIconButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final color =
        widget.iconColor ?? (widget.active ? widget.activeColor : Pal.ink);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 550),
        curve: Pal.spring,
        scale: _pressed ? 0.92 : 1.0,
        child: GlassPanel(
          blur: widget.blur,
          tint: widget.active ? widget.tint + 0.08 : widget.tint,
          borderRadius: BorderRadius.circular(widget.size / 2),
          edgeOpacity: widget.active ? 0.6 : 0.42,
          glow: false,
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Icon(widget.icon, size: widget.iconSize, color: color),
          ),
        ),
      ),
    );
  }
}

/// A glass slider: thin track, gradient progress, glowing knob.
class LiquidSlider extends StatefulWidget {
  const LiquidSlider({
    super.key,
    required this.value,
    required this.onSeek,
    this.onScrub,
    this.gradient = Pal.accent,
    this.enabled = true,
    this.white = false,
  });

  /// 0..1
  final double value;
  final ValueChanged<double> onSeek;
  final ValueChanged<double>? onScrub;
  final Gradient gradient;
  final bool enabled;
  final bool white;

  @override
  State<LiquidSlider> createState() => _LiquidSliderState();
}

class _LiquidSliderState extends State<LiquidSlider> {
  double? _drag;

  double get _value {
    final v = (_drag ?? widget.value).clamp(0.0, 1.0);
    return v.toDouble();
  }

  void _update(Offset local, double width) {
    if (!widget.enabled) return;
    if (width <= 20) return;
    final next = ((local.dx - 10) / (width - 20)).clamp(0.0, 1.0).toDouble();
    setState(() => _drag = next);
    widget.onScrub?.call(next);
  }

  void _commit() {
    if (_drag == null) return;
    final value = _drag!;
    setState(() => _drag = null);
    widget.onSeek(value);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) => _update(d.localPosition, width),
          onHorizontalDragUpdate: (d) => _update(d.localPosition, width),
          onHorizontalDragEnd: (_) => _commit(),
          onHorizontalDragCancel: _commit,
          onTapUp: (d) {
            _update(d.localPosition, width);
            _commit();
          },
          child: SizedBox(
            height: 28,
            width: width,
            child: TweenAnimationBuilder<double>(
              duration: const Duration(milliseconds: 450),
              curve: Pal.spring,
              tween: Tween(end: _drag == null ? 1.0 : 1.7),
              builder: (context, scale, child) => CustomPaint(
                  painter: _SliderPainter(
                scale: scale,
                value: _value,
                gradient: widget.white
                    ? const LinearGradient(colors: [Colors.white, Colors.white])
                    : widget.gradient,
              )),
            ),
          ),
        );
      },
    );
  }
}

class _SliderPainter extends CustomPainter {
  _SliderPainter(
      {required this.value, required this.gradient, required this.scale});
  final double scale;

  final double value;
  final Gradient gradient;

  @override
  void paint(Canvas canvas, Size size) {
    const trackHeight = 8.0;
    const knobRadius = 10.0;
    final centerY = size.height / 2;
    final left = knobRadius;
    final right = size.width - knobRadius;
    final usable = right - left;

    final trackRect = RRect.fromLTRBR(
      left,
      centerY - trackHeight / 2,
      right,
      centerY + trackHeight / 2,
      const Radius.circular(trackHeight),
    );
    canvas.drawRRect(trackRect, Paint()..color = inkA(Colors.white, 0.24));

    final knobX = left + usable * value;

    if (value > 0.001) {
      final progressRect = RRect.fromLTRBR(
        left,
        centerY - trackHeight / 2,
        knobX,
        centerY + trackHeight / 2,
        const Radius.circular(trackHeight),
      );
      final paint = Paint()
        ..shader =
            gradient.createShader(Rect.fromLTRB(left, 0, right, size.height));
      canvas.drawRRect(progressRect, paint);
    }

    final center = Offset(knobX, centerY);
    canvas.drawCircle(
        center + const Offset(0, 2),
        knobRadius * scale,
        Paint()
          ..color = Colors.black26
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawCircle(center, knobRadius * scale,
        Paint()..color = inkA(Colors.white, 1 - (scale - 1) * .8));
    canvas.drawCircle(
        center,
        knobRadius * scale,
        Paint()
          ..color = Colors.white70
          ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _SliderPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.scale != scale ||
      oldDelegate.gradient != gradient;
}
