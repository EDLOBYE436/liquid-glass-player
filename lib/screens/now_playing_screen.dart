import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' hide RepeatMode;

import '../app_scope.dart';
import '../models/track.dart';
import '../services/player_service.dart';
import '../theme/palette.dart';
import '../util/format.dart';
import '../widgets/art_image.dart';
import '../widgets/inline_video.dart';
import '../widgets/transitions.dart';
import '../widgets/aura_background.dart';
import '../widgets/glass.dart';
import '../widgets/liquid_background.dart';
import '../widgets/page_scaffold.dart';
import 'equalizer_screen.dart';
import 'lyrics_screen.dart';
import 'queue_screen.dart';
import 'track_list_screen.dart';

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  static Route<void> route() => playerSheet(const NowPlayingScreen());

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  late PlayerService player;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    player = AppScope.of(context).player;
    player.playerOpen = true;
  }

  @override
  void dispose() {
    player.playerOpen = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final player = scope.player;
    final collections = scope.collections;

    return Scaffold(
      backgroundColor: Pal.bg,
      body: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[player, collections]),
        builder: (context, _) {
          final track = player.current;
          if (track == null) {
            return const Center(child: Text('Nothing playing', style: T.body));
          }

          return Stack(
            children: [
              Positioned.fill(child: _ArtBackdrop(track: track)),
              SafeArea(
                child: LayoutBuilder(
                    builder: (context, bounds) => SingleChildScrollView(
                        physics: const ClampingScrollPhysics(),
                        child: SizedBox(
                            height: math.max(bounds.maxHeight,
                                player.online ? 664.0 : 540.0),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(24, 6, 24, 10),
                              child: Column(
                                children: [
                                  RiseIn(
                                      index: 0,
                                      sheet: true,
                                      child: _TopBar(track: track)),
                                  Expanded(
                                    child: LayoutBuilder(
                                      builder: (context, constraints) {
                                        if (player.online) {
                                          return InlineVideo(
                                              key: ValueKey(player.videoSerial),
                                              player: player,
                                              serial: player.videoSerial);
                                        }
                                        final size = math.min(
                                          math.min(
                                              300.0,
                                              MediaQuery.sizeOf(context).width *
                                                  .76),
                                          math.min(
                                              MediaQuery.sizeOf(context)
                                                      .height *
                                                  .34,
                                              math.max(0.0,
                                                  constraints.maxHeight - 12)),
                                        );
                                        return Center(
                                            child: RiseIn(
                                                index: 1,
                                                sheet: true,
                                                child: _Cover(
                                                    track: track, size: size)));
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  RiseIn(
                                      index: 2,
                                      sheet: true,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    track.title,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: T.display.copyWith(
                                                        fontSize: 26,
                                                        height: 1.15),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    track.artist,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: T.body.copyWith(
                                                        color: Pal.inkSoft),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            _LikeButton(
                                              liked:
                                                  collections.isLiked(track.id),
                                              onTap: () =>
                                                  collections.toggleLike(track),
                                            ),
                                          ],
                                        ),
                                      )),
                                  const SizedBox(height: 12),
                                  RiseIn(
                                      index: 3,
                                      sheet: true,
                                      child: _Progress(player: player)),
                                  const SizedBox(height: 10),
                                  RiseIn(
                                      index: 4,
                                      sheet: true,
                                      child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: SizedBox(
                                              width: 342,
                                              child:
                                                  _Controls(player: player)))),
                                  const SizedBox(height: 14),
                                  RiseIn(
                                      index: 5,
                                      sheet: true,
                                      child: _BottomRow(online: player.online)),
                                ],
                              ),
                            )))),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GlassIconButton(
          icon: Icons.keyboard_arrow_down_rounded,
          size: 42,
          iconSize: 24,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  track.isYouTube
                      ? 'PLAYING FROM YOUTUBE'
                      : 'PLAYING FROM LIBRARY',
                  style: T.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(
                track.album,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.caption
                    .copyWith(color: Pal.ink, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        GlassIconButton(
          icon: Icons.more_horiz_rounded,
          size: 42,
          iconSize: 20,
          onTap: () => _showTrackActions(context, track),
        ),
      ],
    );
  }

  Future<void> _showTrackActions(BuildContext context, Track track) async {
    final scope = AppScope.read(context);
    final player = scope.player;
    final collections = scope.collections;
    final liked = collections.isLiked(track.id);

    await showGlassSheet<void>(
      context,
      title: track.title,
      subtitle: '${track.artist} · ${track.album}',
      children: [
        _ActionRow(
          icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          label: liked ? 'Remove from liked' : 'Add to liked',
          onTap: () {
            Navigator.of(context).pop();
            collections.toggleLike(track);
          },
        ),
        _ActionRow(
          icon: Icons.playlist_play_rounded,
          label: 'Play next',
          onTap: () {
            Navigator.of(context).pop();
            player.playNext(track);
          },
        ),
        _ActionRow(
          icon: Icons.queue_music_rounded,
          label: 'Add to queue',
          onTap: () {
            Navigator.of(context).pop();
            player.enqueue(track);
          },
        ),
        _ActionRow(
          icon: Icons.album_rounded,
          label: track.isYouTube ? 'View queue' : 'Go to album',
          onTap: () {
            Navigator.of(context).pop();
            if (track.isYouTube) {
              Navigator.of(context).push(QueueScreen.route());
              return;
            }
            final albumTracks = scope.library.tracks
                .where((t) => t.albumKey == track.albumKey)
                .toList(growable: false);
            if (albumTracks.isEmpty) return;
            Navigator.of(context).push(
              TrackListScreen.route(
                title: track.album,
                tracks: albumTracks,
                subtitle: track.artist,
                artPath: track.artPath,
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(
      {required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: Pal.inkSoft),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: T.body
                    .copyWith(color: Pal.ink, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LikeButton extends StatelessWidget {
  const _LikeButton({required this.liked, required this.onTap});

  final bool liked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 160),
        scale: liked ? 1.0 : 0.94,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: liked ? inkA(Pal.rose, 0.16) : inkA(Colors.white, 0.07),
            border: Border.all(
              color: liked ? inkA(Pal.rose, 0.45) : inkA(Colors.white, 0.12),
            ),
          ),
          child: Icon(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 20,
            color: liked ? Pal.rose : Pal.inkSoft,
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.track, required this.size});

  final Track track;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(seconds: 1),
      switchInCurve: Pal.out,
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, item) =>
            motionFrame(item!, animation.value, rise: 0, scale: .8, blur: 14),
      ),
      child: Container(
        key: ValueKey<String>(track.id),
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(48),
          boxShadow: [
            BoxShadow(
              color: inkA(Colors.black, 0.55),
              blurRadius: 60,
              spreadRadius: -10,
              offset: const Offset(0, 26),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ArtImage(
                artPath: track.artPath,
                seed: track.id,
                cacheWidthPx: 900,
                borderRadius: BorderRadius.circular(48),
              ),
            ),
            // Glass sheen across the artwork.
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(48),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          inkA(Colors.white, 0.18),
                          inkA(Colors.white, 0.0),
                          inkA(Colors.white, 0.05),
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              left: 14,
              top: 14,
              right: 14,
              bottom: 14,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(48),
                    border: Border.all(color: inkA(Colors.white, 0.16)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtBackdrop extends StatelessWidget {
  const _ArtBackdrop({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final path = track.artPath;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Album-tinted aurora; falls back to the default field with no art.
        const AuraBackground(intensity: 1.15, vignette: false),
        if (path != null)
          Opacity(
            opacity: 0.34,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 64, sigmaY: 64),
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
                cacheWidth: 320,
                errorBuilder: (context, error, stack) =>
                    const SizedBox.shrink(),
              ),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                inkA(Pal.bg, 0.55),
                inkA(Pal.bg, 0.72),
                inkA(Pal.bg, 0.94),
              ],
            ),
          ),
        ),
        const Vignette(),
      ],
    );
  }
}

class _Progress extends StatefulWidget {
  const _Progress({required this.player});

  final PlayerService player;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  double? _scrub;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.player.position,
      builder: (context, position, _) {
        final total = widget.player.duration;
        final totalMs = total.inMilliseconds;
        final fraction = totalMs <= 0
            ? 0.0
            : (position.inMilliseconds / totalMs).clamp(0.0, 1.0).toDouble();
        final shown = _scrub == null
            ? position
            : Duration(milliseconds: (totalMs * _scrub!).round());

        return Column(
          children: [
            LiquidSlider(
              value: _scrub ?? fraction,
              white: true,
              onScrub: (value) => setState(() => _scrub = value),
              onSeek: (value) {
                setState(() => _scrub = null);
                widget.player.seekFraction(value);
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(formatDuration(shown), style: T.mono),
                  Text(formatDuration(total),
                      style: T.mono.copyWith(color: Pal.inkFaint)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.player});

  final PlayerService player;

  @override
  Widget build(BuildContext context) {
    final repeatIcon = switch (player.repeat) {
      RepeatMode.one => Icons.repeat_one_rounded,
      _ => Icons.repeat_rounded,
    };

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        GlassIconButton(
          icon: Icons.shuffle_rounded,
          size: 46,
          iconSize: 19,
          active: player.shuffle,
          activeColor: Pal.violet,
          onTap: player.toggleShuffle,
        ),
        GlassIconButton(
          icon: Icons.skip_previous_rounded,
          size: 56,
          iconSize: 26,
          onTap: player.previous,
        ),
        _PlayButton(player: player),
        GlassIconButton(
          icon: Icons.skip_next_rounded,
          size: 56,
          iconSize: 26,
          onTap: player.next,
        ),
        GlassIconButton(
          icon: repeatIcon,
          size: 46,
          iconSize: 19,
          active: player.repeat != RepeatMode.off,
          activeColor: Pal.teal,
          onTap: player.cycleRepeat,
        ),
      ],
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.player});

  final PlayerService player;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: player.toggle,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 140),
        scale: player.isPlaying ? 1.0 : 0.98,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [inkA(Colors.white, 0.34), inkA(Colors.white, 0.14)],
            ),
            border: Border.all(color: inkA(Colors.white, 0.34)),
            boxShadow: [
              BoxShadow(
                  color: inkA(Pal.teal, 0.30),
                  blurRadius: 32,
                  spreadRadius: -8),
            ],
          ),
          child: PlayGlyph(playing: player.isPlaying, size: 36),
        ),
      ),
    );
  }
}

class _BottomRow extends StatelessWidget {
  const _BottomRow({required this.online});
  final bool online;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        GlassIconButton(
          icon: Icons.lyrics_rounded,
          size: 46,
          iconSize: 20,
          onTap: () => Navigator.of(context).push(LyricsScreen.route()),
        ),
        if (online)
          GlassIconButton(
              icon: Icons.open_in_new_rounded,
              size: 46,
              iconSize: 20,
              onTap: () async {
                final scope = AppScope.read(context);
                final url = Uri.parse(scope.player.current!.uri);
                await scope.player.pause();
                if (context.mounted) {
                  await scope.accounts.open(url, website: true);
                }
              })
        else
          GlassIconButton(
            icon: Icons.tune_rounded,
            size: 46,
            iconSize: 20,
            onTap: () => Navigator.of(context).push(EqualizerScreen.route()),
          ),
        GlassIconButton(
          icon: Icons.queue_music_rounded,
          size: 46,
          iconSize: 20,
          onTap: () => Navigator.of(context).push(QueueScreen.route()),
        ),
      ],
    );
  }
}
