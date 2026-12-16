import AVFoundation
import Flutter
import XCTest
import WebKit
@testable import Runner

final class RunnerTests: XCTestCase {
  @MainActor
  private func invoke(_ bridge: MusicBridge, _ method: String, _ args: Any? = nil) -> Any? {
    var response: Any?
    bridge.handle(FlutterMethodCall(methodName: method, arguments: args)) { value in
      response = value
    }
    return response
  }

  @MainActor
  private func snapshot(_ bridge: MusicBridge) throws -> [String: Any] {
    try XCTUnwrap(invoke(bridge, "state") as? [String: Any])
  }

  private func writeTone(to url: URL) throws {
    let rate = 44100.0
    let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
    let file = try AVAudioFile(forWriting: url, settings: format.settings)
    let count = 44100 * 4
    let pcm = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)))
    pcm.frameLength = AVAudioFrameCount(count)
    let channels = try XCTUnwrap(pcm.floatChannelData)
    for i in 0..<count {
      let sample = Float(0.02 * sin(2.0 * .pi * 440 * Double(i) / rate))
      channels[0][i] = sample
      channels[1][i] = sample
    }
    try file.write(from: pcm)
  }

  @MainActor
  func testLocalFileStartsPausesResumesAndSeeks() async throws {
    let bridge = MusicBridge()
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("qo‘shiq 01 #.wav")
    try writeTone(to: url)
    defer {
      _ = invoke(bridge, "stop")
      try? FileManager.default.removeItem(at: url)
    }
    let response = invoke(bridge, "play", ["uri": url.absoluteString])
    XCTAssertEqual(response as? Bool, true, (response as? FlutterError)?.message ?? "Could not play")
    try await Task.sleep(nanoseconds: 700_000_000)
    let first = try snapshot(bridge)
    XCTAssertEqual(first["output"] as? String, "direct")
    XCTAssertEqual(first["playing"] as? Bool, true)
    XCTAssertGreaterThan(try XCTUnwrap(first["positionMs"] as? Int), 50)
    _ = invoke(bridge, "pause")
    XCTAssertEqual(try snapshot(bridge)["playing"] as? Bool, false)
    _ = invoke(bridge, "seek", 1200)
    XCTAssertEqual(try XCTUnwrap(try snapshot(bridge)["positionMs"] as? Int), 1200, accuracy: 20)
    XCTAssertEqual(invoke(bridge, "resume") as? Bool, true)
    try await Task.sleep(nanoseconds: 450_000_000)
    XCTAssertGreaterThan(try XCTUnwrap(try snapshot(bridge)["positionMs"] as? Int), 1250)
    _ = invoke(bridge, "setEq", ["enabled": true, "levels": [200,0,0,0,0,0,0,0,0,0]])
    try await Task.sleep(nanoseconds: 500_000_000)
    let eq = try snapshot(bridge)
    XCTAssertEqual(eq["playing"] as? Bool, true)
    XCTAssertEqual(eq["output"] as? String, "eq")
    XCTAssertGreaterThan(try XCTUnwrap(eq["positionMs"] as? Int), 1650)
    _ = invoke(bridge, "seek", 3700)
    try await Task.sleep(nanoseconds: 1_200_000_000)
    XCTAssertEqual(try snapshot(bridge)["completed"] as? Bool, true)
    XCTAssertEqual(try snapshot(bridge)["completed"] as? Bool, false)
  }

  @MainActor
  func testUnavailableFileReportsAnError() async throws {
    let bridge = MusicBridge()
    let error = invoke(bridge, "play", ["uri": "file:///not-an-audio-file.wav"]) as? FlutterError
    XCTAssertEqual(error?.code, "audio_play")
    XCTAssertEqual(try snapshot(bridge)["playing"] as? Bool, false)
  }

  @MainActor
  func testLibrarySurvivesAnotherBridgeAndLoadsAQueue() throws {
    let defaults = UserDefaults.standard
    let key = "liquid.youtube.library.v1"
    let before = defaults.string(forKey: key)
    defer { defaults.set(before, forKey: key) }
    let raw = #"[{"url":"https://www.youtube.com/playlist?list=PLabc","title":"My songs"}]"#
    XCTAssertEqual(invoke(MusicBridge(), "writeYouTubeLibrary", raw) as? Bool, true)
    XCTAssertEqual(invoke(MusicBridge(), "readYouTubeLibrary") as? String, raw)
    let url = try XCTUnwrap(YouTubeDestination.validate("https://www.youtube.com/watch?v=M7lc1UVf-VE"))
    let queue = ["dQw4w9WgXcQ","M7lc1UVf-VE"]
    let media = try XCTUnwrap(YouTubeMedia(url, queue: queue))
    let html = try media.document(origin: "https://test.local")
    XCTAssertTrue(html.contains("target.loadPlaylist(own,index,0)"))
    XCTAssertTrue(html.contains("player.playVideoAt(i)"))
    XCTAssertTrue(html.contains(queue[0]))
    XCTAssertFalse(html.contains("__PLAYER_OPTIONS__"))
    XCTAssertNil(YouTubeMedia(url, queue: ["</script>",queue[1]]))
    XCTAssertNil(YouTubeMedia(url, queue: [queue[0]]))
  }

  func testScreenOffPreservesPlaylistAndPlaybackPosition() throws {
    let url = try XCTUnwrap(URL(string: "https://www.youtube.com/playlist?list=PLexample"))
    let media = try XCTUnwrap(YouTubeMedia(url))
    let request = try XCTUnwrap(URL(string: "liquid-player://screen-off?v=M7lc1UVf-VE&index=4&t=83&list=PLother"))
    let link = try XCTUnwrap(media.continuationURL(request))
    XCTAssertEqual(link.absoluteString,"https://www.youtube.com/watch?v=M7lc1UVf-VE&list=PLexample&index=4&t=83")
    XCTAssertNotNil(YouTubeDestination.validate(link.absoluteString))
    XCTAssertNil(media.continuationURL(try XCTUnwrap(URL(string: "liquid-player://screen-off?v=bad"))))
  }

  @MainActor
  func testInAppListeningHasBackgroundAudioAndSystemControls() throws {
    let config = YouTubePlayerController.listeningConfiguration()
    XCTAssertTrue(config.allowsPictureInPictureMediaPlayback)
    XCTAssertTrue(config.allowsAirPlayForMediaPlayback)
    XCTAssertTrue(config.allowsInlineMediaPlayback)
    XCTAssertTrue(config.userContentController.userScripts.isEmpty)
    let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
    XCTAssertTrue(modes?.contains("audio") == true)
    try YouTubePlayerController.activateListeningAudio()
    let audio = AVAudioSession.sharedInstance()
    defer { try? audio.setActive(false, options: .notifyOthersOnDeactivation) }
    XCTAssertEqual(audio.category, .playback)
    XCTAssertEqual(audio.mode, .moviePlayback)
  }

  func testPlayerAndAccountDestinations() throws {
    let url = try XCTUnwrap(YouTubeDestination.validate(
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLabc&index=4&t=1m25s"))
    let media = try XCTUnwrap(YouTubeMedia(url))
    XCTAssertEqual(media.index, 3)
    XCTAssertEqual(media.seconds, 85)
    XCTAssertEqual(media.playlist, "PLabc")
    XCTAssertTrue(try media.document(origin: "https://test.local").contains("target.loadPlaylist"))
    XCTAssertNil(YouTubeDestination.validate("https://accounts.google.com/SignUp?continue=https://example.com"))
    XCTAssertNotNil(YouTubeDestination.validate("https://www.youtube.com/signin?next=%2Ffeed%2Fplaylists"))
    XCTAssertNotNil(YouTubeDestination.validate("https://accounts.google.com/SignUp?continue=https%3A%2F%2Fwww.youtube.com%2F"))
  }
}
