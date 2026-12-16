import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'screens/home_shell.dart';
import 'screens/now_playing_screen.dart';
import 'services/accounts_service.dart';
import 'services/audio_effects.dart';
import 'services/collections_service.dart';
import 'services/lyrics_service.dart';
import 'services/music_library.dart';
import 'services/motion_service.dart';
import 'services/palette_service.dart';
import 'services/player_service.dart';
import 'services/settings_service.dart';
import 'theme/palette.dart';
import 'widgets/glass.dart';

class LiquidPlayerApp extends StatefulWidget {
  const LiquidPlayerApp({super.key});

  @override
  State<LiquidPlayerApp> createState() => _LiquidPlayerAppState();
}

class _LiquidPlayerAppState extends State<LiquidPlayerApp> {
  late final MusicLibrary _library;
  late final PlayerService _player;
  late final SettingsService _settings;
  late final AccountsService _accounts;
  late final CollectionsService _collections;
  late final LyricsService _lyrics;
  late final PaletteService _palette;
  late final AudioEffectsService _effects;
  late final MotionService _motion;

  String? _lastRemembered;
  String? _shownError;
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _library = MusicLibrary();
    _player = PlayerService();
    _player.reportSkip = (message) {
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    };
    _player.requestPlayer = () {
      if (!_player.playerOpen &&
          mounted &&
          !const {
            AppLifecycleState.paused,
            AppLifecycleState.hidden,
            AppLifecycleState.detached
          }.contains(WidgetsBinding.instance.lifecycleState)) {
        _navigator.currentState?.push(NowPlayingScreen.route());
      }
    };
    _settings = SettingsService();
    _accounts = AccountsService();
    _collections = CollectionsService();
    _lyrics = LyricsService();
    _palette = PaletteService();
    _effects = AudioEffectsService();
    _motion = MotionService();

    _player.crossfade = _settings.crossfade;
    _settings.addListener(_onSettingsChanged);
    _player.addListener(_onPlayerChanged);

    // Permission gate first, then the scan. Both are async and notify the UI.
    _library.bootstrap();
    _accounts.library.load();
    _effects.load();
  }

  void _onSettingsChanged() {
    _player.crossfade = _settings.crossfade;
    final track = _player.current;
    if (track != null &&
        _settings.autoLyrics &&
        _settings.lyricsSource != LyricsSource.off) {
      _lyrics.lyricsFor(track, source: _settings.lyricsSource);
    }
  }

  void _onPlayerChanged() {
    final error = _player.error;
    if (error != null && _shownError != error) {
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(error),
          action: SnackBarAction(label: 'Retry', onPressed: _player.toggle),
        ));
    }
    _shownError = error;
    if (!_player.isPlaying) return;
    final track = _player.current;
    if (track == null || track.id == _lastRemembered) return;
    _lastRemembered = track.id;
    _collections.remember(track);
    // Warm the palette a beat before the background asks for it.
    _palette.forTrack(track);
    // Same for lyrics: with auto-fetch on, the words are usually ready by the
    // time the user opens the screen.
    if (_settings.autoLyrics && _settings.lyricsSource != LyricsSource.off) {
      _lyrics.lyricsFor(track, source: _settings.lyricsSource);
    }
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettingsChanged);
    _player.removeListener(_onPlayerChanged);
    _lyrics.dispose();
    _player.dispose();
    _library.dispose();
    _settings.dispose();
    _accounts.dispose();
    _collections.dispose();
    _effects.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      library: _library,
      player: _player,
      settings: _settings,
      accounts: _accounts,
      collections: _collections,
      lyrics: _lyrics,
      palette: _palette,
      effects: _effects,
      motion: _motion,
      child: MaterialApp(
        navigatorKey: _navigator,
        scaffoldMessengerKey: _messenger,
        title: 'Liquid Glass',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const HomeShell(),
        builder: (context, child) {
          return MediaQuery.withClampedTextScaling(
            minScaleFactor: 0.9,
            maxScaleFactor: 1.2,
            child: ListenableBuilder(
              listenable: _settings,
              builder: (context, _) => GlassScope(
                tuning: _settings.glassTuning,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
        },
      ),
    );
  }
}
