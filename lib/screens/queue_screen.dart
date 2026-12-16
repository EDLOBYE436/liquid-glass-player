import 'package:flutter/material.dart' hide RepeatMode;

import '../app_scope.dart';
import '../models/track.dart';
import '../services/player_service.dart';
import '../theme/palette.dart';
import '../widgets/art_image.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/transitions.dart';
import '../widgets/track_tile.dart';

/// Full-height queue manager. Rows can be dragged; the playing track keeps
/// playing while the order changes under it.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  static Route<void> route() => playerSheet(const QueueScreen(), compact: true);

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final player = scope.player;

    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        void select(int index) {
          if (player.queue[index].isYouTube && player.playerOpen) {
            Navigator.of(context).pop();
          }
          player.jumpTo(index);
        }

        final queue = player.queue;
        final current = player.current;
        final upNext =
            current == null ? queue : queue.skip(player.index + 1).toList();
        final played =
            current == null ? <Track>[] : queue.take(player.index).toList();
        final startIndex = current == null ? 0 : player.index + 1;

        return GlassPage(
          title: 'Queue',
          trailing: GlassIconButton(
            icon: Icons.more_horiz_rounded,
            size: 40,
            iconSize: 20,
            onTap: () => _showActions(context, player),
          ),
          bottomBar: queue.isEmpty ? null : _QueueControls(player: player),
          child: queue.isEmpty
              ? Center(
                  child: Text(
                    'The queue is empty.',
                    style: T.body.copyWith(color: Pal.inkSoft),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 20),
                  buildDefaultDragHandles: false,
                  itemCount: upNext.length,
                  onReorderItem: (oldIndex, newIndex) => player.reorder(
                      startIndex + oldIndex, startIndex + newIndex),
                  header: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (current != null) ...[
                        const SectionLabel('Now playing',
                            padding: EdgeInsets.fromLTRB(6, 6, 6, 8)),
                        _NowPlayingRow(track: current, player: player),
                      ],
                      if (played.isNotEmpty) ...[
                        const SectionLabel('Played'),
                        for (final track in played.take(4))
                          _PlayedRow(
                            track: track,
                            onTap: () => select(queue.indexOf(track)),
                          ),
                      ],
                      SectionLabel(
                        upNext.isEmpty ? 'Nothing up next' : 'Up next',
                        trailing: upNext.isEmpty
                            ? null
                            : Text('${upNext.length}', style: T.mono),
                      ),
                    ],
                  ),
                  itemBuilder: (context, index) {
                    final track = upNext[index];
                    return Padding(
                      key: ValueKey<int>(player.queueKeys[startIndex + index]),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ReorderableDelayedDragStartListener(
                        index: index,
                        child: _QueueRow(
                          track: track,
                          onTap: () => select(startIndex + index),
                          onMore: () => _showRowActions(
                              context, player, startIndex + index, track),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }

  Future<void> _showActions(BuildContext context, PlayerService player) {
    return showGlassSheet<void>(
      context,
      title: 'Queue',
      subtitle: '${player.queue.length} tracks',
      children: [
        _ActionRow(
          icon: Icons.shuffle_rounded,
          label: player.shuffle ? 'Turn shuffle off' : 'Shuffle the queue',
          onTap: () {
            Navigator.of(context).pop();
            player.toggleShuffle();
          },
        ),
        _ActionRow(
          icon: Icons.delete_outline_rounded,
          label: 'Clear queue',
          danger: true,
          onTap: () {
            Navigator.of(context).pop();
            player.clearQueue();
          },
        ),
      ],
    );
  }

  Future<void> _showRowActions(
    BuildContext context,
    PlayerService player,
    int index,
    Track track,
  ) {
    return showGlassSheet<void>(
      context,
      title: track.title,
      subtitle: track.artist,
      children: [
        _ActionRow(
          icon: Icons.vertical_align_top_rounded,
          label: 'Play this next',
          onTap: () {
            Navigator.of(context).pop();
            player.reorder(index, player.index + 1);
          },
        ),
        _ActionRow(
          icon: Icons.remove_circle_outline_rounded,
          label: 'Remove from queue',
          danger: true,
          onTap: () {
            Navigator.of(context).pop();
            player.removeAt(index);
          },
        ),
      ],
    );
  }
}

class _NowPlayingRow extends StatelessWidget {
  const _NowPlayingRow({required this.track, required this.player});

  final Track track;
  final PlayerService player;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
      decoration: BoxDecoration(
        color: inkA(Pal.teal, 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: inkA(Pal.teal, 0.28)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ArtImage(
                    artPath: track.artPath,
                    seed: track.id,
                    cacheWidthPx: 160,
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: inkA(Colors.black, 0.35),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: PlayingBars(
                          active: player.isPlaying,
                          color: Colors.white,
                          size: 18),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.title.copyWith(fontSize: 15.5, color: Pal.teal),
                ),
                const SizedBox(height: 3),
                Text(
                  track.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.caption,
                ),
              ],
            ),
          ),
          Text(track.durationLabel, style: T.mono),
        ],
      ),
    );
  }
}

class _PlayedRow extends StatelessWidget {
  const _PlayedRow({required this.track, required this.onTap});

  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            SizedBox(
              width: 34,
              height: 34,
              child: ArtImage(
                artPath: track.artPath,
                seed: track.id,
                cacheWidthPx: 100,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.body.copyWith(color: Pal.inkFaint),
              ),
            ),
            const Icon(Icons.check_rounded, size: 16, color: Pal.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow(
      {required this.track, required this.onTap, required this.onMore});

  final Track track;
  final VoidCallback onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onMore,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        decoration: BoxDecoration(
          color: inkA(Colors.white, 0.045),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: inkA(Colors.white, 0.07)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: ArtImage(
                artPath: track.artPath,
                seed: track.id,
                cacheWidthPx: 140,
                borderRadius: BorderRadius.circular(13),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.title.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.caption,
                  ),
                ],
              ),
            ),
            Text(track.durationLabel, style: T.mono),
            const SizedBox(width: 6),
            const Icon(Icons.drag_handle_rounded,
                size: 20, color: Pal.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _QueueControls extends StatelessWidget {
  const _QueueControls({required this.player});

  final PlayerService player;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: GlassPanel(
        blur: 30,
        tint: 0.12,
        edgeOpacity: 0.28,
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            GlassIconButton(
              icon: Icons.shuffle_rounded,
              size: 42,
              iconSize: 18,
              active: player.shuffle,
              activeColor: Pal.violet,
              onTap: player.toggleShuffle,
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: player.toggle,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                        color: inkA(Colors.white, 0.22),
                        blurRadius: 26,
                        spreadRadius: -4),
                  ],
                ),
                child: Icon(
                  player.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 26,
                  color: Pal.bg,
                ),
              ),
            ),
            GlassIconButton(
              icon: player.repeat == RepeatMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              size: 42,
              iconSize: 18,
              active: player.repeat != RepeatMode.off,
              activeColor: Pal.teal,
              onTap: player.cycleRepeat,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Pal.danger : Pal.ink;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style:
                    T.body.copyWith(color: color, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
