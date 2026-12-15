import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/audio_effects.dart';
import '../theme/palette.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';

class EqualizerScreen extends StatelessWidget {
  const EqualizerScreen({super.key});

  static Route<void> route() =>
      glassRoute<void>((_) => const EqualizerScreen());

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final effects = scope.effects;
    final player = scope.player;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[effects, player]),
      builder: (context, _) {
        return GlassPage(
          title: 'Equalizer',
          trailing: GlassSwitch(
            value: effects.enabled,
            onChanged: effects.available ? effects.setEnabled : null,
          ),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 36),
            children: [
              GlassPanel(
                blur: 22,
                tint: 0.09,
                edgeOpacity: 0.22,
                borderRadius: BorderRadius.circular(26),
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Opacity(
                      opacity: effects.enabled ? 1 : 0.35,
                      child: SpectrumBars(active: player.isPlaying, height: 76),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('PRESET', style: T.label),
                              const SizedBox(height: 5),
                              Text(
                                effects.available
                                    ? effects.preset
                                    : 'Not available',
                                style: T.title.copyWith(fontSize: 18),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('BANDS', style: T.label),
                            const SizedBox(height: 5),
                            Text(
                              effects.available
                                  ? '${effects.bands.length}'
                                  : '—',
                              style: T.title.copyWith(fontSize: 18),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SectionLabel('Presets'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AudioEffectsService.presets.keys
                    .map(
                      (name) => GlassChip(
                        label: name,
                        active: effects.preset == name && effects.available,
                        onTap: effects.available
                            ? () => effects.applyPreset(name)
                            : null,
                      ),
                    )
                    .toList(),
              ),
              const SectionLabel('Bands'),
              if (!effects.available)
                GlassPanel(
                  blur: 16,
                  tint: 0.06,
                  edgeOpacity: 0.16,
                  borderRadius: BorderRadius.circular(24),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.info_outline_rounded,
                              size: 18, color: Pal.amber),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('No system equalizer here',
                                style: T.title.copyWith(fontSize: 15)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        effects.loaded
                            ? 'This platform does not expose an equalizer the native player can '
                                'attach to. On Android the system Equalizer effect is used; AVPlayer '
                                'on iOS has no equivalent hook in this build. Volume below still works.'
                            : 'Checking the audio effect chain…',
                        style: T.caption.copyWith(height: 1.5),
                      ),
                    ],
                  ),
                )
              else
                GlassPanel(
                  blur: 18,
                  tint: 0.06,
                  edgeOpacity: 0.18,
                  borderRadius: BorderRadius.circular(26),
                  padding: const EdgeInsets.fromLTRB(10, 18, 10, 14),
                  child: Opacity(
                    opacity: effects.enabled ? 1 : 0.4,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < effects.bands.length; i++)
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _signed(effects.gains[i]),
                                  style: T.mono.copyWith(fontSize: 11),
                                ),
                                const SizedBox(height: 6),
                                EqBandSlider(
                                  value: effects.gains[i],
                                  min: effects.bands[i].minDb,
                                  max: effects.bands[i].maxDb,
                                  onChanged: (value) =>
                                      effects.setGain(i, value),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  effects.bands[i].frequencyLabel,
                                  style: T.caption.copyWith(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SectionLabel('Volume'),
              GlassPanel(
                blur: 18,
                tint: 0.07,
                edgeOpacity: 0.18,
                borderRadius: BorderRadius.circular(24),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.volume_down_rounded,
                            size: 20, color: Pal.inkSoft),
                        Expanded(
                          child: LiquidSlider(
                            value: player.volume,
                            onScrub: (value) => player.volume = value,
                            onSeek: (value) => player.volume = value,
                          ),
                        ),
                        const Icon(Icons.volume_up_rounded,
                            size: 20, color: Pal.inkSoft),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Output level', style: T.caption),
                          Text('${(player.volume * 100).round()}%',
                              style: T.mono),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'Presets are curves over the standard five bands, resampled onto whatever the '
                  'device reports. “Custom” appears as soon as a band is moved by hand.',
                  style: T.caption.copyWith(height: 1.45, color: Pal.inkFaint),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _signed(double value) {
    final rounded = (value * 10).round() / 10;
    if (rounded.abs() < 0.05) return '0.0';
    return '${rounded > 0 ? '+' : ''}${rounded.toStringAsFixed(1)}';
  }
}
