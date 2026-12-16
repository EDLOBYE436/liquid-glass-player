import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_player/services/accounts_service.dart';

void main() {
  test('shared videos keep playlist and time and drop share tokens', () {
    for (final url in [
      'https://music.youtube.com/watch?v=abcd-1_2345&list=PL12&index=3&t=1m2s&si=ignore',
      'youtu.be/abcd-1_2345?list=PL12&index=3#t=1m2s',
      'http://m.youtube.com/shorts/abcd-1_2345?list=PL12&index=3&start=1m2s',
      'https://www.youtube.com/live/abcd-1_2345?list=PL12&index=3&t=1m2s',
    ]) {
      expect(YouTubeLinks.parse(url).toString(),
          'https://www.youtube.com/watch?v=abcd-1_2345&list=PL12&index=3&t=1m2s');
    }
    expect(
        YouTubeLinks.parse('youtube.com/playlist?list=LL'), YouTubeLinks.liked);
  });

  test('links cannot substitute a different app, host or redirect', () {
    for (final url in [
      'https://youtube.com.fake.invalid/shorts/abcd-1_2345',
      'https://www.youtube.com@fake.invalid/watch?v=abcd-1_2345',
      'https://youtube.com:444/playlist?list=LL',
      'https://www.youtube.com/redirect?q=https://example.org',
      'https://www.youtube.com/watch?v=missing',
      'https://youtu.be/abc%26def1234',
      'https://www.youtube.com/playlist?list=bad%2Fpath',
      'javascript:alert(1)',
      'file:///etc/hosts',
    ]) {
      expect(() => YouTubeLinks.parse(url), throwsFormatException, reason: url);
    }
  });

  test('query history is bounded, unique and clearable', () {
    final accounts = AccountsService();
    addTearDown(accounts.dispose);
    for (var i = 0; i < 20; i++) {
      accounts.rememberSearch('Song $i');
    }
    accounts.rememberSearch(' song 18 ');
    expect(accounts.recentSearches.length, 8);
    expect(accounts.recentSearches.take(2), ['song 18', 'Song 19']);
    expect(YouTubeLinks.parse('qo‘shiq & pop'), isNull);
    expect(YouTubeLinks.search('琴 & r+b').queryParameters,
        {'search_query': '琴 & r+b'});
    accounts.clearSearches();
    expect(accounts.recentSearches, isEmpty);
  });
}
