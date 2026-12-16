import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/track.dart';
import '../screens/now_playing_screen.dart';
import '../theme/palette.dart';
import 'art_image.dart';
import 'glass.dart';
import 'transitions.dart';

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
        return TweenAnimationBuilder<double>(
          duration: const Duration(milliseconds: 800),
          tween: Tween(begin: 0, end: 1),
          builder: (_, v, child) {
            final t = Pal.out.transform(v);
            return FractionalTranslation(
              translation: Offset(0, 1.3 * (1 - t)),
              child: Opacity(
                opacity:
                    const Interval(0, .625, curve: Curves.ease).transform(v),
                child: Transform.scale(scale: .9 + .1 * t, child: child),
              ),
            );
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).push(NowPlayingScreen.route()),
            child: GlassPanel(
              pressable: true,
              blur: 8,
              borderRadius: BorderRadius.circular(31),
              padding: const EdgeInsets.all(8),
              child: SizedBox(
                height: 46,
                child: Row(children: [
                  _Disc(track: track, playing: player.isPlaying),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                T.title.copyWith(fontSize: 15, height: 1.16)),
                        const SizedBox(height: 2),
                        Text(
                            player.error == null
                                ? track.artist
                                : 'Playback failed · Tap Play to retry',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.caption.copyWith(
                                fontSize: 13,
                                height: 1.1,
                                color: player.error == null
                                    ? Pal.inkSoft
                                    : Pal.amber)),
                      ],
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: player.toggle,
                    child: SizedBox.square(
                      dimension: 44,
                      child: PlayGlyph(playing: player.isPlaying, size: 24),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Disc extends StatefulWidget {
  const _Disc({required this.track, required this.playing});
  final Track track;
  final bool playing;
  @override
  State<_Disc> createState() => _DiscState();
}

class _DiscState extends State<_Disc> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 9));

  void _sync() {
    final play = widget.playing && !MediaQuery.disableAnimationsOf(context);
    if (play && !_spin.isAnimating) _spin.repeat();
    if (!play && _spin.isAnimating) _spin.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Disc oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _spin,
        child: SizedBox.square(
          dimension: 46,
          child: ArtImage(
            artPath: widget.track.artPath,
            seed: widget.track.id,
            cacheWidthPx: 160,
            borderRadius: BorderRadius.circular(23),
          ),
        ),
      );
}
