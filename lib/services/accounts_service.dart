import 'package:flutter/foundation.dart';

/// Connection lifecycle for the YouTube Music account.
enum AccountPhase { disconnected, authorizing, connected }

/// A playlist that exists on the YouTube side of the account.
@immutable
class YouTubePlaylist {
  const YouTubePlaylist({
    required this.id,
    required this.title,
    required this.videoCount,
    this.selected = true,
  });

  final String id;
  final String title;
  final int videoCount;
  final bool selected;

  YouTubePlaylist copyWith({bool? selected}) => YouTubePlaylist(
        id: id,
        title: title,
        videoCount: videoCount,
        selected: selected ?? this.selected,
      );
}

/// YouTube account state.
///
/// This build ships the flow in **demo mode**: `signIn` does not contact
/// Google and the playlist list is fixed sample data. That is deliberate --
/// the app has no OAuth client id, no HTTP client wiring to Google and no way
/// to stream YouTube audio (which is DRM-protected anyway). The screen, the
/// import selection and the settings rows are real; only the backend is a
/// stub. Replace [signIn] and [refreshPlaylists] with `google_sign_in` +
/// YouTube Data API calls to make it live.
class AccountsService extends ChangeNotifier {
  AccountsService({this.demoMode = true, List<YouTubePlaylist>? playlists})
      : _playlists = playlists ?? _demoPlaylists;

  static const bool defaultDemoMode = true;

  static const List<YouTubePlaylist> _demoPlaylists = <YouTubePlaylist>[
    YouTubePlaylist(id: 'liked', title: 'Liked videos', videoCount: 128),
    YouTubePlaylist(id: 'chill', title: 'Chill Vibes', videoCount: 42),
    YouTubePlaylist(id: 'phonk', title: 'Phonk & Drift', videoCount: 67),
    YouTubePlaylist(id: 'workout', title: 'Workout', videoCount: 31),
  ];

  /// When true the UI shows the "demo" note and no request leaves the device.
  final bool demoMode;

  AccountPhase _phase = AccountPhase.disconnected;
  String? _channel;
  bool _autoSync = true;
  bool _imported = false;
  List<YouTubePlaylist> _playlists;

  AccountPhase get phase => _phase;
  bool get connected => _phase == AccountPhase.connected;
  bool get authorizing => _phase == AccountPhase.authorizing;
  String? get channel => _channel;
  bool get autoSync => _autoSync;
  bool get imported => _imported;
  List<YouTubePlaylist> get playlists =>
      List<YouTubePlaylist>.unmodifiable(_playlists);

  List<YouTubePlaylist> get selectedPlaylists =>
      _playlists.where((p) => p.selected).toList(growable: false);
  int get selectedCount => selectedPlaylists.length;

  /// Runs the (demo) OAuth handshake.
  Future<void> signIn() async {
    if (_phase != AccountPhase.disconnected) return;
    _phase = AccountPhase.authorizing;
    notifyListeners();

    // Stand-in for the browser round-trip. Kept long enough that the button
    // state is visible, short enough not to feel broken.
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    _phase = AccountPhase.connected;
    _channel = 'Your channel';
    _playlists = _demoPlaylists;
    notifyListeners();
  }

  void cancelSignIn() {
    if (_phase != AccountPhase.authorizing) return;
    _phase = AccountPhase.disconnected;
    notifyListeners();
  }

  void disconnect() {
    _phase = AccountPhase.disconnected;
    _channel = null;
    _imported = false;
    _playlists = _demoPlaylists;
    notifyListeners();
  }

  void togglePlaylist(String id) {
    _playlists = _playlists
        .map((p) => p.id == id ? p.copyWith(selected: !p.selected) : p)
        .toList(growable: false);
    notifyListeners();
  }

  set autoSync(bool value) {
    if (value == _autoSync) return;
    _autoSync = value;
    notifyListeners();
  }

  void markImported() {
    if (_imported) return;
    _imported = true;
    notifyListeners();
  }
}
