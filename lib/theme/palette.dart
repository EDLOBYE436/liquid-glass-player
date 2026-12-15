
import 'package:flutter/material.dart';

/// Colour system for the liquid-glass surface.
///
/// Everything sits on a near-black canvas so that a frosted panel has real
/// luminance behind it. Accents are used sparingly: only the playing track,
/// the progress bar and active controls carry colour.
class Pal {
  const Pal._();

  static const Color bg = Color(0xFF05060A);
  static const Color bgDeep = Color(0xFF020307);
  static const Color ink = Color(0xFFF4F6FB);
  static const Color inkSoft = Color(0xB8F4F6FB);
  static const Color inkFaint = Color(0x6EF4F6FB);

  static const Color teal = Color(0xFF57E6C4);
  static const Color violet = Color(0xFF9184FF);
  static const Color amber = Color(0xFFFFC978);
  static const Color rose = Color(0xFFFF82B0);
  static const Color danger = Color(0xFFFF7A7A);

  /// Switch green, the one warm-cool accent that is not used for playback.
  static const Color green = Color(0xFF3DDC84);

  static const LinearGradient accent = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [teal, violet],
  );

  static const LinearGradient artPlaceholder = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2A2F52), Color(0xFF151726)],
  );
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
    fontSize: 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.9,
    height: 1.1,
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
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.4,
    color: Pal.inkFaint,
  );

  static const TextStyle mono = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.3,
    fontFeatures: [FontFeature.tabularFigures()],
    color: Pal.inkSoft,
  );
}
