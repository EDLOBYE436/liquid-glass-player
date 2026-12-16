import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../models/track.dart';
import '../screens/albums_tab.dart';
import 'connect_youtube_screen.dart';
import 'youtube_library_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/track_list_screen.dart';
import '../services/settings_service.dart';
import '../theme/glass_tuning.dart';
import '../theme/palette.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/track_tile.dart';

/// Library: the liquid-glass tuner and the session settings, followed by the
/// compact collection shortcuts. The tuner writes straight into
/// [SettingsService.glassTuning], so every panel in the app changes while the
/// sliders move.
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
    final settings = scope.settings;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        library,
        accounts,
        accounts.library,
        collections,
        player,
        settings
      ]),
      builder: (context, _) {
        final playable = [
          ...library.tracks,
          ...accounts.library.homeTracks,
          ...scope.player.queue.where((t) => t.isYouTube)
        ];
        final recents = collections.recents(playable);
        final liked = collections.liked(playable);
        final query = _query.trim().toLowerCase();
        final matches = query.isEmpty
            ? const <Track>[]
            : playable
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
                    const Expanded(child: Text('Library', style: T.display)),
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
                  ? _SearchResults(
                      query: _query,
                      results: matches,
                      bottomInset: widget.bottomInset,
                    )
                  : ListView(
                      padding:
                          EdgeInsets.fromLTRB(20, 4, 20, widget.bottomInset),
                      children: [
                        SettingsGroup(children: [
                          SettingRow(
                            title: 'YouTube playlists',
                            icon: Icons.queue_music_rounded,
                            subtitle: accounts.library.count == 0
                                ? 'Add a playlist or video link'
                                : 'Open saved playlists or add a link',
                            value: accounts.library.count == 0
                                ? null
                                : accounts.library.count.toString(),
                            chevron: true,
                            onTap: () => Navigator.of(context)
                                .push(YouTubeLibraryScreen.route()),
                          ),
                        ]),
                        if (accounts.recentSearches.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          const SectionLabel(
                            'Recent searches',
                            padding: EdgeInsets.fromLTRB(2, 0, 2, 10),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final search in accounts.recentSearches)
                                GlassChip(
                                  label: search,
                                  onTap: () => Navigator.of(context).push(
                                      ConnectYouTubeScreen.route(
                                          query: search)),
                                ),
                            ],
                          ),
                        ],
                        const SectionLabel(
                          'Liquid glass',
                          padding: EdgeInsets.fromLTRB(2, 22, 2, 10),
                        ),
                        _TunerPanel(settings: settings),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _TunerAction(
                              label: 'Reset',
                              icon: Icons.restart_alt_rounded,
                              onTap: settings.resetGlassTuning,
                            ),
                            const SizedBox(width: 8),
                            _TunerAction(
                              label: 'Copy CSS',
                              icon: Icons.copy_rounded,
                              onTap: () => _copyCss(context, settings),
                            ),
                          ],
                        ),
                        const SectionLabel('Settings'),
                        SettingsGroup(
                          children: [
                            SettingRow(
                              title: 'Auto lyrics',
                              trailing: GlassSwitch(
                                value: settings.autoLyrics,
                                onChanged: (value) =>
                                    settings.autoLyrics = value,
                              ),
                            ),
                            SettingRow(
                              title: 'Moving background',
                              trailing: GlassSwitch(
                                value: settings.movingBackground,
                                onChanged: (value) =>
                                    settings.movingBackground = value,
                              ),
                            ),
                            SettingRow(
                              title: 'Glass refraction',
                              trailing: GlassSwitch(
                                value: settings.glassTuning.refractionEnabled,
                                onChanged: (value) => settings.glassTuning =
                                    settings.glassTuning
                                        .copyWith(refractionEnabled: value),
                              ),
                            ),
                            SettingRow(
                              title: 'All settings',
                              subtitle: 'Playback, lyrics, equalizer, YouTube',
                              chevron: true,
                              trailing: const Icon(
                                Icons.settings_rounded,
                                size: 18,
                                color: Pal.inkFaint,
                              ),
                              onTap: () => Navigator.of(context)
                                  .push(SettingsScreen.route()),
                            ),
                          ],
                        ),
                        const SectionLabel('Your library'),
                        SettingsGroup(
                          children: [
                            SettingRow(
                              title: 'Recently played',
                              value: trackCount(recents.length),
                              chevron: true,
                              onTap: recents.isEmpty
                                  ? null
                                  : () => Navigator.of(context).push(
                                        TrackListScreen.route(
                                          title: 'Recently played',
                                          tracks: recents,
                                          subtitle: trackCount(recents.length),
                                        ),
                                      ),
                            ),
                            SettingRow(
                              title: 'Liked songs',
                              value: trackCount(liked.length),
                              chevron: true,
                              trailing: const Icon(
                                Icons.favorite_rounded,
                                size: 17,
                                color: Pal.rose,
                              ),
                              onTap: liked.isEmpty
                                  ? null
                                  : () => Navigator.of(context).push(
                                        TrackListScreen.route(
                                          title: 'Liked songs',
                                          tracks: liked,
                                          subtitle: trackCount(liked.length),
                                        ),
                                      ),
                            ),
                            SettingRow(
                              title: 'Albums',
                              value: albumCount(library.albums.length),
                              chevron: true,
                              onTap: library.albums.isEmpty
                                  ? null
                                  : () => Navigator.of(context).push(
                                        glassRoute<void>(
                                          (_) => GlassPage(
                                            title: 'Albums',
                                            padding: const EdgeInsets.fromLTRB(
                                                20, 4, 20, 0),
                                            child: AlbumsTab(
                                              bottomInset: 24,
                                              embedded: true,
                                            ),
                                          ),
                                        ),
                                      ),
                            ),
                          ],
                        ),
                        if (library.error != null) ...[
                          const SizedBox(height: 14),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              library.error!,
                              style: T.caption.copyWith(height: 1.45),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            library.checked && library.hasPermission
                                ? 'The tuner applies to every glass surface in the app.'
                                : 'Reading this device…',
                            style: T.caption
                                .copyWith(height: 1.4, color: Pal.inkFaint),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _copyCss(BuildContext context, SettingsService settings) async {
    await Clipboard.setData(ClipboardData(text: settings.glassTuning.toCss()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF241A3C),
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 120),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          content: Text(
            'Glass CSS copied',
            style: T.body.copyWith(color: Pal.ink),
          ),
        ),
      );
  }
}

class _TunerPanel extends StatelessWidget {
  const _TunerPanel({required this.settings});

  final SettingsService settings;

  @override
  Widget build(BuildContext context) {
    final t = settings.glassTuning;
    void update(GlassTuning next) => settings.glassTuning = next;

    return GlassPanel(
      blur: 8,
      tint: 0.16,
      edgeOpacity: 0.6,
      borderRadius: BorderRadius.circular(26),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Column(
        children: [
          _TunerRow(
            label: 'Refraction',
            value: '${t.refraction.round()}',
            fraction: t.refraction / 40,
            onChanged: (value) => update(t.copyWith(refraction: value * 40)),
          ),
          _TunerRow(
            label: 'Frost',
            value: '${t.frost.round()}px',
            fraction: t.frost / 24,
            onChanged: (value) => update(t.copyWith(frost: value * 24)),
          ),
          _TunerRow(
            label: 'Saturation',
            value: '${(t.saturation * 100).round()}%',
            fraction: (t.saturation - 1) / 1.5,
            onChanged: (value) =>
                update(t.copyWith(saturation: 1 + value * 1.5)),
          ),
          _TunerRow(
            label: 'Tint',
            value: '${(t.tint * 100).round()}%',
            fraction: t.tint / 0.4,
            onChanged: (value) => update(t.copyWith(tint: value * 0.4)),
          ),
          _TunerRow(
            label: 'Specular',
            value: '${(t.specular * 100).round()}%',
            fraction: t.specular,
            onChanged: (value) =>
                update(t.copyWith(specular: value.clamp(0.0, 1.0))),
          ),
          _TunerRow(
            label: 'Light angle',
            value: '${t.lightAngle.round()}°',
            fraction: t.lightAngle / 360,
            onChanged: (value) => update(t.copyWith(lightAngle: value * 360)),
          ),
        ],
      ),
    );
  }
}

class _TunerRow extends StatelessWidget {
  const _TunerRow({
    required this.label,
    required this.value,
    required this.fraction,
    required this.onChanged,
  });

  final String label;
  final String value;
  final double fraction;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 1),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: T.body.copyWith(
                    color: Pal.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                value,
                style: T.caption.copyWith(
                  color: Pal.inkSoft,
                  fontSize: 14,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          LiquidSlider(
            value: fraction.clamp(0.0, 1.0),
            white: true,
            onScrub: onChanged,
            onSeek: onChanged,
          ),
        ],
      ),
    );
  }
}

class _TunerAction extends StatelessWidget {
  const _TunerAction({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: GlassPanel(
        blur: 10,
        tint: 0.10,
        edgeOpacity: 0.34,
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        pressable: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Pal.inkSoft),
            const SizedBox(width: 6),
            Text(label,
                style: T.caption.copyWith(
                    color: Pal.ink, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({
    required this.query,
    required this.results,
    required this.bottomInset,
  });

  final String query;
  final List<Track> results;
  final double bottomInset;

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
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset),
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
