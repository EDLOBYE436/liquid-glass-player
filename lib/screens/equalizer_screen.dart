import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/audio_effects.dart';
import '../theme/palette.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/transitions.dart';

class EqualizerScreen extends StatelessWidget {
  const EqualizerScreen({super.key});

  static Route<void> route() =>
      playerSheet(const EqualizerScreen(), compact: true);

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
                tint: 0.10,
                edgeOpacity: 0.4,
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
                  tint: 0.08,
                  edgeOpacity: 0.3,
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
                            child: Text('No equalizer on this device',
                                style: T.title.copyWith(fontSize: 15)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        effects.loaded
                            ? 'This device did not expose an equalizer to the app, so the bands '
                                'are disabled. Playback itself is unaffected.'
                            : 'Checking the audio effect chain…',
                        style: T.caption.copyWith(height: 1.5),
                      ),
                    ],
                  ),
                )
              else
                GlassPanel(
                  blur: 18,
                  tint: 0.08,
                  edgeOpacity: 0.34,
                  borderRadius: BorderRadius.circular(26),
                  padding: const EdgeInsets.fromLTRB(10, 18, 10, 14),
                  child: Opacity(
                    opacity: effects.enabled ? 1 : 0.4,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = effects.bands.length > 6;
                        final row = Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < effects.bands.length; i++)
                              compact
                                  ? SizedBox(
                                      width: 40,
                                      child: _BandColumn(
                                          effects: effects, index: i),
                                    )
                                  : Expanded(
                                      child: _BandColumn(
                                          effects: effects, index: i),
                                    ),
                          ],
                        );
                        if (!compact) return row;
                        return SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: row,
                        );
                      },
                    ),
                  ),
                ),
              const SectionLabel('Volume'),
              GlassPanel(
                blur: 18,
                tint: 0.08,
                edgeOpacity: 0.3,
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
                  'Equalizer works on music files from your device. YouTube plays in its own '
                  'player. Presets are curves resampled onto the bands this device reports; '
                  '“Custom” appears as soon as a band is moved by hand.',
                  style: T.caption.copyWith(height: 1.5, color: Pal.inkFaint),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BandColumn extends StatelessWidget {
  const _BandColumn({required this.effects, required this.index});

  final AudioEffectsService effects;
  final int index;

  @override
  Widget build(BuildContext context) {
    final band = effects.bands[index];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _signed(effects.gains[index]),
          style: T.mono.copyWith(fontSize: 11),
        ),
        const SizedBox(height: 6),
        EqBandSlider(
          value: effects.gains[index],
          min: band.minDb,
          max: band.maxDb,
          onChanged: (value) => effects.setGain(index, value),
        ),
        const SizedBox(height: 6),
        Text(
          band.frequencyLabel,
          style: T.caption.copyWith(fontSize: 11),
        ),
      ],
    );
  }

  static String _signed(double value) {
    final rounded = (value * 10).round() / 10;
    if (rounded.abs() < 0.05) return '0.0';
    return '${rounded > 0 ? '+' : ''}${rounded.toStringAsFixed(1)}';
  }
}
