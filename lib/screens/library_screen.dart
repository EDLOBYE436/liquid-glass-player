import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/album.dart';
import '../models/track.dart';
import '../screens/connect_youtube_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/track_list_screen.dart';
import '../screens/youtube_connected_screen.dart';
import '../services/accounts_service.dart';
import '../theme/palette.dart';
import '../util/format.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/track_tile.dart';

/// Home tab: the collections view. Everything the player knows about is
/// reachable from here — recents, liked songs, imported playlists and albums.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.bottomInset});

  final double bottomInset;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _search.clear();
    setState(() {
      _query = '';
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final library = scope.library;
    final player = scope.player;
    final accounts = scope.accounts;
    final collections = scope.collections;

    return ListenableBuilder(
      listenable: Listenable.merge(
          <Listenable>[library, accounts, collections, player]),
      builder: (context, _) {
        final recents = collections.recents(library.tracks);
        final liked = collections.liked(library.tracks);
        final query = _query.trim().toLowerCase();
        final matches = query.isEmpty
            ? const <Track>[]
            : library.tracks
                .where((t) =>
                    t.title.toLowerCase().contains(query) ||
                    t.artist.toLowerCase().contains(query) ||
                    t.album.toLowerCase().contains(query))
                .toList();

        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Library', style: T.display),
                          const SizedBox(height: 4),
                          Text(
                            library.checked && library.hasPermission
                                ? '${trackCount(library.tracks.length)} · ${albumCount(library.albums.length)}'
                                : 'Reading this device',
                            style: T.caption,
                          ),
                        ],
                      ),
                    ),
                    GlassIconButton(
                      icon: _searching
                          ? Icons.close_rounded
                          : Icons.search_rounded,
                      size: 42,
                      iconSize: 19,
                      onTap: () {
                        if (_searching) {
                          _closeSearch();
                        } else {
                          setState(() => _searching = true);
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: Icons.file_upload_rounded,
                      size: 42,
                      iconSize: 19,
                      onTap: () => library.importFromFiles(),
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: Icons.settings_rounded,
                      size: 42,
                      iconSize: 19,
                      onTap: () =>
                          Navigator.of(context).push(SettingsScreen.route()),
                    ),
                  ],
                ),
              ),
            ),
            if (_searching)
              SearchField(
                controller: _search,
                hint: 'Songs, artists, albums',
                onChanged: (value) => setState(() => _query = value),
              ),
            Expanded(
              child: _searching
                  ? _SearchResults(query: _query, results: matches)
                  : ListView(
                      padding:
                          EdgeInsets.fromLTRB(20, 4, 20, widget.bottomInset),
                      children: [
                        _YouTubeBanner(accounts: accounts),
                        if (recents.isNotEmpty) ...[
                          const SectionLabel('Recently played'),
                          _RecentRow(tracks: recents.take(10).toList()),
                        ],
                        if (liked.isNotEmpty) ...[
                          const SectionLabel('Liked'),
                          _LikedCard(tracks: liked),
                        ],
                        if (accounts.connected) ...[
                          const SectionLabel('From YouTube'),
                          _PlaylistGrid(playlists: accounts.playlists),
                        ],
                        if (library.albums.isNotEmpty) ...[
                          const SectionLabel('Albums'),
                          _AlbumRow(albums: library.albums.take(12).toList()),
                        ],
                        if (library.tracks.isEmpty && !library.loading) ...[
                          const SizedBox(height: 20),
                          GlassPanel(
                            blur: 18,
                            tint: 0.06,
                            borderRadius: BorderRadius.circular(24),
                            padding: const EdgeInsets.all(18),
                            child: Text(
                              library.error ??
                                  'No audio on this device yet. Copy music onto the phone, then pull to refresh.',
                              style: T.caption.copyWith(height: 1.4),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.query, required this.results});

  final String query;
  final List<Track> results;

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    if (query.trim().isEmpty) {
      return Center(
        child: Text('Type to search your library',
            style: T.body.copyWith(color: Pal.inkFaint)),
      );
    }
    if (results.isEmpty) {
      return Center(
        child: Text('Nothing matches "$query"',
            style: T.body.copyWith(color: Pal.inkSoft)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 160),
      itemCount: results.length,
      itemBuilder: (context, index) {
        final track = results[index];
        final isCurrent = player.current?.id == track.id;
        return TrackTile(
          track: track,
          isCurrent: isCurrent,
          isPlaying: isCurrent && player.isPlaying,
          onTap: () => player.playTracks(results, startIndex: index),
        );
      },
    );
  }
}

class _YouTubeBanner extends StatelessWidget {
  const _YouTubeBanner({required this.accounts});

  final AccountsService accounts;

  @override
  Widget build(BuildContext context) {
    final connected = accounts.connected;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).push(
        connected
            ? YouTubeConnectedScreen.route()
            : ConnectYouTubeScreen.route(),
      ),
      child: GlassPanel(
        blur: 24,
        tint: 0.11,
        edgeOpacity: 0.24,
        borderRadius: BorderRadius.circular(26),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [inkA(Pal.danger, 0.9), inkA(Pal.rose, 0.65)],
                ),
                boxShadow: [
                  BoxShadow(
                      color: inkA(Pal.danger, 0.35),
                      blurRadius: 18,
                      spreadRadius: -4),
                ],
              ),
              child: const Icon(Icons.play_arrow_rounded,
                  size: 26, color: Colors.white),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        connected ? 'YouTube Music' : 'Connect YouTube',
                        style: T.title.copyWith(fontSize: 15.5),
                      ),
                      if (connected) ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                              color: Pal.green, shape: BoxShape.circle),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    connected
                        ? '${accounts.channel ?? 'Your channel'} · ${accounts.selectedCount} playlists'
                        : 'Import playlists, liked videos and your library',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.caption,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: Pal.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    return SizedBox(
      height: 196,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: tracks.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final track = tracks[index];
          final isCurrent = player.current?.id == track.id;
          return SizedBox(
            width: 128,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => player.playTracks(tracks, startIndex: index),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 128,
                    height: 128,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ArtImage(
                            artPath: track.artPath,
                            seed: track.album,
                            cacheWidthPx: 300,
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        if (isCurrent)
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: inkA(Colors.black, 0.35),
                                borderRadius: BorderRadius.circular(20),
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
                  const SizedBox(height: 7),
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.title.copyWith(fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.caption.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LikedCard extends StatelessWidget {
  const _LikedCard({required this.tracks});

  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _open(context),
      child: GlassPanel(
        blur: 20,
        tint: 0.09,
        edgeOpacity: 0.22,
        borderRadius: BorderRadius.circular(24),
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(17),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [inkA(Pal.violet, 0.85), inkA(Pal.rose, 0.7)],
                ),
              ),
              child: const Icon(Icons.favorite_rounded,
                  size: 24, color: Colors.white),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Liked songs', style: T.title.copyWith(fontSize: 15.5)),
                  const SizedBox(height: 3),
                  Text(trackCount(tracks.length), style: T.caption),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => player.playTracks(tracks),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: inkA(Colors.white, 0.14),
                  border: Border.all(color: inkA(Colors.white, 0.22)),
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    size: 22, color: Pal.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    Navigator.of(context).push(
      TrackListScreen.route(
          title: 'Liked songs',
          tracks: tracks,
          subtitle: trackCount(tracks.length)),
    );
  }
}

class _PlaylistGrid extends StatelessWidget {
  const _PlaylistGrid({required this.playlists});

  final List<YouTubePlaylist> playlists;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.55,
      ),
      itemCount: playlists.length,
      itemBuilder: (context, index) =>
          _PlaylistCard(playlist: playlists[index]),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({required this.playlist});

  final YouTubePlaylist playlist;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showPlaylistSourceSheet(context, playlist),
      child: GlassPanel(
        blur: 14,
        tint: 0.07,
        edgeOpacity: 0.16,
        borderRadius: BorderRadius.circular(20),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    color: inkA(Pal.danger, 0.8),
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      size: 16, color: Colors.white),
                ),
                const Spacer(),
                Text('${playlist.videoCount}',
                    style: T.mono.copyWith(fontSize: 11)),
              ],
            ),
            const Spacer(),
            Text(
              playlist.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: T.title.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 3),
            Text('YouTube playlist', style: T.caption.copyWith(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

/// Albums strip. Albums are derived from the scanned library.
class _AlbumRow extends StatelessWidget {
  const _AlbumRow({required this.albums});

  final List<Album> albums;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 196,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: albums.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final album = albums[index];
          return SizedBox(
            width: 136,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).push(
                TrackListScreen.route(
                  title: album.name,
                  tracks: album.tracks,
                  subtitle: album.artist,
                  artPath: album.artPath,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 136,
                    height: 136,
                    child: ArtImage(
                      artPath: album.artPath,
                      seed: album.name,
                      cacheWidthPx: 320,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    album.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.title.copyWith(fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    album.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.caption.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Explains where a YouTube playlist's audio would come from.
Future<void> showPlaylistSourceSheet(
    BuildContext context, YouTubePlaylist playlist) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: inkA(Colors.black, 0.55),
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: GlassPanel(
        blur: 34,
        tint: 0.14,
        edgeOpacity: 0.3,
        borderRadius: BorderRadius.circular(28),
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(playlist.title, style: T.display.copyWith(fontSize: 22)),
              const SizedBox(height: 8),
              Text(
                '${playlist.videoCount} videos on YouTube. This build lists YouTube playlists as '
                'references only: their audio is DRM-protected and cannot be played by a local '
                'file player. Local files keep playing as usual.',
                style: T.body.copyWith(color: Pal.inkSoft, height: 1.5),
              ),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: GlassButton(
                  label: 'Got it',
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
