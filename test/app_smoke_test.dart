import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_player/app.dart';
import 'package:liquid_glass_player/widgets/inline_video.dart';
import 'package:liquid_glass_player/widgets/glass_nav_bar.dart';
import 'package:liquid_glass_player/widgets/transitions.dart';
import 'package:liquid_glass_player/widgets/mini_player.dart';

/// End-to-end widget smoke test with the native media bridge mocked out.
///
/// This is what catches layout overflows and navigation regressions without a
/// phone: the whole app boots, scans a fake library, plays a track, and every
/// screen is opened once.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.worldis391/liquidmusic');
  final calls = <String>[];
  bool permitted = true;
  bool openResult = true;
  final urls = <Uri>[];
  bool playing = false;
  bool decodeFails = false;
  bool finished = false;
  final pages = <bool>[];
  final levels = <double>[];

  const songs = <Map<String, Object?>>[
    {
      'id': '1',
      'title': 'Alpha Bright',
      'artist': 'Nova',
      'album': 'First Light',
      'albumId': '10',
      'durationMs': 185000,
      'uri': 'content://media/external/audio/media/1',
      'artPath': '',
    },
    {
      'id': '2',
      'title': 'Beta Slow',
      'artist': 'Nova',
      'album': 'First Light',
      'albumId': '10',
      'durationMs': 214000,
      'uri': 'content://media/external/audio/media/2',
      'artPath': '',
    },
    {
      'id': '3',
      'title': 'Gamma Red',
      'artist': 'Halcyon',
      'album': 'Night Drive',
      'albumId': '11',
      'durationMs': 199000,
      'uri': 'content://media/external/audio/media/3',
      'artPath': '',
    },
  ];

  var selected = songs;
  final played = <String>[];
  setUp(() {
    selected = songs;
    played.clear();
    calls.clear();
    urls.clear();
    levels.clear();
    pages.clear();
    decodeFails = finished = false;
    permitted = openResult = true;
    playing = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'hasMediaPermission':
        case 'requestMediaPermission':
          return permitted;
        case 'setVolume':
          levels.add(call.arguments as double);
          return null;
        case 'openYouTube':
          pages.add((call.arguments as Map)['website'] == true);
          urls.add(Uri.parse((call.arguments as Map)['url'] as String));
          return openResult;
        case 'pause':
          playing = false;
          return null;
        case 'resume':
          playing = true;
          return null;
        case 'importAudioFiles':
          return selected;
        case 'scanSongs':
          return songs;
        case 'play':
          played.add((call.arguments as Map)['uri'] as String);
          if (decodeFails) {
            throw PlatformException(
                code: 'audio_play', message: 'Audio decoder failed');
          }
          playing = true;
          return true;
        case 'state':
          return <String, Object?>{
            'playing': playing,
            'positionMs': 42000,
            'durationMs': 185000,
            'completed': finished,
          };
        case 'eqInfo':
          return <String, Object?>{'available': false};
        default:
          return null;
      }
    });
  });

  const motion = MethodChannel('com.worldis391/motion');
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(motion, (call) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(motion, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> settle(WidgetTester tester, [int frames = 12]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> tapBack(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded).last);
    await settle(tester);
  }

  testWidgets(
      'Files starts selected audio in order, skips cancel and preserves active playback',
      (tester) async {
    await tester.pumpWidget(const LiquidPlayerApp());
    await settle(tester);
    Future<void> pick(List<Map<String, Object?>> tracks) async {
      selected = tracks;
      await tester.tap(find.text('Add music from device'));
      await settle(tester, 4);
    }

    await pick([]);
    expect(played, isEmpty);
    const uri = 'file:///Documents/ImportedAudio/Z%20%23%20tune.m4a';
    final track = {
      ...songs[0],
      'id': 'new-audio',
      'title': 'ZZZ tune',
      'uri': uri
    };
    await pick([track, songs[1]]);
    expect(played, [uri]);
    expect(playing, isTrue);
    expect(find.byType(MiniPlayer), findsOneWidget);
    finished = true;
    await tester.pump(const Duration(milliseconds: 300));
    finished = false;
    await settle(tester, 3);
    expect(played, [uri, songs[1]['uri']]);
    await pick([songs[2]]);
    expect(played, hasLength(2));
    await tester.tap(find.text('Play now'));
    await settle(tester, 4);
    expect(played.last, songs[2]['uri']);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester, 2);
  });

  testWidgets('boots, scans, plays and opens every screen', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const LiquidPlayerApp());
    await settle(tester);

    expect(find.text('Home'), findsNWidgets(2));
    expect(find.text('Alpha Bright'), findsOneWidget);
    expect(calls, contains('scanSongs'));
    await tester.tap(find.text('Add music from device'));
    await settle(tester);
    expect(calls, contains('importAudioFiles'));

    // Play the first track.
    await tester.tap(find.text('Alpha Bright').first);
    await settle(tester, 6);
    expect(calls, contains('play'));
    expect(find.byType(MiniPlayer), findsOneWidget);

    // Open Now Playing from the mini player.
    await tester.tap(find.byType(MiniPlayer));
    await settle(tester);
    expect(find.text('PLAYING FROM LIBRARY'), findsOneWidget);
    expect(find.text('Alpha Bright'), findsWidgets);

    // Lyrics: no network in tests, so the empty state must appear.
    await tester.tap(find.byIcon(Icons.lyrics_rounded));
    await settle(tester);
    expect(find.text('Lyrics'), findsWidgets);
    expect(find.textContaining('lyrics'), findsWidgets);
    await tapBack(tester);

    // Equalizer screen.
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await settle(tester);
    expect(find.text('Equalizer'), findsWidgets);
    expect(find.textContaining('equalizer'), findsWidgets);
    await tapBack(tester);

    // Queue screen. Section labels are rendered uppercase.
    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await settle(tester);
    expect(find.text('Queue'), findsWidgets);
    expect(find.text('UP NEXT'), findsOneWidget);
    expect(find.text('NOW PLAYING'), findsOneWidget);
    await tapBack(tester);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await settle(tester);
    await tester.tap(find.text('Library'));
    await settle(tester);
    expect(find.text('Refraction'), findsOneWidget);
    expect(find.text('190%'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -470));
    await settle(tester);
    expect(
        tester.widget<GlassNavBar>(find.byType(GlassNavBar)).compact, isTrue);
    await tester.tap(find.text('All settings'));
    await settle(tester);
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Crossfade'), findsOneWidget);
    expect(find.text('Session saved'), findsNothing);
    await tapBack(tester);
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await settle(tester);
    expect(find.text('Search YouTube'), findsWidgets);
    await tester.tap(find.text('Your playlists'));
    await settle(tester);
    expect(urls.last.path, '/feed/playlists');
    expect(calls, contains('pause'));

    // Tear the app down so no periodic timer survives the test.
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester, 4);
  });

  testWidgets('permission denied still allows links, playlists and search',
      (tester) async {
    permitted = false;
    await tester.pumpWidget(const LiquidPlayerApp());
    await settle(tester);
    expect(find.text('Music access needed'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await settle(tester);
    expect(calls, isNot(contains('scanSongs')));
    Future<void> submit(String query) async {
      await tester.enterText(find.byType(TextField), query);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
    }

    await submit('https://youtu.be/dQw4w9WgXcQ?list=PLabc&index=7&t=90');
    final player = tester.widget<InlineVideo>(find.byType(InlineVideo)).player;
    expect(urls, isEmpty);
    expect(Uri.parse(player.current!.uri).queryParameters,
        {'v': 'dQw4w9WgXcQ', 'list': 'PLabc', 'index': '7', 't': '90'});
    await tester.binding.handlePopRoute();
    await settle(tester);
    await submit('https://youtube.com.evil.invalid/watch?v=dQw4w9WgXcQ');
    expect(urls, isEmpty);
    expect(find.textContaining('Paste a YouTube'), findsOneWidget);
    if (const String.fromEnvironment('YOUTUBE_API_KEY') == '') {
      await submit('  qo‘shiq & pop  ');
      expect(urls.last.queryParameters, {'search_query': 'qo‘shiq & pop'});
    }
    openResult = false;
    await submit('youtube.com/playlist?list=PL123');
    expect(player.videoSource['list'], 'PL123');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.text('Play on the YouTube site'));
    await settle(tester);
    expect(find.textContaining('Could not open YouTube'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester, 4);
  });

  testWidgets(
      'indicator centers on all three destinations and cover stops on pause',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const LiquidPlayerApp());
    await settle(tester);
    for (final name in ['Home', 'YouTube', 'Library', 'Home']) {
      final tab = find.descendant(
          of: find.byType(GlassNavBar), matching: find.text(name));
      await tester.tap(tab);
      await settle(tester);
      expect(tester.getCenter(find.byKey(const ValueKey('nav-indicator'))).dx,
          closeTo(tester.getCenter(tab).dx, .5));
    }
    await tester.tap(find.text('Alpha Bright'));
    await settle(tester);
    final disc = find.descendant(
        of: find.byType(MiniPlayer), matching: find.byType(RotationTransition));
    double turns() => tester.widget<RotationTransition>(disc).turns.value;
    final before = turns();
    await tester.pump(const Duration(milliseconds: 900));
    expect(turns() - before, closeTo(.1, .001));
    await tester.tap(find.byType(PlayGlyph));
    await tester.pump();
    final paused = turns();
    await tester.pump(const Duration(seconds: 1));
    expect(turns(), paused);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester, 4);
  });

  testWidgets(
      'failure is visible, retry loads the file and a finished queue can restart',
      (tester) async {
    await tester.pumpWidget(const LiquidPlayerApp());
    await settle(tester);
    decodeFails = true;
    await tester.tap(find.text('Alpha Bright'));
    await settle(tester);
    expect(find.text('Audio decoder failed'), findsOneWidget);
    expect(find.textContaining('Playback failed'), findsOneWidget);
    decodeFails = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(playing, isTrue);
    expect(levels.first, closeTo(.85, .001));
    expect(find.textContaining('Playback failed'), findsNothing);
    await tester.tap(find.text('Gamma Red'));
    await settle(tester);
    finished = true;
    await settle(tester);
    finished = false;
    expect(calls, contains('stop'));
    final count = calls.where((c) => c == 'play').length;
    await tester.tap(find.byType(PlayGlyph));
    await settle(tester);
    expect(calls.where((c) => c == 'play').length, count + 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'Google pages use the signed-in browser and public links use the player',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const LiquidPlayerApp());
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('tab-1')));
    await settle(tester);
    for (final label in [
      'Sign in with Google',
      'Create Google account',
      'Your playlists'
    ]) {
      await tester.tap(find.text(label));
      await settle(tester);
    }
    expect(urls.map((u) => u.toString()), [
      'https://www.youtube.com/signin?next=%2Ffeed%2Fplaylists',
      'https://accounts.google.com/SignUp?continue=https%3A%2F%2Fwww.youtube.com%2F',
      'https://www.youtube.com/feed/playlists',
    ]);
    await tester.enterText(find.byType(TextField),
        'https://www.youtube.com/playlist?list=PL1234567&index=3');
    await settle(tester);
    await tester.tap(find.text('Play playlist'));
    await settle(tester);
    final player = tester.widget<InlineVideo>(find.byType(InlineVideo)).player;
    expect(player.videoSource['index'], 2);
    expect(player.videoSource['list'], 'PL1234567');
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.text('Play on the YouTube site'));
    await settle(tester);
    expect(pages, [true, true, true, true]);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
