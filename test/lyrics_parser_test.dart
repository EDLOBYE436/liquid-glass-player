import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_player/services/lyrics_service.dart';

void main() {
  group('parseLrc', () {
    test('reads minutes, seconds and centiseconds', () {
      final lyrics = parseLrc('[00:12.34]First line\n[01:02.5]Second line\n[02:03]Third line');
      expect(lyrics, isNotNull);
      expect(lyrics!.synced, isTrue);
      expect(lyrics.lines, hasLength(3));
      expect(lyrics.lines[0].time, const Duration(seconds: 12, milliseconds: 340));
      expect(lyrics.lines[1].time, const Duration(minutes: 1, seconds: 2, milliseconds: 500));
      expect(lyrics.lines[2].time, const Duration(minutes: 2, seconds: 3));
    });

    test('keeps metadata lines out of the body', () {
      final lyrics = parseLrc('[ar:Artist]\n[ti:Title]\n[00:01.00]Hello');
      expect(lyrics, isNotNull);
      expect(lyrics!.lines.single.text, 'Hello');
    });

    test('expands multiple timestamps on one line', () {
      final lyrics = parseLrc('[00:10.00][00:20.00]Chorus');
      expect(lyrics!.lines.map((l) => l.text), ['Chorus', 'Chorus']);
      expect(lyrics.lines[1].time, const Duration(seconds: 20));
    });

    test('merges two lines on the same timestamp into original + translation', () {
      final lyrics = parseLrc('[00:05.00]Hello\n[00:05.10]Salom\n[00:09.00]Bye');
      expect(lyrics!.hasTranslation, isTrue);
      expect(lyrics.lines, hasLength(2));
      expect(lyrics.lines.first.text, 'Hello');
      expect(lyrics.lines.first.translation, 'Salom');
    });

    test('sorts out-of-order timestamps', () {
      final lyrics = parseLrc('[00:20.00]Later\n[00:10.00]Earlier');
      expect(lyrics!.lines.map((l) => l.text), ['Earlier', 'Later']);
    });

    test('returns null when there is no timed text', () {
      expect(parseLrc('just words\nno timestamps'), isNull);
      expect(parseLrc(''), isNull);
    });
  });

  group('parsePlain', () {
    test('drops tag lines and empty rows', () {
      final lyrics = parsePlain('[ar:Artist]\n\nline one\nline two\n');
      expect(lyrics, isNotNull);
      expect(lyrics!.synced, isFalse);
      expect(lyrics.lines.map((l) => l.text), ['line one', 'line two']);
    });

    test('returns null for whitespace', () {
      expect(parsePlain('   \n\n'), isNull);
    });
  });

  group('Lyrics.indexAt', () {
    final lyrics = parseLrc('[00:01.00]a\n[00:05.00]b\n[00:09.00]c')!;

    test('is -1 before the first line', () {
      expect(lyrics.indexAt(Duration.zero), -1);
    });

    test('tracks the latest started line', () {
      expect(lyrics.indexAt(const Duration(seconds: 5)), 1);
      expect(lyrics.indexAt(const Duration(seconds: 8)), 1);
      expect(lyrics.indexAt(const Duration(seconds: 30)), 2);
    });
  });
}
