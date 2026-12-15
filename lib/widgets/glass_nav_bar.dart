import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/palette.dart';
import 'glass.dart';

/// Floating glass tab bar.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.index,
    required this.onSelect,
  });

  final int index;
  final ValueChanged<int> onSelect;

  static const List<_NavItem> _items = <_NavItem>[
    _NavItem(Icons.library_music_rounded, 'Library'),
    _NavItem(Icons.graphic_eq_rounded, 'Songs'),
    _NavItem(Icons.album_rounded, 'Albums'),
    _NavItem(Icons.people_alt_rounded, 'Artists'),
  ];

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      blur: 34,
      tint: 0.11,
      edgeOpacity: 0.28,
      borderRadius: BorderRadius.circular(30),
      padding: const EdgeInsets.all(6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List<Widget>.generate(_items.length, (i) {
          final item = _items[i];
          final active = i == index;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (i == index) return;
                HapticFeedback.selectionClick();
                onSelect(i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  color: active ? inkA(Colors.white, 0.13) : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: active ? inkA(Colors.white, 0.20) : Colors.transparent,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.icon,
                      size: 20,
                      color: active ? Pal.ink : Pal.inkFaint,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.label,
                      maxLines: 1,
                      style: T.caption.copyWith(
                        fontSize: 10.5,
                        color: active ? Pal.ink : Pal.inkFaint,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.icon, this.label);
  final IconData icon;
  final String label;
}
