import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../models/track.dart';
import '../services/youtube_library.dart';
import '../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';

Future<void> launchYouTube(BuildContext context, Uri url,
    {bool website = false, List<String> queue = const []}) async {
  final scope = AppScope.read(context);
  final list = url.queryParameters['list'];
  if (!website &&
      !const {'WL', 'LL'}.contains(list) &&
      const {'/watch', '/playlist'}.contains(url.path)) {
    final library = scope.accounts.library;
    final items = [...library.playlists, ...library.videos];
    Track fromUrl(Uri value) {
      final saved = items.where((e) => e.url == value).firstOrNull;
      return saved?.track ?? Track.youtube(value);
    }

    final tracks = queue.isEmpty
        ? [fromUrl(url)]
        : [
            for (final id in queue)
              fromUrl(Uri.https('www.youtube.com', '/watch', {'v': id}))
          ];
    await scope.player.playTracks(tracks,
        startIndex: queue.indexOf(url.queryParameters['v'] ?? ''));
    return;
  }
  final ok = await scope.accounts.open(url, website: true);
  if (ok) {
    if (context.mounted) await scope.player.pause();
    return;
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(
      content: Text('Could not open YouTube. Please try again.'),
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

  Future<void> _local(SavedYouTube item) async {
    final scope = AppScope.read(context);
    final saved = await Navigator.of(context)
        .push(glassRoute<bool>((_) => LocalPlaylistScreen(item: item)));
    if (!mounted || saved != true) return;
    final files =
        scope.accounts.library.linked(item.list, scope.library.tracks);
    if (files.isNotEmpty) await scope.player.playTracks(files);
  }

  Future<void> _options(SavedYouTube item) async {
    final library = AppScope.read(context).accounts.library;
    final action = await showGlassSheet<String>(context,
        title: 'Library options',
        children: [
          for (final option in [
            if (item.isPlaylist)
              ('Link songs from Home', Icons.lock_outline_rounded),
            ('Add to queue', Icons.queue_music_rounded),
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
    if (action == 'Link songs from Home') return _local(item);
    if (action == 'Add to queue') {
      final scope = AppScope.read(context);
      final local = library.screenOff
          ? library.linked(item.list, scope.library.tracks)
          : <Track>[];
      for (final track in local.isEmpty ? [item.track] : local) {
        scope.player.enqueue(track);
      }
      _show('Added to queue.');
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
                if (item.isPlaylist && library.screenOff) {
                  final scope = AppScope.read(context);
                  final files = library.linked(item.list, scope.library.tracks);
                  if (files.isEmpty) {
                    _local(item);
                  } else {
                    scope.player.playTracks(files);
                  }
                  return;
                }
                launchYouTube(context, item.url,
                    queue: item.isPlaylist
                        ? const []
                        : videos.map((v) => v.video!).toList());
              }

              Widget row(SavedYouTube item) => _SavedRow(
                  key: ValueKey(item.url),
                  item: item,
                  listening: item.isPlaylist && library.screenOff,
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
                                    'Tap a playlist to link your own audio files. YouTube needs the screen on.',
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
      required this.listening,
      required this.onTap,
      required this.options});
  final SavedYouTube item;
  final bool listening;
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
                                            ? (listening
                                                ? 'Screen off · Local files'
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

class LocalPlaylistScreen extends StatefulWidget {
  const LocalPlaylistScreen({super.key, required this.item});
  final SavedYouTube item;
  @override
  State<LocalPlaylistScreen> createState() => _LocalPlaylistScreenState();
}

class _LocalPlaylistScreenState extends State<LocalPlaylistScreen> {
  late final selected =
      AppScope.read(context).accounts.library.keysFor(widget.item).toList();
  bool busy = false;
  String? error;

  Future<void> pickFiles() async {
    setState(() {
      busy = true;
      error = null;
    });
    final library = AppScope.read(context).library;
    final files = await library.importFromFiles();
    if (!mounted) return;
    setState(() {
      for (final track in files) {
        if (!selected.contains(track.localKey)) selected.add(track.localKey);
      }
      busy = false;
      error = library.error;
    });
  }

  Future<void> save() async {
    final scope = AppScope.read(context);
    final library = scope.accounts.library;
    final available = scope.library.tracks.map((e) => e.localKey).toSet();
    setState(() => busy = true);
    final keys = selected.where(available.contains).toList();
    if (!await library.linkFiles(widget.item, keys)) {
      if (mounted) {
        setState(() {
          busy = false;
          error = library.error ?? 'Try again.';
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final library = AppScope.of(context).library;
    return GlassPage(
      title: 'Screen off',
      trailing:
          TextButton(onPressed: busy ? null : save, child: const Text('Save')),
      child: ListenableBuilder(
          listenable: library,
          builder: (context, _) {
            final tracks = library.tracks;
            return ListView.builder(
                itemCount: tracks.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(widget.item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: T.title),
                          const SizedBox(height: 10),
                          Text(
                              'YouTube needs the screen on. Choose your own audio files in playback order to listen while locked.',
                              style: T.body),
                          const SizedBox(height: 12),
                          SettingsGroup(children: [
                            SettingRow(
                                title: 'Add music from device',
                                icon: Icons.add_rounded,
                                onTap: busy ? null : pickFiles),
                            if (selected.isNotEmpty)
                              SettingRow(
                                  title: 'Clear selection',
                                  icon: Icons.clear_rounded,
                                  onTap: busy
                                      ? null
                                      : () => setState(selected.clear)),
                          ]),
                          if (error != null) Text(error!, style: T.caption),
                          if (busy) const LinearProgressIndicator(),
                          const SizedBox(height: 16),
                        ]);
                  }
                  final track = tracks[i - 1];
                  final key = track.localKey;
                  final order = selected.indexOf(key);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text(track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.body),
                    subtitle: Text(track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.caption),
                    trailing: order < 0
                        ? const Icon(Icons.add_circle_outline_rounded,
                            color: Pal.inkSoft)
                        : CircleAvatar(
                            radius: 14,
                            backgroundColor: Pal.ink,
                            child: Text((order + 1).toString(),
                                style: const TextStyle(color: Pal.bg))),
                    onTap: busy
                        ? null
                        : () => setState(() {
                              if (order < 0) {
                                selected.add(key);
                              } else {
                                selected.removeAt(order);
                              }
                            }),
                  );
                });
          }),
    );
  }
}
