import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/palette.dart';
import 'glass.dart';

/// Floating glass tab bar with a spring-sliding indicator, matching the
/// reference design: three destinations, labels under the icons, the active
/// pill gliding between slots instead of fading in place.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.index,
    required this.onSelect,
    this.items = defaultItems,
    this.compact = false,
  });

  final int index;
  final bool compact;
  final ValueChanged<int> onSelect;
  final List<GlassNavItem> items;

  static const List<GlassNavItem> defaultItems = <GlassNavItem>[
    GlassNavItem(Icons.home_outlined, 'Home'),
    GlassNavItem(Icons.public_rounded, 'YouTube'),
    GlassNavItem(Icons.local_library_outlined, 'Library'),
  ];

  @override
  Widget build(BuildContext context) {
    final count = items.length;
    final alignment = count <= 1
        ? Alignment.center
        : Alignment(-1 + 2 * index / (count - 1), 0);

    return GlassPanel(
      blur: 8,
      tint: 0.16,
      edgeOpacity: 0.55,
      borderRadius: BorderRadius.circular(32),
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        height: 52,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                alignment: alignment,
                duration: const Duration(milliseconds: 700),
                curve: Pal.spring,
                child: FractionallySizedBox(
                  widthFactor: 1 / count,
                  heightFactor: 1,
                  child: Padding(
                    padding: EdgeInsets.zero,
                    child: DecoratedBox(
                      key: const ValueKey('nav-indicator'),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        color: inkA(Colors.white, 0.22),
                        border: Border.all(
                            color: inkA(Colors.white, 0.10), width: 0.8),
                        boxShadow: [
                          BoxShadow(
                              color: inkA(Colors.white, 0.10),
                              blurRadius: 10,
                              spreadRadius: -2),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: List<Widget>.generate(count, (i) {
                final item = items[i];
                final active = i == index;
                return Expanded(
                  child: GestureDetector(
                    key: ValueKey('tab-$i'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (i == index) return;
                      HapticFeedback.selectionClick();
                      onSelect(i);
                    },
                    child: AnimatedOpacity(
                      opacity: active ? 1 : 0.72,
                      duration: const Duration(milliseconds: 400),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (items == defaultItems)
                            CustomPaint(
                                size: const Size.square(20),
                                painter: _TabGlyph(i))
                          else
                            Icon(item.icon, size: 20, color: Pal.ink),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 500),
                            curve: Pal.out,
                            height: compact ? 0 : 16,
                            clipBehavior: Clip.hardEdge,
                            decoration: const BoxDecoration(),
                            child: AnimatedOpacity(
                              opacity: compact ? 0 : 1,
                              duration: const Duration(milliseconds: 400),
                              child: Text(
                                item.label,
                                maxLines: 1,
                                style: T.caption.copyWith(
                                    fontSize: 11,
                                    height: 1.35,
                                    color: Pal.ink,
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

class GlassNavItem {
  const GlassNavItem(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// The three outline symbols share the same stroke and view box.
class _TabGlyph extends CustomPainter {
  const _TabGlyph(this.index);
  final int index;
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = Pal.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    switch (index) {
      case 0:
        canvas.drawPath(
            Path()
              ..moveTo(2.5, 8.4)
              ..lineTo(10, 2)
              ..lineTo(17.5, 8.4)
              ..lineTo(17.5, 17.5)
              ..lineTo(2.5, 17.5)
              ..close(),
            ink);
        break;
      case 1:
        canvas.drawCircle(const Offset(10, 10), 8.2, ink);
        canvas.drawOval(const Rect.fromLTRB(6.6, 1.8, 13.4, 18.2), ink);
        canvas.drawLine(const Offset(1.8, 10), const Offset(18.2, 10), ink);
        break;
      default:
        canvas.drawLine(const Offset(3, 3), const Offset(3, 17), ink);
        canvas.drawLine(const Offset(8, 3), const Offset(8, 17), ink);
        canvas.drawLine(const Offset(12, 3), const Offset(17, 17), ink);
    }
  }

  @override
  bool shouldRepaint(_TabGlyph oldDelegate) => oldDelegate.index != index;
}
