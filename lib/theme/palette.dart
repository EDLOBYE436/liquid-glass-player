import 'package:flutter/material.dart';

/// Colour system for the liquid-glass surface.
///
/// The canvas is a deep violet-black so amber, violet and rose blobs can drift
/// behind the frosted panels. Accents stay soft: white is the primary control
/// colour, the three hues only tint the background and the active states.
class Pal {
  const Pal._();

  static const Color bg = Color(0xFF140C2A);
  static const Color bgDeep = Color(0xFF0A051E);
  static const Color ink = Color(0xFFFFFFFF);
  static const Color inkSoft = Color(0xD1FFFFFF);
  static const Color inkFaint = Color(0x9EFFFFFF);

  /// Artifact palette: amber, violet, rose.
  static const Color amber = Color(0xFFFFB347);
  static const Color violet = Color(0xFF7B5CFF);
  static const Color rose = Color(0xFFFF4F8B);

  /// Primary active colour. Kept named for the many call sites that predate
  /// the glass theme; it is now the warm amber of the background field.
  static const Color teal = Color(0xFFFFC978);

  static const Color danger = Color(0xFFFF5A6E);
  static const Color green = Color(0xFF34C759);

  static const LinearGradient accent = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [amber, rose],
  );

  static const LinearGradient artPlaceholder = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2B2350), Color(0xFF15102A)],
  );

  /// Spring curve used by the reference design for presses, the nav indicator
  /// and expanding controls.
  static const Cubic spring = Cubic(0.34, 1.56, 0.64, 1.0);
  static const Cubic out = Cubic(0.2, 0.9, 0.2, 1.0);
}

/// Applies [opacity] (0..1) to [color] without the deprecated `withOpacity`.
Color inkA(Color color, double opacity) {
  final v = (opacity * 255).round();
  return color.withAlpha(v < 0 ? 0 : (v > 255 ? 255 : v));
}

ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: Pal.teal,
    secondary: Pal.violet,
    surface: Pal.bg,
    onSurface: Pal.ink,
    error: Pal.danger,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
  );

  return base.copyWith(
    scaffoldBackgroundColor: Pal.bg,
    canvasColor: Pal.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textTheme: base.textTheme.apply(bodyColor: Pal.ink, displayColor: Pal.ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

/// Text styles used across the app. Kept in one place so the typographic
/// rhythm of the glass panels stays consistent.
class T {
  const T._();

  static const TextStyle display = TextStyle(
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.0,
    height: 1.12,
    color: Pal.ink,
  );

  static const TextStyle title = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: Pal.ink,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: Pal.inkSoft,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.1,
    color: Pal.inkFaint,
  );

  static const TextStyle label = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
    color: Pal.inkSoft,
  );

  static const TextStyle mono = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.3,
    fontFeatures: [FontFeature.tabularFigures()],
    color: Pal.inkSoft,
  );
}
