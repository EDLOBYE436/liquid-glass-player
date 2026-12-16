import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/track.dart';
import '../services/lyrics_service.dart';
import '../services/player_service.dart';
import '../services/settings_service.dart';
import '../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/glass.dart';
import '../widgets/page_scaffold.dart';

class LyricsScreen extends StatefulWidget {
  const LyricsScreen({super.key});

  static Route<void> route() => glassRoute<void>((_) => const LyricsScreen());

  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _lineKeys = <int, GlobalKey>{};

  PlayerService? _player;
  Future<Lyrics?>? _future;
  String? _requestKey;
  String? _trackId;
  int _lastActive = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = AppScope.read(context).player;
    if (_player != player) {
      _player?.removeListener(_onPlayerChanged);
      _player = player;
      _player!.addListener(_onPlayerChanged);
    }
    if (_trackId != player.current?.id) {
      _trackId = player.current?.id;
      _load();
    }
  }

  @override
  void dispose() {
    _player?.removeListener(_onPlayerChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _onPlayerChanged() {
    final track = _player?.current;
    if (track?.id == _trackId) return;
    setState(() {
      _trackId = track?.id;
      _load();
    });
  }

  void _load() {
    final scope = AppScope.read(context);
    final track = scope.player.current;
    final source = scope.settings.lyricsSource;
    final key = '${track?.id}:${source.name}';
    if (key == _requestKey) return;
    _requestKey = key;
    _lastActive = -1;
    _lineKeys.clear();
    _future = track == null
        ? Future<Lyrics?>.value()
        : scope.lyrics.lyricsFor(track, source: source);
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void _retry() {
    final scope = AppScope.read(context);
    final track = scope.player.current;
    if (track == null) return;
    scope.lyrics.clearCache();
    setState(() {
      _requestKey = null;
      _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final settings = scope.settings;
    final player = scope.player;
    final track = player.current;

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return GlassPage(
          title: 'Lyrics',
          trailing: GlassPanel(
            blur: 18,
            tint: 0.07,
            edgeOpacity: 0.18,
            borderRadius: BorderRadius.circular(999),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              settings.lyricsSource == LyricsSource.off
                  ? 'Off'
                  : settings.lyricsSource == LyricsSource.local
                      ? 'Local .lrc'
                      : 'LRCLIB',
              style: T.caption.copyWith(fontSize: 11, color: Pal.inkSoft),
            ),
          ),
          bottomBar: track == null ? null : _Footer(player: player),
          child: FutureBuilder<Lyrics?>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Pal.teal),
                  ),
                );
              }

              final lyrics = snapshot.data;
              if (lyrics == null || lyrics.isEmpty) {
                return _EmptyLyrics(
                  track: track,
                  source: settings.lyricsSource,
                  onRetry: _retry,
                  onEnable: settings.lyricsSource == LyricsSource.off
                      ? () => settings.lyricsSource = LyricsSource.lrclib
                      : null,
                );
              }

              return _LyricsBody(
                lyrics: lyrics,
                position: player.position,
                showTranslation:
                    settings.showTranslation && lyrics.hasTranslation,
                scrollController: _scroll,
                lineKeys: _lineKeys,
                lastActive: _lastActive,
                onActive: (index) => _lastActive = index,
                onSeek: lyrics.synced ? (line) => player.seek(line.time) : null,
              );
            },
          ),
        );
      },
    );
  }
}

class _LyricsBody extends StatelessWidget {
  const _LyricsBody({
    required this.lyrics,
    required this.position,
    required this.showTranslation,
    required this.scrollController,
    required this.lineKeys,
    required this.lastActive,
    required this.onActive,
    required this.onSeek,
  });

  final Lyrics lyrics;
  final ValueListenable<Duration> position;
  final bool showTranslation;
  final ScrollController scrollController;
  final Map<int, GlobalKey> lineKeys;
  final int lastActive;
  final ValueChanged<int> onActive;
  final ValueChanged<LyricLine>? onSeek;

  @override
  Widget build(BuildContext context) {
    if (!lyrics.synced) {
      return SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(6, 24, 6, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final line in lyrics.lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  line.text,
                  style: T.title
                      .copyWith(fontSize: 17, height: 1.5, color: Pal.inkSoft),
                ),
              ),
            const SizedBox(height: 10),
            Text(
              'Unsynchronised text from ${lyrics.source}',
              style: T.caption,
            ),
          ],
        ),
      );
    }

    return ValueListenableBuilder<Duration>(
      valueListenable: position,
      builder: (context, value, _) {
        final active = lyrics.indexAt(value);
        if (active != lastActive) {
          onActive(active);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final key = lineKeys[active];
            final ctx = key?.currentContext;
            if (ctx != null) {
              Scrollable.ensureVisible(
                ctx,
                alignment: 0.42,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
              );
            }
          });
        }

        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(4, 40, 4, 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < lyrics.lines.length; i++)
                _Line(
                  key: lineKeys.putIfAbsent(i, () => GlobalKey()),
                  line: lyrics.lines[i],
                  active: i == active,
                  showTranslation: showTranslation,
                  onTap: onSeek == null ? null : () => onSeek!(lyrics.lines[i]),
                ),
              const SizedBox(height: 20),
              Text('Timed lyrics from ${lyrics.source}', style: T.caption),
            ],
          ),
        );
      },
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.line,
    required this.active,
    required this.showTranslation,
    this.onTap,
  });

  final LyricLine line;
  final bool active;
  final bool showTranslation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final translation = line.translation;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedScale(
                scale: active ? 1.06 : 1,
                alignment: Alignment.centerLeft,
                duration: const Duration(milliseconds: 700),
                curve: Pal.spring,
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOut,
                  style: T.display.copyWith(
                    fontSize: active ? 24 : 19,
                    height: 1.32,
                    letterSpacing: -0.4,
                    color: active ? Pal.ink : inkA(Pal.ink, 0.34),
                  ),
                  child: Text(line.text),
                )),
            if (showTranslation && translation != null) ...[
              const SizedBox(height: 4),
              Text(
                translation,
                style: T.body.copyWith(
                  fontSize: active ? 15 : 13,
                  height: 1.35,
                  color: active ? Pal.inkSoft : inkA(Pal.ink, 0.26),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyLyrics extends StatelessWidget {
  const _EmptyLyrics({
    required this.track,
    required this.source,
    required this.onRetry,
    this.onEnable,
  });

  final Track? track;
  final LyricsSource source;
  final VoidCallback onRetry;
  final VoidCallback? onEnable;

  @override
  Widget build(BuildContext context) {
    final title = source == LyricsSource.off
        ? 'Lyrics are switched off'
        : track == null
            ? 'Nothing playing'
            : 'No lyrics found';

    final message = source == LyricsSource.off
        ? 'Pick a source in Settings to look for timed lyrics.'
        : track == null
            ? 'Start a track, then come back.'
            : 'Nothing on LRCLIB matched “${track!.title}” by ${track!.artist}. '
                'Try a different source, or check the spelling of the tags in the file.';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
        child: GlassPanel(
          blur: 24,
          tint: 0.09,
          edgeOpacity: 0.22,
          borderRadius: BorderRadius.circular(28),
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [inkA(Pal.teal, 0.22), inkA(Pal.violet, 0.2)],
                  ),
                  border: Border.all(color: inkA(Colors.white, 0.14)),
                ),
                child:
                    const Icon(Icons.lyrics_rounded, size: 26, color: Pal.ink),
              ),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: T.display.copyWith(fontSize: 21)),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: T.body.copyWith(color: Pal.inkSoft, height: 1.5),
              ),
              const SizedBox(height: 18),
              if (onEnable != null)
                GlassButton(
                  label: 'Use LRCLIB',
                  icon: Icons.cloud_download_rounded,
                  primary: true,
                  onTap: onEnable,
                )
              else
                GlassButton(
                  label: 'Search again',
                  icon: Icons.refresh_rounded,
                  onTap: onRetry,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.player});

  final PlayerService player;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: ValueListenableBuilder<Duration>(
        valueListenable: player.position,
        builder: (context, position, _) {
          final total = player.duration.inMilliseconds;
          final fraction = total <= 0
              ? 0.0
              : (position.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiquidSlider(
                value: fraction,
                onScrub: (value) => player.seekFraction(value),
                onSeek: (value) => player.seekFraction(value),
              ),
              Row(
                children: [
                  Text(_clock(position), style: T.mono.copyWith(fontSize: 11)),
                  const Spacer(),
                  Text(_clock(player.duration),
                      style:
                          T.mono.copyWith(fontSize: 11, color: Pal.inkFaint)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  String _clock(Duration d) {
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
