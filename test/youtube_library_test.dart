import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_player/app.dart';
import 'package:liquid_glass_player/widgets/inline_video.dart';
import 'package:liquid_glass_player/services/bridge.dart';
import 'package:liquid_glass_player/services/youtube_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? storage;
  bool allowSave = true;
  final launches = <Map>[];
  const video1 = 'https://youtu.be/M7lc1UVf-VE?si=omitted';
  const video2 = 'https://www.youtube.com/shorts/dQw4w9WgXcQ';
  const playlist =
      'https://music.youtube.com/watch?v=M7lc1UVf-VE&list=PLabc123&index=6&si=omitted';
  const canonical = 'https://www.youtube.com/playlist?list=PLabc123';

  setUp(() {
    storage = null;
    allowSave = true;
    launches.clear();
    messenger.setMockMethodCallHandler(kMusicChannel, (call) async {
      switch (call.method) {
        case 'readYouTubeLibrary':
          return storage;
        case 'writeYouTubeLibrary':
          if (!allowSave) return false;
          storage = call.arguments as String;
          return true;
        case 'openYouTube':
          launches.add(call.arguments as Map);
          return true;
        case 'hasMediaPermission':
          return true;
        case 'scanSongs':
          return [];
        case 'importAudioFiles':
          return [
            for (final id in ['B', 'A'])
              {
                'id': id,
                'uri': 'file:///Documents/$id.mp3',
                'title': 'Song $id',
                'durationMs': 60000
              }
          ];
        case 'play':
          return true;
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(
        const MethodChannel('com.worldis391/motion'), (call) async => null);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(kMusicChannel, null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('com.worldis391/motion'), null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  YouTubeLibrary store() => YouTubeLibrary(describe: (item) async => item);

  test(
      'deduplicates whole playlists, restores metadata, and validates persisted links',
      () async {
    final library = store();
    final item = SavedYouTube.parse(playlist, name: 'Road trip');
    expect(item.url.toString(), canonical);
    expect(await library.add(item), SaveResult.added);
    expect(
        await library.add(SavedYouTube.parse(canonical)), SaveResult.duplicate);
    expect(library.count, 1);
    expect(storage, isNot(contains('omitted')));
    expect(await library.update(item, newTitle: 'My mix'), isTrue);
    final data = jsonDecode(storage!)['items'] as List;
    data.add({'url': 'https://example.com/watch?v=M7lc1UVf-VE'});
    storage = jsonEncode(data);
    library.dispose();
    final fresh = store();
    await fresh.load();
    expect(fresh.playlists.single.title, 'My mix');
    expect(fresh.playlists.single.url.toString(), canonical);
    expect(fresh.videos, isEmpty);
    expect(await fresh.update(fresh.playlists.single), isTrue);
    expect(jsonDecode(storage!)['items'], isEmpty);
    fresh.dispose();
  });
  test(
      'video order survives relaunch and failed writes leave the last saved set intact',
      () async {
    final first = store();
    expect(await first.add(SavedYouTube.parse(video1)), SaveResult.added);
    expect(await first.add(SavedYouTube.parse(video2)), SaveResult.added);
    first.dispose();
    final fresh = store();
    await fresh.load();
    expect(fresh.videos.map((e) => e.video), ['M7lc1UVf-VE', 'dQw4w9WgXcQ']);
    expect(fresh.count, 1);
    allowSave = false;
    expect(await fresh.add(SavedYouTube.parse(playlist)), SaveResult.failed);
    expect(await fresh.update(fresh.videos.first), isFalse);
    expect(fresh.error, isNotNull);
    expect(fresh.videos, hasLength(2));
    expect(fresh.playlists, isEmpty);
    fresh.dispose();
  });
  test('screen-off preference survives restarts, updates and write errors',
      () async {
    final first = store();
    await first.load();
    expect(first.screenOff, isFalse);
    expect(await first.setScreenOff(true), isTrue);
    await first.add(SavedYouTube.parse(canonical));
    first.dispose();
    final next = store();
    await next.load();
    expect(next.screenOff, isTrue);
    expect(next.playlists.single.list, 'PLabc123');
    allowSave = false;
    expect(await next.setScreenOff(false), isFalse);
    expect(next.screenOff, isTrue);
    next.dispose();
  });

  test('unsupported and broken links never enter the store', () {
    for (final s in [
      'hello',
      'https://youtu.be/foo',
      'https://www.youtube.com/playlist?list=ab%26x',
      'https://youtube.com.example.org/watch?v=M7lc1UVf-VE'
    ]) {
      expect(() => SavedYouTube.parse(s), throwsFormatException);
    }
  });

  Future<void> wait(WidgetTester t, [int frames = 9]) async {
    for (var i = 0; i < frames; i++) {
      await t.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> tap(WidgetTester t, String name) async {
    await t.tap(find.text(name).first);
    await wait(t);
  }

  Future<void> boot(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const LiquidPlayerApp());
    await wait(t);
  }

  testWidgets(
      'save from YouTube, relaunch, and play the whole playlist from Library',
      (t) async {
    await boot(t);
    await tap(t, 'YouTube');
    await t.enterText(find.byType(TextField), playlist);
    await wait(t);
    await tap(t, 'Save playlist');
    expect(find.text('Playlist added.'), findsOneWidget);
    expect(storage, contains(canonical));
    expect(launches, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
    await wait(t, 3);
    await boot(t);
    await tap(t, 'Library');
    await tap(t, 'YouTube playlists');
    await tap(t, 'Play playlist');
    expect(launches, isEmpty);
    expect(t.widget<InlineVideo>(find.byType(InlineVideo)).player.current!.uri,
        canonical);
    await t.pumpWidget(const SizedBox.shrink());
    await wait(t, 2);
  });
  testWidgets(
      'Paste & add, Play all and starting at the second video pass an ordered queue',
      (t) async {
    String clipboard = video1;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      return null;
    });
    await boot(t);
    await tap(t, 'Library');
    await tap(t, 'YouTube playlists');
    await tap(t, 'Paste & add');
    expect(find.text('Added to Saved videos.'), findsOneWidget);
    clipboard = video2;
    await tap(t, 'Paste & add');
    await tap(t, 'Paste & add');
    expect(find.text('Already in your library.'), findsOneWidget);
    await tap(t, 'Play all');
    final player = t.widget<InlineVideo>(find.byType(InlineVideo)).player;
    expect(player.queue.map((e) => e.id), ['yt:M7lc1UVf-VE', 'yt:dQw4w9WgXcQ']);
    expect(player.index, 0);
    await t.binding.handlePopRoute();
    await wait(t);
    await t.tap(find.text('Play video').last);
    await wait(t);
    expect(player.index, 1);
    expect(player.current!.uri, contains('dQw4w9WgXcQ'));
    expect(launches, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
    await wait(t, 2);
  });

  testWidgets(
      'screen off requires user audio and never opens a hidden web page',
      (t) async {
    storage = jsonEncode({
      'screenOff': true,
      'items': [SavedYouTube.parse(playlist, name: 'Focus mix')]
    });
    await boot(t);
    await tap(t, 'Library');
    await tap(t, 'YouTube playlists');
    await tap(t, 'Focus mix');
    expect(find.textContaining('Choose your own audio'), findsOneWidget);
    expect(launches, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
    await wait(t, 2);
  });
  testWidgets(
      'Home opens a saved playlist in the shared player without a website',
      (t) async {
    storage = jsonEncode([SavedYouTube.parse(playlist, name: 'City sounds')]);
    await boot(t);
    await tap(t, 'City sounds');
    final player = t.widget<InlineVideo>(find.byType(InlineVideo)).player;
    expect(player.videoSource['list'], 'PLabc123');
    expect(find.byIcon(Icons.skip_next_rounded), findsWidgets);
    expect(launches, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
    await wait(t, 2);
  });

  testWidgets('link device audio to a list, save and start in picker order',
      (t) async {
    storage = jsonEncode({
      'screenOff': true,
      'items': [SavedYouTube.parse(playlist, name: 'City sounds')]
    });
    await boot(t);
    await tap(t, 'Library');
    await tap(t, 'YouTube playlists');
    await tap(t, 'City sounds');
    await tap(t, 'Add music from device');
    await tap(t, 'Save');
    expect(jsonDecode(storage!)['local']['PLabc123'],
        ['documents:B.mp3', 'documents:A.mp3']);
    expect(launches, isEmpty);
    expect(find.byType(InlineVideo), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
    await wait(t, 2);
  });

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(430, 932),
    const Size(844, 390)
  ]) {
    testWidgets('playlist view at $size', (t) async {
      storage = jsonEncode({
        'screenOff': true,
        'items': [
          SavedYouTube.parse(playlist,
              name:
                  'Study music for the evening 2026 long playlist name with extra text'),
          SavedYouTube.parse(video1, name: 'First track'),
          SavedYouTube.parse(video2, name: 'Second track')
        ]
      });
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(const LiquidPlayerApp());
      await wait(t);
      await tap(t, 'Library');
      await tap(t, 'YouTube playlists');
      await t.enterText(find.byType(TextField),
          'https://www.youtube.com/watch?v=M7lc1UVf-VE&list=PLabc123&index=6');
      await wait(t);
      t.view.viewInsets = FakeViewPadding(bottom: size.height * 0.36);
      await wait(t);
      t.view.viewInsets = FakeViewPadding.zero;
      await t.testTextInput.receiveAction(TextInputAction.done);
      await wait(t);
      expect(find.text('Already in your library.'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Screen off · Local files'), 115,
          scrollable: find.byType(Scrollable).first);
      await wait(t);
      await t.ensureVisible(find.text('Screen off · Local files').first);
      await wait(t);
      await tap(t, 'Screen off · Local files');
      expect(find.textContaining('Choose your own audio'), findsOneWidget);
      expect(launches, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
      await wait(t, 2);
    });
  }
}
