import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme/palette.dart';
import '../util/format.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import 'track_list_screen.dart';

class ArtistsTab extends StatelessWidget {
  const ArtistsTab({super.key, required this.bottomInset});

  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;

    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final artists = library.artists;

        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: ScreenHeader(
                title: 'Artists',
                subtitle: '${artists.length} artists',
              ),
            ),
            Expanded(
              child: artists.isEmpty
                  ? const GlassMessage(
                      icon: Icons.people_alt_rounded,
                      title: 'No artists yet',
                      message: 'Artist names are grouped from the tags on this device.',
                    )
                  : ListView.builder(
                      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset),
                      itemCount: artists.length,
                      itemBuilder: (context, index) {
                        final artist = artists[index];
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(context).push(
                            TrackListScreen.route(
                              title: artist.name,
                              subtitle:
                                  '${trackCount(artist.trackCount)} · ${albumCount(artist.albumCount)}',
                              tracks: artist.tracks,
                              artPath: artist.artPath,
                            ),
                          ),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: inkA(Colors.white, 0.045),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: inkA(Colors.white, 0.065)),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 46,
                                  height: 46,
                                  child: ArtImage(
                                    artPath: artist.artPath,
                                    seed: artist.name,
                                    cacheWidthPx: 140,
                                    borderRadius: BorderRadius.circular(23),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        artist.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: T.title.copyWith(fontSize: 15.5),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${trackCount(artist.trackCount)} · ${albumCount(artist.albumCount)}',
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
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
