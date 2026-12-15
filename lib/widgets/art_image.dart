import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/palette.dart';

/// Album artwork with a deterministic gradient fallback.
///
/// [cacheWidthPx] caps decoded pixels: a 300-item grid of full-size covers is
/// the fastest way to blow up memory on a mid-range phone.
class ArtImage extends StatelessWidget {
  const ArtImage({
    super.key,
    required this.artPath,
    this.seed = '',
    this.fit = BoxFit.cover,
    this.cacheWidthPx = 320,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  final String? artPath;
  final String seed;
  final BoxFit fit;
  final int cacheWidthPx;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final path = artPath;
    return ClipRRect(
      borderRadius: borderRadius,
      child: path == null
          ? _Fallback(seed: seed)
          : Image.file(
              File(path),
              fit: fit,
              cacheWidth: cacheWidthPx,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (context, error, stack) => _Fallback(seed: seed),
            ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.seed});

  final String seed;

  @override
  Widget build(BuildContext context) {
    final hash = seed.isEmpty ? 7 : seed.codeUnits.fold<int>(7, (acc, c) => (acc * 31 + c) & 0x7fffffff);
    final hue = hash % 360;
    final base = HSVColor.fromAHSV(1, hue.toDouble(), 0.42, 0.34).toColor();
    final deep = HSVColor.fromAHSV(1, (hue + 40) % 360, 0.5, 0.16).toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, deep],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          size: 30,
          color: inkA(Colors.white, 0.35),
        ),
      ),
    );
  }
}
