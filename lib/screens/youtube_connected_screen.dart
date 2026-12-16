import 'package:flutter/material.dart';

import '../widgets/page_scaffold.dart';
import 'youtube_tab.dart';

/// Kept as a separate route so existing deep links and imports still work.
class YouTubeConnectedScreen extends StatelessWidget {
  const YouTubeConnectedScreen({super.key});

  static Route<void> route() =>
      glassRoute<void>((_) => const YouTubeConnectedScreen());

  @override
  Widget build(BuildContext context) {
    return const GlassPage(
      title: 'YouTube',
      child: YouTubeTab(embedded: false),
    );
  }
}
