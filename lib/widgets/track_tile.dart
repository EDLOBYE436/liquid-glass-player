import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/track.dart';
import '../theme/palette.dart';
import 'art_image.dart';

/// One row in a track list.
///
/// Deliberately has no backdrop filter: rows are cheap translucent cards, so a
/// 2000-song list scrolls at frame rate. The glow is a plain gradient.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.isCurrent = false,
    this.isPlaying = false,
    this.showArt = true,
    this.margin = const EdgeInsets.only(bottom: 8),
  });

  final Track track;
  final VoidCallback onTap;
  final bool isCurrent;
  final bool isPlaying;
  final bool showArt;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        margin: margin,
        padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
        decoration: BoxDecoration(
          color: isCurrent ? inkA(Pal.teal, 0.10) : inkA(Colors.white, 0.045),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isCurrent ? inkA(Pal.teal, 0.32) : inkA(Colors.white, 0.065),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            if (showArt)
              SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ArtImage(
                        artPath: track.artPath,
                        seed: track.album,
                        cacheWidthPx: 140,
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    if (isCurrent)
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: inkA(Colors.black, 0.45),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Center(
                            child: PlayingBars(
                              active: isPlaying,
                              color: Pal.teal,
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (showArt) const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.title.copyWith(
                      color: isCurrent ? Pal.teal : Pal.ink,
                      fontSize: 15.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${track.artist} · ${track.album}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(track.durationLabel, style: T.mono),
          ],
        ),
      ),
    );
  }
}

/// Three-bar equalizer; animates only when [active].
class PlayingBars extends StatefulWidget {
  const PlayingBars({super.key, required this.active, this.color = Pal.teal, this.size = 16});

  final bool active;
  final Color color;
  final double size;

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant PlayingBars oldWidget) {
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
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final phase = _controller.value * math.pi * 2;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List<Widget>.generate(3, (i) {
              final wave = widget.active ? (math.sin(phase + i * 1.9) + 1) / 2 : 0.35;
              final height = widget.size * (0.25 + wave * 0.75);
              return Container(
                width: widget.size / 5,
                height: height,
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(widget.size / 5),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
