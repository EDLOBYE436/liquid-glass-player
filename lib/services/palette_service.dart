import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../models/track.dart';

/// Pulls the dominant hue out of an album cover so the moving background can
/// take on the colour of what is playing.
///
/// Covers are decoded at 24 px, so this costs a few hundred microseconds and
/// a handful of kilobytes per album; results are cached by album key.
class PaletteService {
  final Map<String, List<Color>> _cache = <String, List<Color>>{};
  final Map<String, Future<List<Color>>> _pending =
      <String, Future<List<Color>>>{};

  static const List<Color> fallback = <Color>[
    Color(0xff34943d),
    Color(0xff238ea0),
    Color(0xff9128af)
  ];

  List<Color>? cachedFor(Track track) => _cache[track.albumKey];

  Future<List<Color>> forTrack(Track track) {
    final cached = _cache[track.albumKey];
    if (cached != null) return Future<List<Color>>.value(cached);
    return _pending.putIfAbsent(track.albumKey, () async {
      final colors = await _extract(track.artPath);
      _cache[track.albumKey] = colors;
      _pending.remove(track.albumKey);
      return colors;
    });
  }

  Future<List<Color>> _extract(String? artPath) async {
    if (artPath == null) return fallback;
    ui.Image? image;
    ui.Codec? codec;
    try {
      final bytes = await File(artPath).readAsBytes();
      codec = await ui.instantiateImageCodec(bytes, targetWidth: 24);
      final frame = await codec.getNextFrame();
      image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return fallback;

      final bytes32 = data.buffer.asUint8List();
      var x = 0.0;
      var y = 0.0;
      var totalWeight = 0.0;

      for (var i = 0; i + 3 < bytes32.length; i += 4) {
        final alpha = bytes32[i + 3];
        if (alpha < 200) continue;
        final color =
            Color.fromARGB(255, bytes32[i], bytes32[i + 1], bytes32[i + 2]);
        final hsv = HSVColor.fromColor(color);
        // Near-black and blown-out pixels say nothing about the palette.
        if (hsv.value < 0.10 || hsv.value > 0.96) continue;
        final weight = 0.15 + hsv.saturation;
        final angle = hsv.hue * math.pi / 180;
        x += math.cos(angle) * weight;
        y += math.sin(angle) * weight;
        totalWeight += weight;
      }

      if (totalWeight < 0.001) return fallback;
      final hue = (math.atan2(y, x) * 180 / math.pi + 360) % 360;

      List<Color> paletteFor(double shift, double saturation, double value) {
        final h = (hue + shift) % 360;
        return <Color>[
          HSVColor.fromAHSV(1, h, saturation, value).toColor(),
          HSVColor.fromAHSV(1, (h + 28) % 360, saturation * 0.85, value * 0.72)
              .toColor(),
        ];
      }

      final first = paletteFor(0, 0.68, 0.60);
      final second = paletteFor(48, 0.62, 0.48);
      final third = paletteFor(-52, 0.58, 0.42);
      return <Color>[first.first, second.first, third.first];
    } catch (_) {
      // Any decode failure (corrupt file, unsupported format) falls back.
      return fallback;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }
}
