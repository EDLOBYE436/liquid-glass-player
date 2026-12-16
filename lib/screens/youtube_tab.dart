import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../services/youtube_search.dart';
import '../services/accounts_service.dart';
import '../widgets/transitions.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/controls.dart';
import '../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import 'youtube_library_screen.dart';

Future<void> showYouTubeAccount(BuildContext context) async {
  final target = await showGlassSheet<Uri>(
    context,
    title: 'Your YouTube',
    subtitle:
        'Google manages your account. Use the YouTube site for private playlists.',
    children: [
      for (final entry in [
        (Icons.login_rounded, 'Sign in with Google', YouTubeLinks.signIn),
        (
          Icons.person_add_alt_rounded,
          'Create Google account',
          YouTubeLinks.register
        ),
        (
          Icons.account_circle_outlined,
          'My YouTube library',
          YouTubeLinks.library
        ),
        (Icons.playlist_play_rounded, 'Your playlists', YouTubeLinks.playlists),
        (Icons.favorite_border_rounded, 'Liked videos', YouTubeLinks.liked),
      ])
        SettingRow(
          title: entry.$2,
          icon: entry.$1,
          chevron: true,
          onTap: () => Navigator.of(context).pop(entry.$3),
        ),
    ],
  );
  if (target != null && context.mounted) {
    await launchYouTube(context, target, website: true);
  }
}

class YouTubeTab extends StatefulWidget {
  const YouTubeTab({
    super.key,
    this.bottomInset = 0,
    this.embedded = true,
    this.initialQuery,
  });

  final double bottomInset;
  final bool embedded;
  final String? initialQuery;

  @override
  State<YouTubeTab> createState() => _YouTubeTabState();
}

class _YouTubeTabState extends State<YouTubeTab> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();
  final YouTubeSearchService _youtube = YouTubeSearchService();

  List<YouTubeVideo> _results = const <YouTubeVideo>[];
  String _query = '';
  String? _error;
  bool _loading = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final seed = widget.initialQuery?.trim() ?? '';
    if (seed.isNotEmpty) {
      _search.text = seed;
      _query = seed;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runSearch(seed);
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    } on PlatformException {
      text = null;
    }
    if (!mounted) return;
    if (text != null && text.isNotEmpty) {
      try {
        final link = YouTubeLinks.parse(text);
        if (link != null) {
          _search.text = text;
          await _runSearch(text);
          return;
        }
      } on FormatException {
        // Never search for arbitrary clipboard contents.
      }
    }
    if (mounted) {
      _edit(_search.text);
      setState(() => _linkError =
          'Copy a YouTube link first, or paste it in the field above.');
    }
  }

  Uri? get _media {
    try {
      return YouTubeLinks.parse(_query);
    } on FormatException {
      return null;
    }
  }

  int _request = 0;
  String? _linkError;

  void _edit(String value) {
    ++_request;
    setState(() {
      _query = value;
      _results = const [];
      _error = _linkError = null;
      _submitted = _loading = false;
    });
  }

  Future<void> _runSearch(String raw, {bool external = false}) async {
    final query = raw.trim();
    _focus.unfocus();
    _edit(query);
    if (query.isEmpty) return launchYouTube(context, YouTubeLinks.home);
    final request = _request;
    try {
      final link = YouTubeLinks.parse(query);
      if (link != null) return await launchYouTube(context, link);
    } on FormatException {
      setState(() => _linkError = 'Paste a YouTube video or playlist link.');
      return;
    }
    AppScope.read(context).accounts.rememberSearch(query);
    if (external || !_youtube.liveEnabled) {
      return launchYouTube(context, YouTubeLinks.search(query));
    }
    setState(() {
      _submitted = true;
      _loading = true;
    });
    try {
      final results = await _youtube.search(query);
      if (mounted && request == _request) setState(() => _results = results);
    } on YouTubeSearchException catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _openYouTubeSearch() => _runSearch(_search.text, external: true);

  @override
  Widget build(BuildContext context) {
    final media = _media;
    final body = ListView(
      padding: EdgeInsets.fromLTRB(20, 2, 20, widget.bottomInset + 24),
      children: [
        _SearchBar(
          controller: _search,
          focusNode: _focus,
          onSubmitted: _runSearch,
          onChanged: _edit,
        ),
        const SizedBox(height: 8),
        if (media != null)
          SettingsGroup(children: [
            SettingRow(
              title: media.queryParameters.containsKey('list')
                  ? 'Play playlist'
                  : 'Play video',
              subtitle: media.queryParameters['index'] == null
                  ? 'YouTube'
                  : 'Start at track ${media.queryParameters['index']}',
              icon: Icons.play_circle_fill_rounded,
              onTap: () => _runSearch(_search.text),
            ),
            SettingRow(
              title: media.queryParameters.containsKey('list')
                  ? 'Save playlist'
                  : 'Add to Saved videos',
              icon: Icons.playlist_add_rounded,
              onTap: () {
                _focus.unfocus();
                Navigator.of(context)
                    .push(YouTubeLibraryScreen.route(add: media));
              },
            ),
            SettingRow(
              title: 'Listening mode',
              subtitle: 'Built-in player · Screen-off support varies',
              icon: Icons.lock_outline_rounded,
              onTap: () {
                _focus.unfocus();
                launchYouTube(context, media, listening: true);
              },
            ),
            SettingRow(
              title: 'Play on the YouTube site',
              subtitle: 'For private videos and playlists',
              icon: Icons.account_circle_outlined,
              onTap: () => launchYouTube(context, media, website: true),
            ),
          ])
        else if (_linkError != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(_linkError!, style: T.body),
          )
        else if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 80),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child:
                    CircularProgressIndicator(strokeWidth: 2, color: Pal.teal),
              ),
            ),
          )
        else if (_error != null)
          _ErrorCard(
            message: _error!,
            onOpen: _openYouTubeSearch,
            onRetry: () => _runSearch(_search.text),
          )
        else if (_results.isNotEmpty)
          ..._resultRows()
        else
          _EmptyState(
            onPaste: _paste,
            onSubmit: () => _runSearch(_search.text),
            query: _query,
            submitted: _submitted,
            onOpen: _openYouTubeSearch,
          ),
      ],
    );

    if (!widget.embedded) return body;

    return Column(
      children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Row(
              children: [
                const Expanded(child: Text('YouTube', style: T.display)),
                Tooltip(
                  message: 'Your YouTube',
                  child: GlassIconButton(
                    icon: Icons.account_circle_outlined,
                    size: 44,
                    iconSize: 23,
                    onTap: () => showYouTubeAccount(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  List<Widget> _resultRows() {
    return <Widget>[
      for (var i = 0; i < _results.length; i++)
        RiseIn(
          key: ValueKey(_results[i].id),
          index: i,
          child: _VideoRow(
            video: _results[i],
            onTap: () => launchYouTube(context,
                Uri.https(YouTubeLinks.host, '/watch', {'v': _results[i].id})),
          ),
        ),
    ];
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
    required this.onChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      tint: 0.16,
      blur: 8,
      borderRadius: BorderRadius.circular(999),
      edgeOpacity: 0.4,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 50,
        child: Row(
          children: [
            const Icon(Icons.search_rounded, size: 19, color: Pal.inkSoft),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                textInputAction: TextInputAction.search,
                onSubmitted: onSubmitted,
                onChanged: onChanged,
                style: T.body.copyWith(color: Pal.ink, fontSize: 16),
                cursorColor: Pal.ink,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: 'Search YouTube',
                  hintStyle: T.body.copyWith(color: Pal.inkSoft, fontSize: 16),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                if (value.text.isEmpty) return const SizedBox(width: 2);
                return GestureDetector(
                  onTap: () {
                    controller.clear();
                    onChanged('');
                  },
                  child: const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(Icons.close_rounded,
                        size: 18, color: Pal.inkFaint),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.onSubmit,
    required this.onPaste,
    required this.query,
    required this.submitted,
    required this.onOpen,
  });

  final VoidCallback onSubmit;
  final VoidCallback onPaste;
  final String query;
  final bool submitted;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final empty = query.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        children: [
          Text(submitted ? 'No videos found' : 'Search YouTube',
              textAlign: TextAlign.center,
              style: T.title.copyWith(fontSize: 20)),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 30),
            child: Text(
              submitted
                  ? 'Try another title or artist.'
                  : 'Find any song or video, or paste a YouTube link.',
              textAlign: TextAlign.center,
              style: T.body.copyWith(fontSize: 15, height: 1.3),
            ),
          ),
          const SizedBox(height: 20),
          if (empty)
            SettingsGroup(children: [
              SettingRow(
                  title: 'Paste & play',
                  icon: Icons.content_paste_go_rounded,
                  subtitle: 'YouTube video or playlist',
                  onTap: onPaste),
              SettingRow(
                  title: 'Saved playlists',
                  icon: Icons.library_music_outlined,
                  onTap: () =>
                      Navigator.of(context).push(YouTubeLibraryScreen.route())),
              SettingRow(
                  title: 'Sign in with Google',
                  icon: Icons.login_rounded,
                  onTap: () => launchYouTube(context, YouTubeLinks.signIn,
                      website: true)),
              SettingRow(
                  title: 'Create Google account',
                  icon: Icons.person_add_alt_rounded,
                  onTap: () => launchYouTube(context, YouTubeLinks.register,
                      website: true)),
              SettingRow(
                  title: 'Your playlists',
                  icon: Icons.playlist_play_rounded,
                  onTap: () => launchYouTube(context, YouTubeLinks.playlists,
                      website: true)),
            ]),
          const SizedBox(height: 14),
          GlassChip(
            label: empty || submitted ? 'Open YouTube' : 'Search YouTube',
            icon: Icons.play_circle_outline_rounded,
            onTap: submitted ? onOpen : onSubmit,
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.onOpen,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onOpen;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: GlassPanel(
        blur: 18,
        tint: 0.08,
        borderRadius: BorderRadius.circular(24),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cloud_off_rounded,
                    size: 18, color: Pal.inkSoft),
                const SizedBox(width: 8),
                Expanded(
                    child: Text('Live search unavailable',
                        style: T.title.copyWith(fontSize: 15))),
              ],
            ),
            const SizedBox(height: 8),
            Text(message, style: T.caption.copyWith(height: 1.45)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                GlassButton(
                  label: 'Open YouTube',
                  icon: Icons.open_in_new_rounded,
                  primary: true,
                  onTap: onOpen,
                ),
                GlassButton(
                  label: 'Retry',
                  icon: Icons.refresh_rounded,
                  onTap: onRetry,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoRow extends StatelessWidget {
  const _VideoRow({required this.video, required this.onTap});

  final YouTubeVideo video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            _Thumb(video: video),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.title.copyWith(fontSize: 16, height: 1.25),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    video.duration.isEmpty
                        ? video.channel
                        : '${video.channel} · ${video.duration}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.caption.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.north_east_rounded, size: 15, color: Pal.inkFaint),
          ],
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.video});

  final YouTubeVideo video;

  @override
  Widget build(BuildContext context) {
    final fallback = _thumbFallback(video.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Stack(
          fit: StackFit.expand,
          children: [
            fallback,
            if (video.thumbnailUrl.isNotEmpty)
              Image.network(
                video.thumbnailUrl,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => fallback,
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withAlpha(20),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbFallback(String seed) {
    final hash = seed.codeUnits
        .fold<int>(7, (acc, value) => (acc * 31 + value) & 0x7fffffff);
    final hue = (hash % 360).toDouble();
    final first = HSVColor.fromAHSV(1, hue, 0.72, 0.92).toColor();
    final second = HSVColor.fromAHSV(1, (hue + 42) % 360, 0.75, 0.48).toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [first, second],
        ),
      ),
      child: const Center(
        child: Icon(Icons.play_arrow_rounded, size: 23, color: Colors.white),
      ),
    );
  }
}
