import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Live parameters of the glass material.
///
/// The values mirror the tuner in the reference design. Every [GlassPanel]
/// reads this object through `GlassScope`, so moving a slider changes all
/// chrome on screen at once. `frost` is expressed in blur pixels, `saturation`
/// as a multiplier (1.9 = 190%), `tint` and `specular` as 0..1 fractions and
/// `lightAngle` in degrees.
@immutable
class GlassTuning {
  const GlassTuning({
    this.refraction = 10,
    this.frost = 8,
    this.saturation = 1.9,
    this.tint = 0.16,
    this.specular = 0.45,
    this.lightAngle = 135,
    this.refractionEnabled = true,
  });

  final double refraction;
  final double frost;
  final double saturation;
  final double tint;
  final double specular;
  final double lightAngle;
  final bool refractionEnabled;

  /// Normalised 0..2 intensity used by the panel's rim highlights.
  double get refract =>
      refractionEnabled ? (refraction / 10).clamp(0.0, 2.0).toDouble() : 0.0;

  /// Direction the light comes from. 135° is the reference top-left key light.
  Alignment get lightAlignment {
    final radians = lightAngle * math.pi / 180;
    return Alignment(math.cos(radians), -math.sin(radians));
  }

  /// Opposite side of the glass, used as the end point of the tint gradient.
  Alignment get shadeAlignment =>
      Alignment(-lightAlignment.x, -lightAlignment.y);

  GlassTuning copyWith({
    double? refraction,
    double? frost,
    double? saturation,
    double? tint,
    double? specular,
    double? lightAngle,
    bool? refractionEnabled,
  }) {
    return GlassTuning(
      refraction: (refraction ?? this.refraction).clamp(0.0, 40.0).toDouble(),
      frost: (frost ?? this.frost).clamp(0.0, 24.0).toDouble(),
      saturation: (saturation ?? this.saturation).clamp(1.0, 2.5).toDouble(),
      tint: (tint ?? this.tint).clamp(0.0, 0.40).toDouble(),
      specular: (specular ?? this.specular).clamp(0.0, 1.0).toDouble(),
      lightAngle: (lightAngle ?? this.lightAngle).clamp(0, 360).toDouble(),
      refractionEnabled: refractionEnabled ?? this.refractionEnabled,
    );
  }

  /// CSS export for the current tuning, used by "Copy CSS".
  String toCss() {
    final tint = this.tint;
    final top = (tint + 0.04).clamp(0.0, 1.0).toStringAsFixed(3);
    final middle = (tint * 0.2).toStringAsFixed(3);
    final bottom = (tint * 0.65).toStringAsFixed(3);
    final edge = (0.30 + 0.20 * refract).clamp(0.0, 0.9).toStringAsFixed(2);
    final glow = (0.55 * specular + 0.10).clamp(0.0, 1.0).toStringAsFixed(2);
    final angle = lightAngle.round();
    return '''
/* Liquid Glass · tuned in the app */
.lg-glass {
  backdrop-filter: blur(${frost.round()}px) saturate(${(saturation * 100).round()}%);
  -webkit-backdrop-filter: blur(${frost.round()}px) saturate(${(saturation * 100).round()}%);
  background: linear-gradient(${angle}deg,
    rgba(255, 255, 255, $top) 0%,
    rgba(255, 255, 255, $middle) 50%,
    rgba(255, 255, 255, $bottom) 100%);
  border: 1px solid rgba(255, 255, 255, $edge);
  box-shadow:
    inset 0 1px 0 rgba(255, 255, 255, $glow),
    0 18px 36px rgba(7, 3, 15, 0.5);
  --lg-refraction: ${refraction.round()};
  --lg-specular: ${(specular * 100).round()}%;
  --lg-light-angle: ${angle}deg;
}''';
  }

  @override
  bool operator ==(Object other) =>
      other is GlassTuning &&
      other.refraction == refraction &&
      other.frost == frost &&
      other.saturation == saturation &&
      other.tint == tint &&
      other.specular == specular &&
      other.lightAngle == lightAngle &&
      other.refractionEnabled == refractionEnabled;

  @override
  int get hashCode => Object.hash(
        refraction,
        frost,
        saturation,
        tint,
        specular,
        lightAngle,
        refractionEnabled,
      );
}

/// Colour matrix that multiplies saturation without touching alpha.
List<double> saturationMatrix(double saturation) {
  final s = saturation.clamp(0.0, 3.0).toDouble();
  final inv = 1 - s;
  const lr = 0.2126;
  const lg = 0.7152;
  const lb = 0.0722;
  return <double>[
    inv * lr + s, inv * lg, inv * lb, 0, 0, //
    inv * lr, inv * lg + s, inv * lb, 0, 0, //
    inv * lr, inv * lg, inv * lb + s, 0, 0, //
    0, 0, 0, 1, 0,
  ];
}
