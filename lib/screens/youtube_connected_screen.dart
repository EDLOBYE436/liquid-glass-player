import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/accounts_service.dart';
import '../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';

class YouTubeConnectedScreen extends StatelessWidget {
  const YouTubeConnectedScreen({super.key});

  static Route<void> route() =>
      glassRoute<void>((_) => const YouTubeConnectedScreen());

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final accounts = scope.accounts;

    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        final imported = accounts.imported;
        return GlassPage(
          title: 'YouTube',
          trailing: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _confirmDisconnect(context, accounts),
            child: GlassPanel(
              blur: 18,
              tint: 0.07,
              edgeOpacity: 0.18,
              borderRadius: BorderRadius.circular(999),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Text(
                'Disconnect',
                style: T.caption
                    .copyWith(color: Pal.danger, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 6, 0, 40),
            children: [
              GlassPanel(
                blur: 22,
                tint: 0.10,
                edgeOpacity: 0.24,
                borderRadius: BorderRadius.circular(26),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [inkA(Pal.violet, 0.9), inkA(Pal.teal, 0.7)],
                        ),
                      ),
                      child: const Icon(Icons.person_rounded,
                          size: 26, color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            accounts.channel ?? 'Your channel',
                            style: T.title.copyWith(fontSize: 15.5),
                          ),
                          const SizedBox(height: 3),
                          Text('Signed in with Google', style: T.caption),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: inkA(Pal.green, 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: inkA(Pal.green, 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                                color: Pal.green, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Connected',
                            style: T.caption.copyWith(
                              fontSize: 11,
                              color: Pal.green,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SectionLabel('Import to library'),
              SettingsGroup(
                children: [
                  for (final playlist in accounts.playlists)
                    SettingRow(
                      title: playlist.title,
                      subtitle: '${playlist.videoCount} videos',
                      trailing: GlassSwitch(
                        value: playlist.selected,
                        onChanged: (value) =>
                            accounts.togglePlaylist(playlist.id),
                      ),
                    ),
                  SettingRow(
                    title: 'Auto-sync new playlists',
                    subtitle: 'Pull in playlists added later',
                    trailing: GlassSwitch(
                      value: accounts.autoSync,
                      onChanged: (value) => accounts.autoSync = value,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: imported || accounts.selectedCount == 0
                    ? null
                    : () => _import(context, accounts),
                child: Opacity(
                  opacity: imported || accounts.selectedCount == 0 ? 0.55 : 1,
                  child: Container(
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                            color: inkA(Colors.white, 0.16),
                            blurRadius: 28,
                            spreadRadius: -6),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          imported
                              ? Icons.check_rounded
                              : Icons.download_rounded,
                          size: 20,
                          color: Pal.bg,
                        ),
                        const SizedBox(width: 9),
                        Text(
                          imported
                              ? 'Imported'
                              : 'Import ${accounts.selectedCount} ${accounts.selectedCount == 1 ? 'playlist' : 'playlists'}',
                          style: T.body.copyWith(
                            color: Pal.bg,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  accounts.demoMode
                      ? 'Demo account: the playlist list is sample data. YouTube audio cannot be '
                          'played by a local file player, so imported playlists appear in Library '
                          'as references and do not start playback.'
                      : 'Imported playlists appear in Library.',
                  style: T.caption.copyWith(height: 1.45, color: Pal.inkFaint),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _import(BuildContext context, AccountsService accounts) {
    accounts.markImported();
    final count = accounts.selectedCount;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF11131F),
        content: Text(
          'Imported $count ${count == 1 ? 'playlist' : 'playlists'} to Library',
          style: T.body.copyWith(color: Pal.ink),
        ),
      ),
    );
  }

  Future<void> _confirmDisconnect(
      BuildContext context, AccountsService accounts) async {
    final confirmed = await showGlassSheet<bool>(
      context,
      title: 'Disconnect YouTube?',
      subtitle:
          'Imported references disappear from Library. Local audio is untouched.',
      children: [
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: 'Cancel',
                onTap: () => Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                label: 'Disconnect',
                primary: true,
                onTap: () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ],
    );

    if (confirmed != true) return;
    accounts.disconnect();
    if (context.mounted) Navigator.of(context).maybePop();
  }
}
