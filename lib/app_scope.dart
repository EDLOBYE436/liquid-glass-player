import 'package:flutter/widgets.dart';

import 'services/accounts_service.dart';
import 'services/audio_effects.dart';
import 'services/collections_service.dart';
import 'services/lyrics_service.dart';
import 'services/music_library.dart';
import 'services/motion_service.dart';
import 'services/palette_service.dart';
import 'services/player_service.dart';
import 'services/settings_service.dart';

/// Dependency root. Every service lives for the whole app session, so any
/// route can reach them without a state-management package.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.library,
    required this.player,
    required this.settings,
    required this.accounts,
    required this.collections,
    required this.lyrics,
    required this.palette,
    required this.effects,
    required this.motion,
    required super.child,
  });

  final MusicLibrary library;
  final PlayerService player;
  final SettingsService settings;
  final AccountsService accounts;
  final CollectionsService collections;
  final LyricsService lyrics;
  final PaletteService palette;
  final AudioEffectsService effects;
  final MotionService motion;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget.');
    return scope!;
  }

  /// Non-reactive lookup for callbacks, where depending on an inherited widget
  /// is not allowed.
  static AppScope read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      oldWidget.library != library ||
      oldWidget.player != player ||
      oldWidget.settings != settings ||
      oldWidget.accounts != accounts ||
      oldWidget.collections != collections ||
      oldWidget.lyrics != lyrics ||
      oldWidget.palette != palette ||
      oldWidget.effects != effects ||
      oldWidget.motion != motion;
}
