import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../theme/palette.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';
import 'youtube_connected_screen.dart';

class ConnectYouTubeScreen extends StatelessWidget {
  const ConnectYouTubeScreen({super.key});

  static Route<void> route() =>
      glassRoute<void>((_) => const ConnectYouTubeScreen());

  @override
  Widget build(BuildContext context) {
    final accounts = AppScope.of(context).accounts;

    return ListenableBuilder(
      listenable: accounts,
      builder: (context, _) {
        final busy = accounts.authorizing;
        return GlassPage(
          title: 'Accounts',
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 40),
            children: [
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [inkA(Pal.danger, 0.95), inkA(Pal.rose, 0.6)],
                    ),
                    boxShadow: [
                      BoxShadow(
                          color: inkA(Pal.danger, 0.45),
                          blurRadius: 40,
                          spreadRadius: -6),
                    ],
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      size: 46, color: Colors.white),
                ),
              ),
              const SizedBox(height: 26),
              Center(
                child: Text('Connect YouTube',
                    style: T.display.copyWith(fontSize: 28)),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Bring the playlists you already made into one place. Local files keep '
                  'playing from this device; YouTube items stay on YouTube.',
                  textAlign: TextAlign.center,
                  style: T.body.copyWith(color: Pal.inkSoft, height: 1.5),
                ),
              ),
              const SizedBox(height: 28),
              const SectionLabel('What this app will see',
                  padding: EdgeInsets.fromLTRB(6, 0, 6, 10)),
              GlassPanel(
                blur: 18,
                tint: 0.07,
                edgeOpacity: 0.18,
                borderRadius: BorderRadius.circular(24),
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
                child: Column(
                  children: const [
                    _AccessRow(
                        icon: Icons.queue_music_rounded,
                        label: 'Playlists and their titles'),
                    _AccessRow(
                        icon: Icons.favorite_rounded,
                        label: 'Videos you liked'),
                    _AccessRow(
                        icon: Icons.account_circle_rounded,
                        label: 'Channel name and avatar'),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              _GoogleButton(
                busy: busy,
                onTap: busy ? null : () => _connect(context),
              ),
              const SizedBox(height: 14),
              Center(
                child: TextButton(
                  onPressed:
                      busy ? null : () => Navigator.of(context).maybePop(),
                  style: TextButton.styleFrom(foregroundColor: Pal.inkSoft),
                  child: Text('Not now',
                      style: T.body.copyWith(color: Pal.inkSoft)),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  'Demo flow: this build does not contact Google. Sign-in is simulated so the '
                  'screens and the import selection can be reviewed without OAuth credentials.',
                  textAlign: TextAlign.center,
                  style: T.caption.copyWith(height: 1.45, color: Pal.inkFaint),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _connect(BuildContext context) async {
    final scope = AppScope.read(context);
    final accounts = scope.accounts;

    final confirmed = await showGlassSheet<bool>(
      context,
      title: 'Choose an account',
      subtitle: 'to continue to Liquid Glass',
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(true),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [inkA(Pal.violet, 0.9), inkA(Pal.teal, 0.7)],
                    ),
                  ),
                  child: const Icon(Icons.person_rounded,
                      size: 22, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Your channel',
                          style: T.title.copyWith(fontSize: 14.5)),
                      const SizedBox(height: 2),
                      Text('your.channel@gmail.com', style: T.caption),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    size: 20, color: Pal.inkFaint),
              ],
            ),
          ),
        ),
      ],
    );

    if (confirmed != true) return;
    await accounts.signIn();
    if (!context.mounted) return;
    if (accounts.connected) {
      Navigator.of(context).pushReplacement(YouTubeConnectedScreen.route());
    }
  }
}

class _AccessRow extends StatelessWidget {
  const _AccessRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Pal.inkSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: T.body.copyWith(color: Pal.ink)),
          ),
          const Icon(Icons.check_rounded, size: 18, color: Pal.green),
        ],
      ),
    );
  }
}

class _GoogleButton extends StatelessWidget {
  const _GoogleButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onTap == null ? 0.7 : 1,
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                  color: inkA(Colors.white, 0.18),
                  blurRadius: 30,
                  spreadRadius: -6),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: Pal.bg),
                )
              else
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: inkA(Pal.bg, 0.18), width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'G',
                    style: T.title.copyWith(
                      fontSize: 14,
                      color: const Color(0xFF4285F4),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              const SizedBox(width: 10),
              Text(
                busy ? 'Connecting…' : 'Continue with Google',
                style: T.body.copyWith(
                    color: Pal.bgDeep,
                    fontWeight: FontWeight.w700,
                    fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
