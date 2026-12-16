import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/track.dart';
import '../services/palette_service.dart';
import '../services/player_service.dart';
import '../theme/glass_tuning.dart';
import 'liquid_background.dart';

/// The app backdrop. Uses the default aurora colours, or the dominant colours
/// of the current album cover when "Album colour background" is on.
class AuraBackground extends StatefulWidget {
  const AuraBackground(
      {super.key, this.intensity = 1.0, this.vignette = false});

  final double intensity;
  final bool vignette;

  @override
  State<AuraBackground> createState() => _AuraBackgroundState();
}

class _AuraBackgroundState extends State<AuraBackground> {
  PlayerService? _player;
  String? _albumKey;
  List<Color>? _accents;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.read(context);
    if (_player != scope.player) {
      _player?.removeListener(_onPlayerChanged);
      _player = scope.player;
      _player!.addListener(_onPlayerChanged);
    }
    _resolve();
  }

  @override
  void dispose() {
    _player?.removeListener(_onPlayerChanged);
    super.dispose();
  }

  void _onPlayerChanged() {
    if (!mounted) return;
    if (_resolve()) setState(() {});
  }

  /// Returns true when the visible palette may have changed.
  bool _resolve() {
    final scope = AppScope.read(context);
    final Track? track = scope.player.current;
    final key = track?.albumKey;
    if (key == _albumKey) return false;

    _albumKey = key;
    if (track == null) {
      _accents = null;
      return true;
    }

    final cached = scope.palette.cachedFor(track);
    _accents = cached;
    if (cached == null) {
      scope.palette.forTrack(track).then((colors) {
        if (!mounted || _albumKey != track.albumKey) return;
        setState(() => _accents = colors);
      });
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[scope.settings, scope.player]),
      builder: (context, _) {
        final accents = scope.settings.albumColorBackground
            ? (_accents ?? PaletteService.fallback)
            : PaletteService.fallback;
        final moving = scope.settings.movingBackground &&
            !MediaQuery.disableAnimationsOf(context);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColorFiltered(
              colorFilter: ColorFilter.matrix(
                saturationMatrix(scope.settings.glassTuning.saturation / 1.9),
              ),
              child: LiquidBackground(
                accents: accents,
                intensity: widget.intensity,
                beat: scope.player.isPlaying && scope.settings.beatPulse,
                motion: moving ? scope.motion : null,
                moving: moving,
              ),
            ),
            if (widget.vignette) const Vignette(),
          ],
        );
      },
    );
  }
}
