import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_player/app.dart';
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

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'hasMediaPermission':
        case 'requestMediaPermission':
          return true;
        case 'scanSongs':
          return songs;
        case 'play':
          return true;
        case 'state':
          return <String, Object?>{
            'playing': true,
            'positionMs': 42000,
            'durationMs': 185000,
            'completed': false,
          };
        case 'eqInfo':
          return <String, Object?>{'available': false};
        default:
          return null;
      }
    });
  });

  tearDown(() {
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

  testWidgets('boots, scans, plays and opens every screen', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const LiquidPlayerApp());
    await settle(tester);

    // Library is the landing tab and the fake scan reached it.
    expect(find.text('Library'), findsWidgets);
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('First Light'), findsWidgets);

    // Songs tab lists the scanned tracks.
    await tester.tap(find.byIcon(Icons.graphic_eq_rounded));
    await settle(tester);
    expect(find.text('Alpha Bright'), findsWidgets);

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

    // Close Now Playing, switch back to Library, then open Settings.
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.library_music_rounded));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await settle(tester);
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Crossfade'), findsOneWidget);
    await tapBack(tester);

    // Connect YouTube card.
    await tester.tap(find.text('Connect YouTube'));
    await settle(tester);
    expect(find.text('Continue with Google'), findsOneWidget);

    // Tear the app down so no periodic timer survives the test.
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester, 4);
  });
}
