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
  func testLibrarySurvivesAnotherBridge() throws {
    let defaults = UserDefaults.standard
    let key = "liquid.youtube.library.v1"
    let before = defaults.string(forKey: key)
    defer { defaults.set(before, forKey: key) }
    let raw = #"[{"url":"https://www.youtube.com/playlist?list=PLabc","title":"My songs"}]"#
    XCTAssertEqual(invoke(MusicBridge(), "writeYouTubeLibrary", raw) as? Bool, true)
    XCTAssertEqual(invoke(MusicBridge(), "readYouTubeLibrary") as? String, raw)
  }

  func testHomeDocumentDeliversPlaylistIndexAndTimeWithoutMarkupInjection() throws {
    let html = try InlineVideo.document(["video": "M7lc1UVf-VE", "list": "PLabc",
                                         "index": 3, "start": 85, "extra": "</script><script>bad()"])
    XCTAssertTrue(html.contains("M7lc1UVf-VE"))
    XCTAssertTrue(html.contains("PLabc"))
    XCTAssertTrue(html.contains("getPlaylist()"))
    XCTAssertTrue(html.contains("loadVideoById"))
    XCTAssertFalse(html.contains("<script>bad()"))
  }

  @MainActor
  func testLocalAudioSupportsLockedPlayback() throws {
    let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
    XCTAssertTrue(modes?.contains("audio") == true)
    let bridge = MusicBridge()
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
    try writeTone(to: url)
    defer {
      _ = invoke(bridge, "stop")
      try? FileManager.default.removeItem(at: url)
    }
    XCTAssertEqual(invoke(bridge, "play", ["uri":url.absoluteString]) as? Bool, true)
    XCTAssertEqual(AVAudioSession.sharedInstance().category, .playback)
  }

  func testPlayerAndAccountDestinations() throws {
    XCTAssertNotNil(YouTubeDestination.validate(
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLabc&index=4&t=1m25s"))
    XCTAssertNil(YouTubeDestination.validate("https://www.youtube.com.invalid/watch?v=M7lc1UVf-VE"))
    XCTAssertNil(YouTubeDestination.validate("https://accounts.google.com/SignUp?continue=https://example.com"))
    XCTAssertNotNil(YouTubeDestination.validate("https://www.youtube.com/signin?next=%2Ffeed%2Fplaylists"))
    XCTAssertNotNil(YouTubeDestination.validate("https://accounts.google.com/SignUp?continue=https%3A%2F%2Fwww.youtube.com%2F"))
  }

  @MainActor
  func testNativeQueueAdvancesWithoutFlutterPolling() async throws {
    let bridge = MusicBridge()
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
    try writeTone(to: url)
    defer {
      _ = invoke(bridge, "stop")
      try? FileManager.default.removeItem(at: url)
    }
    let rows: [[String: Any]] = [41, 42].map { ["uri": url.absoluteString, "key": $0] }
    let plan: [String: Any] = ["rows": rows, "key": 41]
    let args: [String: Any] = ["uri": url.absoluteString, "plan": plan]
    XCTAssertEqual(invoke(bridge, "play", args) as? Bool, true)
    _ = invoke(bridge, "seek", 3650)
    try await Task.sleep(nanoseconds: 1_600_000_000)
    let second = try snapshot(bridge)
    XCTAssertEqual(second["slot"] as? Int, 42)
    XCTAssertEqual(second["playing"] as? Bool, true)
    XCTAssertEqual(second["completed"] as? Bool, false)
    _ = invoke(bridge, "queuePlan", ["rows": rows, "repeat": "one"])
    _ = invoke(bridge, "setEq", ["enabled": true, "levels": [200,0,0,0,0,0,0,0,0,0]])
    _ = invoke(bridge, "seek", 3600)
    try await Task.sleep(nanoseconds: 1_500_000_000)
    let repeated = try snapshot(bridge)
    XCTAssertEqual(repeated["slot"] as? Int, 42)
    XCTAssertEqual(repeated["playing"] as? Bool, true)
    XCTAssertEqual(repeated["completed"] as? Bool, false)
  }

  @MainActor
  func testQueueSkipsMissingLocalFilesAndStopsAfterOnePass() async throws {
    let bridge = MusicBridge()
    let folder = FileManager.default.temporaryDirectory
    let url = folder.appendingPathComponent(UUID().uuidString + ".wav")
    let missing = folder.appendingPathComponent(UUID().uuidString + ".wav")
    try writeTone(to: url)
    defer {
      _ = invoke(bridge, "stop")
      try? FileManager.default.removeItem(at: url)
    }
    let rows: [[String: Any]] = [
      ["key": 1, "uri": url.absoluteString],
      ["key": 2, "uri": missing.absoluteString],
      ["key": 3, "uri": url.absoluteString]
    ]
    let plan: [String: Any] = ["rows":rows, "key":1]
    let args: [String: Any] = ["uri":url.absoluteString, "plan":plan]
    XCTAssertEqual(invoke(bridge,"play",args) as? Bool,true)
    _ = invoke(bridge,"seek",3650)
    try await Task.sleep(nanoseconds: 1_600_000_000)
    let third = try snapshot(bridge)
    XCTAssertEqual(third["slot"] as? Int,3)
    XCTAssertEqual(third["playing"] as? Bool,true)
    XCTAssertNil(third["error"])
    let gone: [[String: Any]] = [1,2,3].map { ["key":$0,"uri":missing.absoluteString] }
    _ = invoke(bridge,"queuePlan",["rows":gone, "repeat":"all"])
    _ = invoke(bridge,"seek",3650)
    try await Task.sleep(nanoseconds: 1_600_000_000)
    let stopped = try snapshot(bridge)
    XCTAssertEqual(stopped["playing"] as? Bool,false)
    XCTAssertNotNil(stopped["error"])
  }

  func testHomePlayerUsesBundledDocument() throws {
    let html = try InlineVideo.document(["list": "PLtest"])
    XCTAssertTrue(html.contains("window.transport"))
    XCTAssertTrue(html.contains("PLtest"))
    XCTAssertFalse(html.contains("__SOURCE__"))
  }
}
