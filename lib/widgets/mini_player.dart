import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../screens/now_playing_screen.dart';
import '../theme/palette.dart';
import 'art_image.dart';
import 'glass.dart';

/// Persistent player bar sitting above the tab bar.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final track = player.current;
        if (track == null) return const SizedBox.shrink();

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).push(NowPlayingScreen.route()),
          child: GlassPanel(
            blur: 30,
            tint: 0.13,
            edgeOpacity: 0.30,
            borderRadius: BorderRadius.circular(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<Duration>(
                  valueListenable: player.position,
                  builder: (context, position, _) {
                    final total = player.duration.inMilliseconds;
                    final fraction = total <= 0
                        ? 0.0
                        : (position.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
                    return SizedBox(
                      height: 2.5,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ColoredBox(color: inkA(Colors.white, 0.10)),
                          ),
                          FractionallySizedBox(
                            widthFactor: fraction,
                            alignment: Alignment.centerLeft,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(gradient: Pal.accent),
                              child: SizedBox.expand(),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 42,
                        height: 42,
                        child: ArtImage(
                          artPath: track.artPath,
                          seed: track.album,
                          cacheWidthPx: 140,
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.title.copyWith(fontSize: 14.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.caption,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      _BareIconButton(
                        icon: Icons.skip_previous_rounded,
                        onTap: player.previous,
                      ),
                      _BareIconButton(
                        icon: player.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        onTap: player.toggle,
                        size: 42,
                        filled: true,
                      ),
                      _BareIconButton(
                        icon: Icons.skip_next_rounded,
                        onTap: player.next,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BareIconButton extends StatelessWidget {
  const _BareIconButton({
    required this.icon,
    this.onTap,
    this.size = 34,
    this.filled = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: filled
            ? BoxDecoration(
                shape: BoxShape.circle,
                color: inkA(Colors.white, 0.16),
                border: Border.all(color: inkA(Colors.white, 0.22)),
              )
            : null,
        child: Icon(icon, size: filled ? 24 : 22, color: Pal.ink),
      ),
    );
  }
}
