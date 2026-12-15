import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/track.dart';
import '../theme/palette.dart';
import '../util/format.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/liquid_background.dart';
import '../widgets/track_tile.dart';

/// Shared track list used by album and artist detail screens.
class TrackListScreen extends StatelessWidget {
  const TrackListScreen({
    super.key,
    required this.title,
    required this.tracks,
    this.subtitle,
    this.artPath,
  });

  final String title;
  final List<Track> tracks;
  final String? subtitle;
  final String? artPath;

  static Route<void> route({
    required String title,
    required List<Track> tracks,
    String? subtitle,
    String? artPath,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (context, animation, secondaryAnimation) => TrackListScreen(
        title: title,
        tracks: tracks,
        subtitle: subtitle,
        artPath: artPath,
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.06, 0.02),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;

    return Scaffold(
      backgroundColor: Pal.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: LiquidBackground(intensity: 0.8)),
          const Positioned.fill(child: Vignette()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 20, 8),
                  child: Row(
                    children: [
                      GlassIconButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        size: 42,
                        iconSize: 16,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.title.copyWith(fontSize: 19),
                            ),
                            if (subtitle != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.caption,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 84,
                        height: 84,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: ArtImage(
                                artPath: artPath,
                                seed: title,
                                cacheWidthPx: 300,
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: inkA(Colors.white, 0.14)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${trackCount(tracks.length)} · '
                              '${formatDuration(tracks.fold(Duration.zero, (s, t) => s + t.duration))}',
                              style: T.caption,
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                GlassButton(
                                  label: 'Play all',
                                  icon: Icons.play_arrow_rounded,
                                  primary: true,
                                  onTap: tracks.isEmpty
                                      ? null
                                      : () => player.playTracks(tracks, startIndex: 0),
                                ),
                                const SizedBox(width: 8),
                                GlassIconButton(
                                  icon: Icons.shuffle_rounded,
                                  size: 40,
                                  iconSize: 18,
                                  onTap: tracks.isEmpty
                                      ? null
                                      : () {
                                          if (!player.shuffle) player.toggleShuffle();
                                          player.playTracks(
                                            List<Track>.from(tracks)..shuffle(),
                                            startIndex: 0,
                                          );
                                        },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: player,
                    builder: (context, _) {
                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                        itemCount: tracks.length,
                        itemBuilder: (context, index) {
                          final track = tracks[index];
                          final isCurrent = player.current?.id == track.id;
                          return TrackTile(
                            track: track,
                            showArt: artPath == null,
                            isCurrent: isCurrent,
                            isPlaying: isCurrent && player.isPlaying,
                            onTap: () => player.playTracks(tracks, startIndex: index),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
