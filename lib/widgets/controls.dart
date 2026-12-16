import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/palette.dart';
import 'glass.dart';

/// Pill switch in the glass language: no material ink, no elevation.
class GlassSwitch extends StatelessWidget {
  const GlassSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.width = 51,
    this.height = 31,
    this.activeColor = Pal.green,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final double width;
  final double height;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          width: width,
          height: height,
          padding: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            color: value ? activeColor : inkA(Colors.white, 0.16),
            borderRadius: BorderRadius.circular(height),
            border: Border.all(
              color:
                  value ? inkA(Colors.white, 0.24) : inkA(Colors.white, 0.10),
            ),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 550),
            curve: Pal.spring,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: height - 4,
              height: height - 4,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: inkA(Colors.black, 0.35),
                    blurRadius: 5,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Uppercase group heading, matching the "LYRICS / PLAYBACK" rhythm.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text,
      {super.key,
      this.trailing,
      this.padding = const EdgeInsets.fromLTRB(6, 22, 6, 8)});

  final String text;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(child: Text(text.toUpperCase(), style: T.label)),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Rounded glass card that stacks rows with hairline dividers.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup(
      {super.key, required this.children, this.padding = EdgeInsets.zero});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
            Divider(height: 1, thickness: 1, color: inkA(Colors.white, 0.07)));
      }
      rows.add(children[i]);
    }
    return GlassPanel(
      blur: 8,
      tint: 0.16,
      edgeOpacity: 0.6,
      borderRadius: BorderRadius.circular(24),
      padding: padding,
      child: Column(children: rows),
    );
  }
}

/// One settings line: title, optional value, optional trailing control.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.icon,
    this.trailing,
    this.onTap,
    this.chevron = false,
    this.enabled = true,
    this.tint,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final bool enabled;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final interactive = enabled && (onTap != null || trailing != null);
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: tint ?? Pal.inkSoft),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: T.body
                      .copyWith(color: Pal.ink, fontWeight: FontWeight.w500),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: T.caption),
                ],
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 10),
            Text(value!, style: T.caption.copyWith(color: Pal.inkSoft)),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
          if (chevron)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Icon(Icons.chevron_right_rounded,
                  size: 20, color: Pal.inkFaint),
            ),
        ],
      ),
    );

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: interactive ? onTap : null,
        child: content,
      ),
    );
  }
}

/// Centered pill title with an optional back button and trailing action.
class GlassPageHeader extends StatelessWidget {
  const GlassPageHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Row(
        children: [
          if (onBack != null)
            GlassIconButton(
              icon: Icons.arrow_back_ios_new_rounded,
              size: 40,
              iconSize: 15,
              onTap: onBack,
            )
          else
            const SizedBox(width: 40),
          Expanded(
            child: Center(
              child: GlassPanel(
                blur: 18,
                tint: 0.07,
                edgeOpacity: 0.16,
                borderRadius: BorderRadius.circular(999),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                child: Text(title, style: T.title.copyWith(fontSize: 15)),
              ),
            ),
          ),
          if (trailing != null) trailing! else const SizedBox(width: 40),
        ],
      ),
    );
  }
}

/// Vertical equalizer band. Bipolar: the fill grows out of 0 dB.
class EqBandSlider extends StatelessWidget {
  const EqBandSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.height = 168,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final normalized =
        max <= min ? 0.5 : ((value - min) / (max - min)).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        void update(Offset local) {
          final next = 1 - (local.dy / height).clamp(0.0, 1.0);
          onChanged(min + (max - min) * next);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => update(d.localPosition),
          onVerticalDragUpdate: (d) => update(d.localPosition),
          child: SizedBox(
            height: height,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: normalized.toDouble()),
              curve: Pal.spring,
              duration: const Duration(milliseconds: 700),
              builder: (_, v, child) => CustomPaint(
                painter: _BandPainter(value: v.clamp(0.0, 1.0)),
                child: child,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter({required this.value});

  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    const trackWidth = 5.0;
    final centerX = size.width / 2;
    final top = 8.0;
    final bottom = size.height - 8;
    final usable = bottom - top;
    final radius = Radius.circular(trackWidth);

    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX - trackWidth / 2, top, trackWidth, usable),
      radius,
    );
    canvas.drawRRect(track, Paint()..color = inkA(Colors.white, 0.10));

    final midY = top + usable * 0.5;
    final knobY = bottom - usable * value;

    if ((knobY - midY).abs() > 0.5) {
      final fill = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          centerX - trackWidth / 2,
          math.min(midY, knobY),
          centerX + trackWidth / 2,
          math.max(midY, knobY),
        ),
        radius,
      );
      canvas.drawRRect(
        fill,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Pal.teal, Pal.violet],
          ).createShader(Rect.fromLTRB(0, top, size.width, bottom)),
      );
    }

    canvas.drawCircle(
      Offset(centerX, knobY),
      11,
      Paint()
        ..shader = RadialGradient(
          colors: [inkA(Pal.teal, 0.35), inkA(Pal.teal, 0.0)],
        ).createShader(
            Rect.fromCircle(center: Offset(centerX, knobY), radius: 11)),
    );
    canvas.drawCircle(Offset(centerX, knobY), 6, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(centerX, knobY),
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = inkA(Colors.white, 0.6),
    );
  }

  @override
  bool shouldRepaint(covariant _BandPainter oldDelegate) =>
      oldDelegate.value != value;
}

/// Animated spectrum bars for the equalizer header.
class SpectrumBars extends StatefulWidget {
  const SpectrumBars(
      {super.key, required this.active, this.height = 74, this.bars = 32});

  final bool active;
  final double height;
  final int bars;

  @override
  State<SpectrumBars> createState() => _SpectrumBarsState();
}

class _SpectrumBarsState extends State<SpectrumBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant SpectrumBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value * math.pi * 2;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List<Widget>.generate(widget.bars, (i) {
              final phase = i * 0.55;
              final wave = (math.sin(t * 1.3 + phase) + 1) / 2;
              final secondary = (math.sin(t * 2.1 + phase * 0.7) + 1) / 2;
              final energy =
                  widget.active ? (wave * 0.65 + secondary * 0.35) : 0.22;
              final factor = 0.15 + energy * 0.85;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.6),
                  child: FractionallySizedBox(
                    heightFactor: factor.clamp(0.08, 1.0),
                    alignment: Alignment.bottomCenter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: const LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Pal.teal, Pal.violet],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
