import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/music_library.dart';
import '../theme/palette.dart';
import '../widgets/aura_background.dart';
import '../widgets/glass_nav_bar.dart';
import '../widgets/mini_player.dart';
import '../widgets/common.dart';
import 'albums_tab.dart';
import 'artists_tab.dart';
import 'library_screen.dart';
import 'songs_tab.dart';

/// Root screen: moving background, the four library tabs, the mini player and
/// the floating tab bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  /// Space reserved at the bottom of every list for the floating chrome.
  static const double chromeHeight = 158;

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;

    return Scaffold(
      backgroundColor: Pal.bg,
      body: ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          final ready = library.checked && library.hasPermission;

          return Stack(
            children: [
              const Positioned.fill(child: AuraBackground()),
              if (!library.checked)
                const _Boot()
              else if (!library.hasPermission)
                SafeArea(child: _PermissionScreen(library: library))
              else
                Positioned.fill(
                  child: IndexedStack(
                    index: _tab,
                    children: const <Widget>[
                      LibraryScreen(bottomInset: chromeHeight),
                      SongsTab(bottomInset: chromeHeight),
                      AlbumsTab(bottomInset: chromeHeight),
                      ArtistsTab(bottomInset: chromeHeight),
                    ],
                  ),
                ),
              if (ready)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const MiniPlayer(),
                        const SizedBox(height: 10),
                        GlassNavBar(
                          index: _tab,
                          onSelect: (i) => setState(() => _tab = i),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Boot extends StatelessWidget {
  const _Boot();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 26,
        height: 26,
        child: CircularProgressIndicator(strokeWidth: 2, color: Pal.teal),
      ),
    );
  }
}

class _PermissionScreen extends StatelessWidget {
  const _PermissionScreen({required this.library});

  final MusicLibrary library;

  @override
  Widget build(BuildContext context) {
    return GlassMessage(
      icon: Icons.library_music_rounded,
      title: 'Music access needed',
      message: 'Liquid Glass reads the audio already on this device. '
          'Without media access it has nothing to play.',
      actions: [
        GlassButton(
          label: 'Allow access',
          icon: Icons.lock_open_rounded,
          primary: true,
          onTap: library.requestPermission,
        ),
        GlassButton(
          label: 'Open settings',
          icon: Icons.settings_rounded,
          onTap: library.openSettings,
        ),
      ],
    );
  }
}
