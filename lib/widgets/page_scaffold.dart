import 'package:flutter/material.dart';

import '../theme/palette.dart';
import 'aura_background.dart';
import 'glass.dart';
import 'controls.dart';

/// Standard pushed page: alive background, floating header and a scrollable
/// body. Keeps every secondary screen on the same grid.
class GlassPage extends StatelessWidget {
  const GlassPage({
    super.key,
    required this.title,
    required this.child,
    this.onBack,
    this.trailing,
    this.bottomBar,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 0),
    this.intensity = 0.9,
  });

  final String title;
  final Widget child;
  final VoidCallback? onBack;
  final Widget? trailing;
  final Widget? bottomBar;
  final EdgeInsets padding;
  final double intensity;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.bg,
      body: Stack(
        children: [
          Positioned.fill(child: AuraBackground(intensity: intensity)),
          SafeArea(
            child: Column(
              children: [
                GlassPageHeader(
                  title: title,
                  onBack: onBack ?? () => Navigator.of(context).maybePop(),
                  trailing: trailing,
                ),
                Expanded(
                  child: Padding(padding: padding, child: child),
                ),
                if (bottomBar != null) bottomBar!,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Frosted bottom sheet used by pickers and action menus.
Future<R?> showGlassSheet<R>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<Widget> children,
}) {
  return showModalBottomSheet<R>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: inkA(Colors.black, 0.55),
    isScrollControlled: true,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: GlassPanel(
        blur: 36,
        tint: 0.14,
        edgeOpacity: 0.30,
        borderRadius: BorderRadius.circular(28),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: inkA(Colors.white, 0.28),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(title, style: T.title.copyWith(fontSize: 17)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle, style: T.caption.copyWith(height: 1.4)),
              ],
              const SizedBox(height: 12),
              ...children,
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Shared fade + rise transition for pushed pages.
Route<R> glassRoute<R>(WidgetBuilder builder) {
  return PageRouteBuilder<R>(
    transitionDuration: const Duration(milliseconds: 360),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, animation, secondaryAnimation) => builder(context),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero)
                  .animate(curved),
          child: child,
        ),
      );
    },
  );
}
