import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/track.dart';
import 'youtube_library_screen.dart';
import '../theme/palette.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/transitions.dart';
import 'dart:io' show Platform;

/// Home: the device library as a clean song list, with the "add music" pill and
/// a local search. Matches the reference layout: header, glass add button,
/// rounded rows with 48 px covers.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key, required this.bottomInset});

  final double bottomInset;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _addMusic() async {
    final scope = AppScope.read(context);
    final imported = await scope.library.importFromFiles();
    if (!mounted || imported.isEmpty) return;
    if (_searching) _toggleSearch();
    if (!scope.player.isPlaying) {
      await scope.player.playTracks(imported);
      return;
    }
    final label = imported.length == 1
        ? imported.first.title
        : '${imported.length} songs';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content:
            Text('Added $label', maxLines: 2, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(
          label: 'Play now',
          onPressed: () {
            if (mounted) scope.player.playTracks(imported);
          },
        ),
      ));
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _search.clear();
        _query = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.library;
    final player = scope.player;

    return ListenableBuilder(
      listenable: Listenable.merge(
          <Listenable>[library, player, scope.accounts.library]),
      builder: (context, _) {
        final q = _query.trim().toLowerCase();
        final saved = scope.accounts.library;
        final home = [...library.tracks, ...saved.homeTracks];
        final tracks = q.isEmpty
            ? home
            : home
                .where((t) =>
                    t.title.toLowerCase().contains(q) ||
                    t.artist.toLowerCase().contains(q) ||
                    t.album.toLowerCase().contains(q))
                .toList();

        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(
                  children: [
                    const Expanded(child: Text('Home', style: T.display)),
                    GlassIconButton(
                      icon: _searching
                          ? Icons.close_rounded
                          : Icons.search_rounded,
                      size: 44,
                      iconSize: 19,
                      onTap: _toggleSearch,
                    ),
                  ],
                ),
              ),
            ),
            if (_searching)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
                child: SearchField(
                  controller: _search,
                  hint: 'Songs, artists, albums',
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                color: Pal.ink,
                backgroundColor: Pal.bgDeep,
                onRefresh: library.refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(20, 6, 20, widget.bottomInset),
                  children: [
                    Row(children: [
                      Expanded(child: _AddMusicPill(onTap: _addMusic)),
                      IconButton(
                          tooltip: 'Add YouTube playlist',
                          onPressed: () => Navigator.of(context)
                              .push(YouTubeLibraryScreen.route()),
                          icon: const Icon(Icons.playlist_add_rounded,
                              color: Pal.ink))
                    ]),
                    const SizedBox(height: 14),
                    if (library.error != null)
                      Text(library.error!,
                          textAlign: TextAlign.center, style: T.body),
                    if (library.loading && home.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 60),
                        child: Center(child: LoadingTracks()),
                      )
                    else if (tracks.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 44),
                        child: Column(
                          children: [
                            Icon(
                              q.isEmpty
                                  ? Icons.music_note_rounded
                                  : Icons.search_off_rounded,
                              size: 34,
                              color: Pal.inkFaint,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              q.isEmpty ? 'No music yet' : 'Nothing matches',
                              style: T.title,
                            ),
                            const SizedBox(height: 6),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 26),
                              child: Text(
                                q.isEmpty
                                    ? Platform.isAndroid
                                        ? 'Choose an audio file above or pull down to scan your music.'
                                        : 'Add files with the button above, or drop them into '
                                            'Files → On My iPhone → Liquid Glass. The whole folder '
                                            'is scanned automatically.'
                                    : 'No track contains "$_query".',
                                textAlign: TextAlign.center,
                                style: T.caption.copyWith(height: 1.5),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (var i = 0; i < tracks.length; i++)
                        _SongRow(
                          key: ValueKey(tracks[i].id),
                          index: i,
                          track: tracks[i],
                          active: player.current?.id == tracks[i].id ||
                              player.current?.albumId == tracks[i].id,
                          onTap: () {
                            final track = tracks[i];
                            if (saved.screenOff &&
                                track.id.startsWith('yt-list:')) {
                              final local = saved.linked(
                                  Uri.parse(track.uri).queryParameters['list'],
                                  library.tracks);
                              if (local.isNotEmpty) {
                                player.playTracks(local);
                                return;
                              }
                            }
                            player.playTracks(tracks, startIndex: i);
                          },
                        ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AddMusicPill extends StatelessWidget {
  const _AddMusicPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: GlassPanel(
          blur: 8,
          tint: 0.16,
          edgeOpacity: 0.5,
          borderRadius: BorderRadius.circular(24),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          pressable: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add_rounded, size: 19, color: Pal.ink),
              const SizedBox(width: 8),
              Flexible(
                child: Text('Add music from device',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.body.copyWith(
                        color: Pal.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.track,
    required this.active,
    super.key,
    required this.index,
    required this.onTap,
  });

  final Track track;
  final bool active;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return RiseIn(
        index: index,
        child: PressScale(
            down: .96,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                curve: Pal.out,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: active ? inkA(Colors.white, 0.14) : Colors.transparent,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: ArtImage(
                        artPath: track.artPath,
                        seed: track.id,
                        cacheWidthPx: 140,
                        borderRadius: BorderRadius.circular(16),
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
                            style: T.title.copyWith(fontSize: 16),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            track.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.caption.copyWith(
                              fontSize: 13,
                              color: Pal.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )));
  }
}
