import '../widgets/transitions.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/music_library.dart';
import '../theme/palette.dart';
import '../widgets/aura_background.dart';
import '../widgets/common.dart';
import '../widgets/glass_nav_bar.dart';
import '../widgets/mini_player.dart';
import 'home_tab.dart';
import 'library_screen.dart';
import 'youtube_tab.dart';

/// Root screen: moving background, three tabs (Home / YouTube / Library), the
/// mini player and the floating tab bar. The tab change animates with the
/// reference transition: fade + rise + un-blur.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  bool _compact = false;

  /// Space reserved at the bottom of every list for the floating chrome.
  static const double chromeHeight = 190;

  Widget _tabFor(int index) {
    switch (index) {
      case 0:
        return HomeTab(bottomInset: chromeHeight);
      case 1:
        return YouTubeTab(bottomInset: chromeHeight);
      default:
        return LibraryScreen(bottomInset: chromeHeight);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;

    return Scaffold(
      backgroundColor: Pal.bg,
      body: ListenableBuilder(
        listenable: library,
        builder: (context, _) {
          final ready = library.checked;

          return Stack(
            children: [
              const Positioned.fill(child: AuraBackground()),
              if (!library.checked)
                const _Boot()
              else if (!library.hasPermission && _tab == 0)
                SafeArea(
                    child: Padding(
                        padding: const EdgeInsets.only(bottom: 92),
                        child: _PermissionScreen(library: library)))
              else
                Positioned.fill(
                  child: NotificationListener<ScrollUpdateNotification>(
                    onNotification: (event) {
                      if (event.depth == 0 &&
                          event.metrics.axis == Axis.vertical) {
                        final compact = event.metrics.pixels > 30;
                        if (_compact != compact) {
                          setState(() => _compact = compact);
                        }
                      }
                      return false;
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 800),
                      transitionBuilder: (child, animation) => AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (_, page) {
                          final opening =
                              animation.status != AnimationStatus.reverse;
                          final elapsed =
                              opening ? animation.value : 1 - animation.value;
                          final shift = Pal.out.transform(elapsed);
                          final fade = const Interval(0, .75, curve: Pal.out)
                              .transform(elapsed);
                          return IgnorePointer(
                            ignoring: !opening,
                            child: motionFrame(
                                page!, opening ? shift : 1 - shift,
                                opacity: opening ? fade : 1 - fade,
                                rise: 18,
                                scale: .97,
                                blur: 10),
                          );
                        },
                      ),
                      child: KeyedSubtree(
                        key: ValueKey<int>(_tab),
                        child: _tabFor(_tab),
                      ),
                    ),
                  ),
                ),
              if (ready)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const MiniPlayer(),
                        const SizedBox(height: 12),
                        AnimatedPadding(
                          duration: const Duration(milliseconds: 700),
                          curve: Pal.out,
                          padding: EdgeInsets.symmetric(
                              horizontal: _compact
                                  ? (MediaQuery.sizeOf(context).width * .15)
                                      .clamp(0, 58)
                                  : 0),
                          child: GlassNavBar(
                            compact: _compact,
                            index: _tab,
                            onSelect: (i) {
                              FocusScope.of(context).unfocus();
                              setState(() {
                                _tab = i;
                                _compact = false;
                              });
                            },
                          ),
                        ),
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
          'You can still use YouTube without granting access.',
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
