import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_player/models/track.dart';
import 'package:liquid_glass_player/services/bridge.dart';
import 'package:liquid_glass_player/services/player_service.dart';
import 'package:liquid_glass_player/services/youtube_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('com.worldis391/inline/20');
  final video = Track.youtube(Uri.parse(
      'https://www.youtube.com/watch?v=M7lc1UVf-VE&list=PL123&index=2&t=1m5s'));
  const local = Track(
      id: 'local',
      title: 'From Files',
      artist: 'Artist',
      album: 'Test',
      uri: 'file:///old/Documents/Music/A.mp3',
      durationMs: 60000,
      albumId: '3');
  late PlayerService player;
  late Map<String, Object?> state;
  late Map<String, Object?> native;
  late List<MethodCall> calls;
  setUp(() {
    calls = [];
    state = {
      'playing': true,
      'durationMs': 200000,
      'positionMs': 2200,
      'index': 1,
      'catalog': ['jNQXAC9IVRw', 'M7lc1UVf-VE', 'dQw4w9WgXcQ'],
      'names': {
        'M7lc1UVf-VE': ['Second song', 'Channel']
      }
    };
    native = {'playing': true};
    player = PlayerService();
    messenger.setMockMethodCallHandler(kMusicChannel, (call) async {
      calls.add(call);
      if (call.method == 'state') return native;
      if (call.method == 'play') return true;
      return null;
    });
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'state') return state;
      return {};
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(kMusicChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  Future<void> tick(WidgetTester t) =>
      t.pump(const Duration(milliseconds: 300));

  testWidgets(
      'one queue expands at the selected index, controls and advances exactly once',
      (t) async {
    await player.playTracks([local, video, local], startIndex: 1);
    expect(player.videoSource, containsPair('start', 65));
    expect(player.videoSource, containsPair('index', 1));
    final key = player.queueKeys[1];
    player.attachVideo(20, player.videoSerial);
    await tick(t);
    expect(player.queue.length, 5);
    expect(player.queueKeys[2], key);
    expect(player.index, 2);
    expect(player.current!.title, 'Second song');
    expect(player.isPlaying, isTrue);
    expect(player.duration.inSeconds, 200);
    await player.pause();
    await player.toggle();
    await player.seekFraction(.25);
    expect(calls.map((e) => e.method),
        containsAllInOrder(['pause', 'play', 'seek']));
    expect(calls.last.arguments, 50);
    state = {'completed': true};
    await tick(t);
    await tick(t);
    expect(player.index, 3);
    expect(player.current!.id, 'yt:dQw4w9WgXcQ');
    player.attachVideo(20, player.videoSerial);
    await tick(t);
    expect(player.current, local);
    expect(
        calls.where((e) => e.method == 'play' && e.arguments is Map).length, 1);
    player.dispose();
  });

  testWidgets(
      'repeat, shuffle, duplicate reorder and errors work on online slots',
      (t) async {
    await player.playTracks([video]);
    player.attachVideo(20, player.videoSerial);
    await tick(t);
    final key = player.queueKeys[player.index];
    player.enqueue(player.current!);
    player.reorder(1, 3);
    expect(player.index, 3);
    expect(player.queueKeys[3], key);
    player.cycleRepeat();
    player.cycleRepeat();
    state = {'completed': true};
    await tick(t);
    expect(player.index, 3);
    player.cycleRepeat();
    player.toggleShuffle();
    await player.next();
    expect(player.index, isNot(3));
    player.attachVideo(20, player.videoSerial);
    state = {'error': 'YouTube 101'};
    await tick(t);
    expect(player.error, 'YouTube 101');
    expect(player.isPlaying, isFalse);
    player.dispose();
  });

  testWidgets(
      'iOS native progress and handoff update mixed queue without a second play',
      (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await player.playTracks([local, local, video]);
    final args = calls.singleWhere((c) => c.method == 'play').arguments as Map;
    expect(args['plan']['rows'].length, 3);
    final keys = player.queueKeys;
    native = {
      'slot': keys[1],
      'playing': true,
      'durationMs': 60000,
      'positionMs': 201
    };
    await tick(t);
    expect(player.index, 1);
    expect(calls.where((c) => c.method == 'play').length, 1);
    player.cycleRepeat();
    expect(calls.last.method, 'queuePlan');
    expect(calls.last.arguments['repeat'], 'all');
    native = {'handoff': keys[2]};
    await tick(t);
    expect(player.current, video);
    expect(player.online, true);
    player.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  test(
      'screen-off selection keeps order across a moved iOS container and removes stale links',
      () async {
    String? data;
    messenger.setMockMethodCallHandler(kMusicChannel, (call) async {
      if (call.method == 'readYouTubeLibrary') return data;
      if (call.method == 'writeYouTubeLibrary') {
        data = call.arguments as String;
        return true;
      }
      return null;
    });
    final item = SavedYouTube.parse(video.uri);
    final library = YouTubeLibrary(describe: (e) async => e);
    await library.add(item);
    await library.linkFiles(item, ['other', local.localKey]);
    final restored = YouTubeLibrary();
    await restored.load();
    final moved = Track.fromMap(
        {'id': 'moved', 'uri': 'file:///new/Documents/Music/A.mp3'});
    final other = Track.fromMap({'id': 'other', 'uri': 'content://other'});
    expect(restored.screenOff, true);
    expect(restored.linked(item.list, [moved, other]), [other, moved]);
    await restored.update(item);
    expect(jsonDecode(data!)['local'], isEmpty);
    player.dispose();
    restored.dispose();
    library.dispose();
  });

  testWidgets(
      'unavailable videos skip once per slot, including with repeat all',
      (t) async {
    final skips = <String>[];
    player.reportSkip = skips.add;
    await player.playTracks([video]);
    player.attachVideo(20, player.videoSerial);
    await tick(t);
    player.cycleRepeat();
    state = {'error': 'YouTube 5', 'errorCode': 5};
    for (final expected in [2, 0]) {
      await tick(t);
      expect(player.index, expected);
      player.attachVideo(20, player.videoSerial);
    }
    await tick(t);
    expect(skips.length, 2);
    expect(player.isPlaying, isFalse);
    expect(player.error, 'YouTube 5');
    await tick(t);
    expect(skips.length, 2);
    player.dispose();
  });
}
