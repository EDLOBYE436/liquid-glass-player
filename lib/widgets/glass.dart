import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/palette.dart';

/// Global multiplier for glass tint/blur, driven by the "Glass intensity"
/// slider in Settings. Panels read it from the widget tree so every surface on
/// screen responds to the same value without threading a parameter through.
class GlassScope extends InheritedWidget {
  const GlassScope({super.key, required this.value, required super.child});

  final double value;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassScope>()?.value ?? 1.0;

  @override
  bool updateShouldNotify(GlassScope oldWidget) => oldWidget.value != value;
}

/// A frosted glass surface.
///
/// Layering, top to bottom:
///   1. optional outer shadow (unclipped)
///   2. BackdropFilter — the actual refraction of whatever is behind
///   3. translucent white gradient tint
///   4. diagonal specular sheen
///   5. a 1 px gradient edge that is brightest top-left and bottom-right
///
/// Set [blur] to 0 for list rows: back-drop filters are the most expensive part
/// of this look, so only chrome (nav bar, mini player, sheets, controls) pays
/// for them.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.blur = 22,
    this.tint = 0.10,
    this.padding = EdgeInsets.zero,
    this.glow = true,
    this.edgeOpacity = 0.24,
    this.sheen = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final double tint;
  final EdgeInsets padding;
  final bool glow;
  final double edgeOpacity;
  final bool sheen;

  @override
  Widget build(BuildContext context) {
    final k = GlassScope.of(context);
    final effectiveTint = (tint * k).clamp(0.0, 0.42).toDouble();
    final effectiveBlur = (blur * (0.55 + 0.45 * k)).clamp(0.0, 60.0).toDouble();
    final effectiveEdge = (edgeOpacity * k).clamp(0.0, 0.6).toDouble();

    final inner = Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  inkA(Colors.white, effectiveTint + 0.05),
                  inkA(Colors.white, effectiveTint * 0.45),
                ],
              ),
            ),
          ),
        ),
        if (sheen)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 96,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(borderRadius.topLeft.y)),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [inkA(Colors.white, 0.13), inkA(Colors.white, 0.0)],
                    stops: const [0.0, 1.0],
                  ),
                ),
              ),
            ),
          ),
        Padding(padding: padding, child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _GlassEdgePainter(borderRadius, effectiveEdge)),
          ),
        ),
      ],
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: glow
            ? [
                BoxShadow(
                  color: inkA(Colors.black, 0.55),
                  blurRadius: 34,
                  spreadRadius: -12,
                  offset: const Offset(0, 16),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: effectiveBlur > 0
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: effectiveBlur, sigmaY: effectiveBlur),
                child: inner,
              )
            : inner,
      ),
    );
  }
}

class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter(this.radius, this.opacity);

  final BorderRadius radius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          inkA(Colors.white, opacity),
          inkA(Colors.white, opacity * 0.22),
          inkA(Colors.white, opacity * 0.85),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(rect);
    canvas.drawRRect(radius.toRRect(rect), paint);
  }

  @override
  bool shouldRepaint(covariant _GlassEdgePainter oldDelegate) =>
      oldDelegate.opacity != opacity || oldDelegate.radius != radius;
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
    final color = active ? activeColor : Pal.inkSoft;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? inkA(activeColor, 0.14) : inkA(Colors.white, 0.06),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? inkA(activeColor, 0.4) : inkA(Colors.white, 0.10),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
            ],
            Text(label, style: T.caption.copyWith(color: color, fontWeight: FontWeight.w600)),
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
    this.size = 50,
    this.iconSize = 21,
    this.active = false,
    this.activeColor = Pal.teal,
    this.iconColor,
    this.tint = 0.09,
    this.blur = 20,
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
    final color = widget.iconColor ??
        (widget.active ? widget.activeColor : Pal.ink);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        scale: _pressed ? 0.92 : 1.0,
        child: GlassPanel(
          blur: widget.blur,
          tint: widget.active ? widget.tint + 0.07 : widget.tint,
          borderRadius: BorderRadius.circular(widget.size / 2),
          edgeOpacity: widget.active ? 0.34 : 0.20,
          glow: false,
          sheen: false,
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
  });

  /// 0..1
  final double value;
  final ValueChanged<double> onSeek;
  final ValueChanged<double>? onScrub;
  final Gradient gradient;
  final bool enabled;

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
    final next = (local.dx / width).clamp(0.0, 1.0).toDouble();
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
          onTapDown: (d) {
            _update(d.localPosition, width);
            _commit();
          },
          child: SizedBox(
            height: 28,
            width: width,
            child: CustomPaint(
              painter: _SliderPainter(value: _value, gradient: widget.gradient),
            ),
          ),
        );
      },
    );
  }
}

class _SliderPainter extends CustomPainter {
  _SliderPainter({required this.value, required this.gradient});

  final double value;
  final Gradient gradient;

  @override
  void paint(Canvas canvas, Size size) {
    const trackHeight = 4.0;
    const knobRadius = 6.5;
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
    canvas.drawRRect(trackRect, Paint()..color = inkA(Colors.white, 0.13));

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
        ..shader = gradient.createShader(Rect.fromLTRB(left, 0, right, size.height));
      canvas.drawRRect(progressRect, paint);

      canvas.drawCircle(
        Offset(knobX, centerY),
        14,
        Paint()
          ..shader = RadialGradient(
            colors: [inkA(Colors.white, 0.22), inkA(Colors.white, 0.0)],
          ).createShader(Rect.fromCircle(center: Offset(knobX, centerY), radius: 14)),
      );
    }

    canvas.drawCircle(
      Offset(knobX, centerY),
      knobRadius,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _SliderPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.gradient != gradient;
}
