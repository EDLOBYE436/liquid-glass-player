import 'package:flutter/material.dart';

import '../theme/palette.dart';
import 'glass.dart';

/// Big screen title with optional trailing widget.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: T.display),
                if (subtitle != null) ...[
                  const SizedBox(height: 5),
                  Text(subtitle!, style: T.caption),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Translucent search pill.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hint = 'Songs, artists, albums',
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: GlassPanel(
        blur: 18,
        tint: 0.07,
        edgeOpacity: 0.16,
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            const Icon(Icons.search_rounded, size: 18, color: Pal.inkFaint),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                cursorColor: Pal.teal,
                cursorWidth: 1.6,
                style: T.body.copyWith(color: Pal.ink),
                decoration: InputDecoration(
                  isDense: true,
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText: hint,
                  hintStyle: T.body.copyWith(color: Pal.inkFaint),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                if (value.text.isEmpty) return const SizedBox(width: 2);
                return GestureDetector(
                  onTap: () {
                    controller.clear();
                    onChanged('');
                  },
                  child: const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(Icons.close_rounded, size: 16, color: Pal.inkSoft),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton rows shown while the media scan runs.
class LoadingTracks extends StatefulWidget {
  const LoadingTracks({super.key});

  @override
  State<LoadingTracks> createState() => _LoadingTracksState();
}

class _LoadingTracksState extends State<LoadingTracks> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pulse = 0.04 + _controller.value * 0.05;
        return ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 160),
          itemCount: 8,
          itemBuilder: (context, index) => Container(
            height: 64,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: inkA(Colors.white, pulse),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        );
      },
    );
  }
}

/// Centred glass card for empty and permission states.
class GlassMessage extends StatelessWidget {
  const GlassMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actions = const <Widget>[],
  });

  final IconData icon;
  final String title;
  final String message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 40, 28, 120),
        child: GlassPanel(
          blur: 28,
          tint: 0.10,
          borderRadius: BorderRadius.circular(30),
          padding: const EdgeInsets.fromLTRB(24, 30, 24, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [inkA(Pal.teal, 0.24), inkA(Pal.violet, 0.20)],
                  ),
                  border: Border.all(color: inkA(Colors.white, 0.16)),
                ),
                child: Icon(icon, size: 28, color: Pal.ink),
              ),
              const SizedBox(height: 18),
              Text(title, textAlign: TextAlign.center, style: T.display.copyWith(fontSize: 22)),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: T.body.copyWith(color: Pal.inkSoft, height: 1.45),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 22),
                Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: actions),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Primary action button in the glass language: filled tint, hairline edge.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          gradient: primary
              ? LinearGradient(colors: [inkA(Pal.teal, 0.30), inkA(Pal.violet, 0.26)])
              : null,
          color: primary ? null : inkA(Colors.white, 0.07),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: primary ? inkA(Pal.teal, 0.45) : inkA(Colors.white, 0.14),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: Pal.ink),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: T.body.copyWith(color: Pal.ink, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
