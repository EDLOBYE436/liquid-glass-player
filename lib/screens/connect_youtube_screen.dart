import 'package:flutter/material.dart';

import '../widgets/page_scaffold.dart';
import 'youtube_tab.dart';

/// Pushed from Settings / the Library banner. The YouTube tab is the usual
/// entry point; this route keeps deep links working.
class ConnectYouTubeScreen extends StatelessWidget {
  const ConnectYouTubeScreen({super.key, this.query});
  final String? query;

  static Route<void> route({String? query}) =>
      glassRoute<void>((_) => ConnectYouTubeScreen(query: query));

  @override
  Widget build(BuildContext context) {
    return GlassPage(
      padding: EdgeInsets.zero,
      title: 'YouTube',
      child: YouTubeTab(embedded: false, initialQuery: query),
    );
  }
}
