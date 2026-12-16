import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/settings_service.dart';
import '../theme/palette.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';
import 'connect_youtube_screen.dart';
import 'equalizer_screen.dart';
import 'youtube_tab.dart';
import '../services/accounts_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static Route<void> route() => glassRoute<void>((_) => const SettingsScreen());

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final settings = scope.settings;
    final accounts = scope.accounts;
    final effects = scope.effects;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[settings, accounts, effects]),
      builder: (context, _) {
        return GlassPage(
          title: 'Settings',
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 0, 0, 40),
            children: [
              const SectionLabel('Lyrics',
                  padding: EdgeInsets.fromLTRB(6, 4, 6, 8)),
              SettingsGroup(
                children: [
                  SettingRow(
                    title: 'Auto-fetch synced lyrics',
                    subtitle: 'Look for timed lyrics when a track loads',
                    trailing: GlassSwitch(
                      value: settings.autoLyrics,
                      onChanged: (value) => settings.autoLyrics = value,
                    ),
                  ),
                  SettingRow(
                    title: 'Source',
                    value: settings.lyricsSource.label,
                    chevron: true,
                    onTap: () => _pickLyricsSource(context, settings),
                  ),
                  SettingRow(
                    title: 'Show translation',
                    subtitle: 'Second line of bilingual lyrics',
                    trailing: GlassSwitch(
                      value: settings.showTranslation,
                      onChanged: (value) => settings.showTranslation = value,
                    ),
                  ),
                ],
              ),
              const SectionLabel('Playback'),
              SettingsGroup(
                children: [
                  _SliderRow(
                    title: 'Crossfade',
                    valueLabel: settings.crossfade.inSeconds == 0
                        ? 'Off'
                        : '${settings.crossfade.inSeconds} s',
                    value: settings.crossfade.inSeconds.toDouble(),
                    min: 0,
                    max: 12,
                    onChanged: (value) => settings.crossfade =
                        Duration(milliseconds: (value * 1000).round()),
                  ),
                  SettingRow(
                    title: 'Normalize volume',
                    subtitle:
                        'Not in this build — needs a loudness analysis pass',
                    enabled: false,
                    trailing:
                        GlassSwitch(value: settings.normalize, onChanged: null),
                  ),
                  SettingRow(
                    title: 'Equalizer',
                    value: effects.available ? effects.preset : 'Unavailable',
                    chevron: true,
                    onTap: () =>
                        Navigator.of(context).push(EqualizerScreen.route()),
                  ),
                ],
              ),
              const SectionLabel('YouTube'),
              SettingsGroup(
                children: [
                  SettingRow(
                    title: 'Search YouTube',
                    icon: Icons.search_rounded,
                    chevron: true,
                    onTap: () => Navigator.of(context)
                        .push(ConnectYouTubeScreen.route()),
                  ),
                  SettingRow(
                    title: 'Your YouTube account',
                    subtitle: 'Sign in or switch accounts in YouTube.',
                    icon: Icons.account_circle_outlined,
                    onTap: () => launchYouTube(context, YouTubeLinks.library),
                  ),
                  if (accounts.recentSearches.isNotEmpty)
                    SettingRow(
                      title: 'Clear recent searches',
                      icon: Icons.history_rounded,
                      onTap: accounts.clearSearches,
                    ),
                ],
              ),
              const SectionLabel('Appearance'),
              SettingsGroup(
                children: [
                  SettingRow(
                    title: 'Beat pulse',
                    subtitle: 'Background colour breathes with playback',
                    trailing: GlassSwitch(
                      value: settings.beatPulse,
                      onChanged: (value) => settings.beatPulse = value,
                    ),
                  ),
                  SettingRow(
                    title: 'Album colour background',
                    subtitle: 'Tint the aurora with the current cover art',
                    trailing: GlassSwitch(
                      value: settings.albumColorBackground,
                      onChanged: (value) =>
                          settings.albumColorBackground = value,
                    ),
                  ),
                  SettingRow(
                    title: 'Liquid glass tuner',
                    subtitle:
                        'Refraction, frost, saturation, tint and light angle live in the Library tab',
                    value: 'Library',
                    chevron: true,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SectionLabel('About'),
              SettingsGroup(
                children: [
                  const SettingRow(title: 'Liquid Glass', value: '1.1.0'),
                  SettingRow(
                    title: 'Open source licenses',
                    chevron: true,
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Liquid Glass',
                      applicationVersion: '1.1.0',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'Settings live for the current session — the app deliberately ships without '
                  'storage plugins.',
                  style: T.caption.copyWith(height: 1.45),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickLyricsSource(
      BuildContext context, SettingsService settings) async {
    final picked = await showGlassSheet<LyricsSource>(
      context,
      title: 'Lyrics source',
      subtitle:
          'LRCLIB is queried over the network; sidecar files stay on the device.',
      children: LyricsSource.values
          .map(
            (source) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(source),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        source.label,
                        style: T.body.copyWith(
                          color: source == settings.lyricsSource
                              ? Pal.teal
                              : Pal.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (source == settings.lyricsSource)
                      const Icon(Icons.check_rounded,
                          size: 18, color: Pal.teal),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    );
    if (picked == null || !context.mounted) return;
    settings.lyricsSource = picked;
    AppScope.read(context).lyrics.clearCache();
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.title,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String title;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final span = max - min;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: T.body
                      .copyWith(color: Pal.ink, fontWeight: FontWeight.w500),
                ),
              ),
              Text(valueLabel, style: T.caption.copyWith(color: Pal.inkSoft)),
            ],
          ),
          const SizedBox(height: 4),
          LiquidSlider(
            value: span == 0
                ? 0
                : ((value - min) / span).clamp(0.0, 1.0).toDouble(),
            onScrub: (fraction) => onChanged(min + span * fraction),
            onSeek: (fraction) => onChanged(min + span * fraction),
          ),
        ],
      ),
    );
  }
}
