import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/track.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/track_tile.dart';

enum _SortBy { title, artist, album, longest }

class SongsTab extends StatefulWidget {
  const SongsTab({super.key, required this.bottomInset});

  final double bottomInset;

  @override
  State<SongsTab> createState() => _SongsTabState();
}

class _SongsTabState extends State<SongsTab> {
  final TextEditingController _search = TextEditingController();
  _SortBy _sort = _SortBy.title;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Track> _sorted(List<Track> tracks) {
    final q = _query.trim().toLowerCase();
    final list = q.isEmpty
        ? List<Track>.from(tracks)
        : tracks
            .where((t) =>
                t.title.toLowerCase().contains(q) ||
                t.artist.toLowerCase().contains(q) ||
                t.album.toLowerCase().contains(q))
            .toList();

    int byText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

    switch (_sort) {
      case _SortBy.title:
        list.sort((a, b) => byText(a.title, b.title));
      case _SortBy.artist:
        list.sort((a, b) {
          final c = byText(a.artist, b.artist);
          return c != 0 ? c : byText(a.title, b.title);
        });
      case _SortBy.album:
        list.sort((a, b) {
          final c = byText(a.album, b.album);
          return c != 0 ? c : byText(a.title, b.title);
        });
      case _SortBy.longest:
        list.sort((a, b) => b.durationMs.compareTo(a.durationMs));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;
    final player = AppScope.of(context).player;

    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final list = _sorted(library.tracks);

        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: ScreenHeader(
                title: 'Songs',
                subtitle: '${trackCount(library.tracks.length)} on this device',
                trailing: GlassIconButton(
                  icon: Icons.refresh_rounded,
                  size: 42,
                  onTap: library.loading ? null : library.refresh,
                ),
              ),
            ),
            SearchField(
              controller: _search,
              onChanged: (value) => setState(() => _query = value),
            ),
            _SortBar(
              selected: _sort,
              onSelect: (value) => setState(() => _sort = value),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: player,
                builder: (context, _) {
                  if (library.loading && library.tracks.isEmpty) {
                    return const LoadingTracks();
                  }
                  if (list.isEmpty) {
                    return GlassMessage(
                      icon: library.tracks.isEmpty
                          ? Icons.music_off_rounded
                          : Icons.search_off_rounded,
                      title: library.tracks.isEmpty ? 'No music found' : 'Nothing matches',
                      message: library.tracks.isEmpty
                          ? (library.error ??
                              'Sync or copy audio files onto this device, then pull to reload.')
                          : 'No track contains "$_query".',
                      actions: [
                        GlassButton(
                          label: library.tracks.isEmpty ? 'Rescan library' : 'Clear search',
                          icon: library.tracks.isEmpty
                              ? Icons.refresh_rounded
                              : Icons.close_rounded,
                          onTap: library.tracks.isEmpty
                              ? () {
                                  library.refresh();
                                }
                              : () {
                                  _search.clear();
                                  setState(() => _query = '');
                                },
                        ),
                      ],
                    );
                  }

                  return ListView.builder(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, widget.bottomInset),
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final track = list[index];
                      final isCurrent = player.current?.id == track.id;
                      return TrackTile(
                        track: track,
                        isCurrent: isCurrent,
                        isPlaying: isCurrent && player.isPlaying,
                        onTap: () => player.playTracks(list, startIndex: index),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SortBar extends StatelessWidget {
  const _SortBar({required this.selected, required this.onSelect});

  final _SortBy selected;
  final ValueChanged<_SortBy> onSelect;

  static const Map<_SortBy, String> _labels = <_SortBy, String>{
    _SortBy.title: 'Title',
    _SortBy.artist: 'Artist',
    _SortBy.album: 'Album',
    _SortBy.longest: 'Longest',
  };

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: _labels.entries
            .map((entry) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GlassChip(
                    label: entry.value,
                    active: entry.key == selected,
                    icon: entry.key == selected ? Icons.check_rounded : null,
                    onTap: () => onSelect(entry.key),
                  ),
                ))
            .toList(),
      ),
    );
  }
}
