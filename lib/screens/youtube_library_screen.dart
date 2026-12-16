import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../services/youtube_library.dart';
import '../services/bridge.dart';
import '../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';

Future<void> launchYouTube(BuildContext context, Uri url,
    {bool website = false,
    bool useBrave = false,
    List<String> queue = const []}) async {
  final scope = AppScope.read(context);
  final ok = await scope.accounts
      .open(url, website: website, useBrave: useBrave, queue: queue);
  if (ok) {
    if (context.mounted) await scope.player.pause();
    return;
  }
  if (!context.mounted) return;
  if (useBrave) {
    final choice = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
              backgroundColor: Pal.bg,
              title: const Text('Brave could not open'),
              content: const Text(
                  'Install the free Brave browser for screen-off listening, or keep playing here with the screen on.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cancel')),
                TextButton(
                    onPressed: () => Navigator.pop(dialog, 'here'),
                    child: const Text('Play here')),
                TextButton(
                    onPressed: () => Navigator.pop(dialog, 'store'),
                    child: const Text('Get Brave')),
              ],
            ));
    if (!context.mounted) return;
    if (choice == 'here') return launchYouTube(context, url);
    if (choice != 'store') return;
    try {
      final opened = await kMusicChannel.invokeMethod<bool>('openBraveStore');
      if (opened == true || !context.mounted) return;
    } on PlatformException {
      if (!context.mounted) return;
    } on MissingPluginException {
      if (!context.mounted) return;
    }
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(useBrave
          ? 'Search for Brave in your app store.'
          : 'Could not open YouTube. Please try again.'),
    ));
}

class YouTubeLibraryScreen extends StatefulWidget {
  const YouTubeLibraryScreen({super.key, this.add});
  final Uri? add;

  static Route<void> route({Uri? add}) =>
      glassRoute<void>((_) => YouTubeLibraryScreen(add: add));

  @override
  State<YouTubeLibraryScreen> createState() => _YouTubeLibraryScreenState();
}

class _YouTubeLibraryScreenState extends State<YouTubeLibraryScreen> {
  final _text = TextEditingController();
  String? _message;
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    if (widget.add != null) {
      _text.text = widget.add.toString();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _save();
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _show(String? message, {bool invalid = false}) {
    setState(() {
      _message = message;
      _invalid = invalid;
    });
  }

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on PlatformException {
      text = null;
    }
    if (!mounted) return;
    try {
      SavedYouTube.parse(text ?? '');
      _text.text = text!.trim();
      await _save();
    } on FormatException {
      _show('Copy a YouTube playlist or video link first.', invalid: true);
    }
  }

  Future<void> _save() async {
    final library = AppScope.read(context).accounts.library;
    if (library.busy) return;
    final SavedYouTube item;
    try {
      item = SavedYouTube.parse(_text.text);
    } on FormatException {
      _show('Enter a YouTube playlist or video link.', invalid: true);
      return;
    }
    FocusScope.of(context).unfocus();
    _show(null);
    final result = await library.add(item);
    if (!mounted || result == SaveResult.failed) return;
    _text.clear();
    _show(result == SaveResult.duplicate
        ? 'Already in your library.'
        : item.isPlaylist
            ? 'Playlist added.'
            : 'Added to Saved videos.');
  }

  Future<void> _options(SavedYouTube item) async {
    final library = AppScope.read(context).accounts.library;
    final action = await showGlassSheet<String>(context,
        title: 'Library options',
        children: [
          for (final option in [
            ('Open in Brave', Icons.lock_outline_rounded),
            ('Open on YouTube', Icons.open_in_new_rounded),
            ('Rename', Icons.edit_outlined),
            ('Remove from library', Icons.remove_circle_outline_rounded),
          ])
            SettingRow(
                title: option.$1,
                icon: option.$2,
                onTap: () => Navigator.pop(context, option.$1)),
        ]);
    if (!mounted || action == null) return;
    if (action == 'Open in Brave') {
      await launchYouTube(context, item.url, useBrave: true);
      return;
    }
    if (action == 'Open on YouTube') {
      await launchYouTube(context, item.url, website: true);
      return;
    }
    if (action == 'Rename') {
      var name = item.title;
      final next = await showDialog<String>(
          context: context,
          builder: (dialog) => AlertDialog(
                backgroundColor: Pal.bg,
                title: const Text('Rename'),
                content: TextFormField(
                    initialValue: name,
                    autofocus: true,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (s) => name = s,
                    onFieldSubmitted: (s) => Navigator.pop(dialog, s)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('Cancel')),
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, name),
                      child: const Text('Save')),
                ],
              ));
      if (!mounted || next == null || next.trim().isEmpty) return;
      if (await library.update(item, newTitle: next) && mounted) {
        _show('Name updated.');
      }
      return;
    }
    final remove = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
              backgroundColor: Pal.bg,
              title: const Text('Remove from library?'),
              content:
                  const Text('The original on YouTube will stay available.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cancel')),
                TextButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text('Remove')),
              ],
            ));
    if (mounted && remove == true && await library.update(item) && mounted) {
      _show('Removed from library.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).accounts.library;
    return GlassPage(
        title: 'YouTube playlists',
        child: ListenableBuilder(
            listenable: library,
            builder: (context, _) {
              final playlists = library.playlists.reversed.toList();
              final videos = library.videos;
              void play(SavedYouTube item) {
                launchYouTube(context, item.url,
                    useBrave: item.isPlaylist && library.screenOff,
                    queue: item.isPlaylist
                        ? const []
                        : videos.map((v) => v.video!).toList());
              }

              Widget row(SavedYouTube item) => _SavedRow(
                  key: ValueKey(item.url),
                  item: item,
                  inBrave: item.isPlaylist && library.screenOff,
                  onTap: () => play(item),
                  options: library.busy ? null : () => _options(item));
              return CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                          const SizedBox(height: 10),
                          GlassPanel(
                              tint: .14,
                              blur: 15,
                              edgeOpacity: .54,
                              borderRadius: BorderRadius.circular(26),
                              padding:
                                  const EdgeInsets.fromLTRB(16, 16, 16, 14),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text('Add from YouTube',
                                        style: T.title.copyWith(fontSize: 18)),
                                    const SizedBox(height: 6),
                                    Text(
                                        'Paste a playlist link or add a song to Saved videos.',
                                        style:
                                            T.caption.copyWith(height: 1.35)),
                                    const SizedBox(height: 14),
                                    TextField(
                                        controller: _text,
                                        enabled: !library.busy,
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        keyboardType: TextInputType.url,
                                        textInputAction: TextInputAction.done,
                                        style: T.body.copyWith(
                                            color: Pal.ink, fontSize: 16),
                                        onChanged: (_) => _show(null),
                                        onSubmitted: (_) => _save(),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          filled: true,
                                          fillColor: inkA(Colors.black, .16),
                                          hintText: 'YouTube link',
                                          hintStyle: T.body,
                                          prefixIcon: const Icon(
                                              Icons.link_rounded,
                                              color: Pal.inkSoft,
                                              size: 20),
                                          border: OutlineInputBorder(
                                              borderSide: BorderSide.none,
                                              borderRadius:
                                                  BorderRadius.circular(16)),
                                        )),
                                    const SizedBox(height: 12),
                                    if (library.busy)
                                      const Center(
                                          child: Padding(
                                              padding: EdgeInsets.all(9),
                                              child: SizedBox(
                                                  width: 22,
                                                  height: 22,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2))))
                                    else if (!library.ready)
                                      Center(
                                          child: GlassButton(
                                              label: 'Retry',
                                              onTap: library.load))
                                    else
                                      ValueListenableBuilder<TextEditingValue>(
                                          valueListenable: _text,
                                          builder: (context, input, _) {
                                            final empty =
                                                input.text.trim().isEmpty;
                                            return Center(
                                                child: GlassButton(
                                                    label: empty
                                                        ? 'Paste & add'
                                                        : 'Add to library',
                                                    icon: empty
                                                        ? Icons
                                                            .content_paste_rounded
                                                        : Icons.add_rounded,
                                                    primary: true,
                                                    onTap: empty
                                                        ? _paste
                                                        : _save));
                                          }),
                                    if (library.error != null ||
                                        _message != null) ...[
                                      const SizedBox(height: 10),
                                      Text(library.error ?? _message!,
                                          textAlign: TextAlign.center,
                                          style: T.caption.copyWith(
                                              color: (_invalid ||
                                                      library.error != null)
                                                  ? Pal.teal
                                                  : Pal.ink)),
                                    ],
                                  ])),
                          if (playlists.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            SettingsGroup(children: [
                              SettingRow(
                                title: 'Screen off',
                                subtitle:
                                    'Open playlists in Brave. Tap Play all before locking your phone.',
                                icon: Icons.lock_outline_rounded,
                                trailing: GlassSwitch(
                                    value: library.screenOff,
                                    onChanged: (value) async {
                                      if (await library.setScreenOff(value) &&
                                          mounted) {
                                        _show(null);
                                      }
                                    }),
                              ),
                            ]),
                            const SectionLabel('Playlists'),
                          ],
                        ])),
                    SliverList.builder(
                        itemCount: playlists.length,
                        itemBuilder: (context, i) => row(playlists[i])),
                    if (videos.isNotEmpty) ...[
                      SliverToBoxAdapter(
                          child: Padding(
                              padding: const EdgeInsets.fromLTRB(2, 20, 0, 9),
                              child: Row(children: [
                                Expanded(
                                    child: Text('Saved videos',
                                        style: T.title.copyWith(fontSize: 17))),
                                TextButton.icon(
                                    onPressed: () => play(videos.first),
                                    icon: const Icon(Icons.play_arrow_rounded),
                                    label: const Text('Play all')),
                              ]))),
                      SliverList.builder(
                          itemCount: videos.length,
                          itemBuilder: (context, i) => row(videos[i])),
                    ],
                    if (library.ready && library.count == 0 && !library.busy)
                      SliverToBoxAdapter(
                          child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(32, 52, 32, 26),
                              child: Column(children: [
                                const Icon(Icons.queue_music_rounded,
                                    color: Pal.inkSoft, size: 40),
                                const SizedBox(height: 10),
                                Text('Your playlists will appear here',
                                    textAlign: TextAlign.center, style: T.body),
                              ]))),
                    const SliverToBoxAdapter(child: SizedBox(height: 26)),
                  ]);
            }));
  }
}

class _SavedRow extends StatelessWidget {
  const _SavedRow(
      {super.key,
      required this.item,
      required this.inBrave,
      required this.onTap,
      required this.options});
  final SavedYouTube item;
  final bool inBrave;
  final VoidCallback onTap;
  final VoidCallback? options;

  @override
  Widget build(BuildContext context) {
    final cover = item.coverId;
    final icon = Icon(
        item.isPlaylist ? Icons.queue_music_rounded : Icons.music_note_rounded,
        color: Colors.white);
    return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: GlassPanel(
            blur: 10,
            tint: .12,
            edgeOpacity: .35,
            borderRadius: BorderRadius.circular(21),
            padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
            child: Row(children: [
              Expanded(
                  child: InkWell(
                      onTap: onTap,
                      child: Row(children: [
                        ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: SizedBox(
                                height: 55,
                                width: 55,
                                child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                        gradient: Pal.artPlaceholder),
                                    child: cover == null
                                        ? icon
                                        : Image.network(
                                            'https://i.ytimg.com/vi/$cover/mqdefault.jpg',
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                icon)))),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(item.title,
                                  style: T.title.copyWith(fontSize: 15),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 4),
                              Row(children: [
                                const Icon(Icons.play_arrow_rounded,
                                    color: Pal.teal, size: 16),
                                const SizedBox(width: 3),
                                Flexible(
                                    child: Text(
                                        item.isPlaylist
                                            ? (inBrave
                                                ? 'Open in Brave'
                                                : 'Play playlist')
                                            : 'Play video',
                                        style: T.caption)),
                              ]),
                            ])),
                      ]))),
              IconButton(
                  tooltip: 'Library options',
                  icon:
                      const Icon(Icons.more_horiz_rounded, color: Pal.inkSoft),
                  onPressed: options),
            ])));
  }
}
