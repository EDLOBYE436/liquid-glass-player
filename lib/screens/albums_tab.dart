import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme/palette.dart';
import '../util/format.dart';
import '../widgets/art_image.dart';
import '../widgets/common.dart';
import 'track_list_screen.dart';

class AlbumsTab extends StatelessWidget {
  const AlbumsTab({
    super.key,
    required this.bottomInset,
    this.embedded = false,
  });

  final double bottomInset;

  /// When true the outer page supplies the header and this widget only renders
  /// the grid. Used by the Library's "Albums" row.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;

    return ListenableBuilder(
      listenable: library,
      builder: (context, _) {
        final albums = library.albums;

        return Column(
          children: [
            if (!embedded)
              SafeArea(
                bottom: false,
                child: ScreenHeader(
                  title: 'Albums',
                  subtitle:
                      '${albumCount(albums.length)} · ${trackCount(library.tracks.length)}',
                ),
              ),
            Expanded(
              child: albums.isEmpty
                  ? GlassMessage(
                      icon: Icons.grid_view_rounded,
                      title: 'No albums yet',
                      message: library.loading
                          ? 'Scanning this device for audio…'
                          : 'Album art appears here once audio is found on the device.',
                    )
                  : GridView.builder(
                      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 18,
                        crossAxisSpacing: 18,
                        childAspectRatio: 0.76,
                      ),
                      itemCount: albums.length,
                      itemBuilder: (context, index) {
                        final album = albums[index];
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(context).push(
                            TrackListScreen.route(
                              title: album.name,
                              subtitle: album.artist,
                              tracks: album.tracks,
                              artPath: album.artPath,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: ArtImage(
                                        artPath: album.artPath,
                                        seed: album.name,
                                        cacheWidthPx: 480,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                    Positioned.fill(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: inkA(Colors.white, 0.12),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 9),
                              Text(
                                album.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.title.copyWith(fontSize: 14.5),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${album.artist} · ${album.trackCount}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.caption,
                              ),
                            ],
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
