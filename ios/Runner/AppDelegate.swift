import AVFoundation
import CoreMotion
import Flutter
import UIKit
import SafariServices
import WebKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let musicBridge = MusicBridge()
  private let motionBridge = MotionBridge()

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    musicBridge.register(messenger: messenger)
    motionBridge.register(messenger: messenger)
  }
}

// MARK: - Motion

/// Streams the device tilt (gravity vector) so the Dart side can offset
/// background blobs and glass highlights without a pub plugin.
final class MotionBridge: NSObject, FlutterStreamHandler {
  private let manager = CMMotionManager()
  private var sink: FlutterEventSink?

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterEventChannel(name: "com.worldis391/motion", binaryMessenger: messenger)
    channel.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    guard manager.isDeviceMotionAvailable else {
      events(["x": 0.0, "y": 0.0])
      return nil
    }
    manager.deviceMotionUpdateInterval = 1.0 / 30.0
    manager.startDeviceMotionUpdates(to: OperationQueue.main) { [weak self] motion, _ in
      guard let motion = motion else { return }
      let x = max(-1.0, min(1.0, motion.gravity.x * 2.2))
      let y = max(-1.0, min(1.0, motion.gravity.y * 2.2))
      self?.sink?(["x": x, "y": y])
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    manager.stopDeviceMotionUpdates()
    sink = nil
    return nil
  }
}

// MARK: - Music bridge

/// Native side of `com.worldis391/liquidmusic`.
///
/// Library: every audio file inside the app's Documents folder (including
/// `ImportedAudio`), so files dropped through the Files app are picked up
/// without any Apple Music permission.
///
/// AVAudioPlayer handles normal files. Non-flat EQ uses a private audio graph.
final class MusicBridge: NSObject, UIDocumentPickerDelegate, AVAudioPlayerDelegate {
  private let channelName = "com.worldis391/liquidmusic"
  private let scanQueue = DispatchQueue(label: "com.worldis391.liquidmusic.scan", qos: .userInitiated)
  private var direct: AVAudioPlayer?
  private var currentURL: URL?
  private var generation: UInt = 0
  private var failure: String?
  private var usingGraph: Bool { audioFile != nil }
  private var needsEQ: Bool { eqEnabled && eqGains.contains { abs($0) > 0.01 } }

  private let engine = AVAudioEngine()
  private let playerNode = AVAudioPlayerNode()
  private let equalizer = AVAudioUnitEQ(numberOfBands: 10)

  private var audioFile: AVAudioFile?
  private var durationSeconds: Double = 0
  private var baseSeconds: Double = 0
  private var playing = false
  private var completedFlag = false
  private var volume: Float = 1
  private var eqEnabled = true
  private var eqGains: [Float] = Array(repeating: 0, count: 10)
  private var engineConfigured = false

  private var pendingImportResult: FlutterResult?

  private static let bandFrequencies: [Float] = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
  private static let audioExtensions: Set<String> = [
    "mp3", "m4a", "aac", "wav", "aif", "aiff", "flac", "alac", "caf", "opus", "ogg",
  ]

  // MARK: Channel

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "hasMediaPermission":
      result(true)
    case "requestMediaPermission":
      result(true)
    case "openSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(true)
    case "scanSongs":
      scanSongs(result)
    case "importAudioFiles":
      importAudioFiles(result)
    case "readYouTubeLibrary":
      result(UserDefaults.standard.string(forKey: "liquid.youtube.library.v1"))
    case "writeYouTubeLibrary":
      guard let data = call.arguments as? String, data.utf8.count <= 2_000_000 else {
        result(FlutterError(code: "save_library", message: "Cannot save this playlist library.", details: nil))
        return
      }
      UserDefaults.standard.set(data, forKey: "liquid.youtube.library.v1")
      result(true)
    case "openYouTube":
      let args = call.arguments as? [String: Any]
      guard let raw = args?["url"] as? String, let url = YouTubeDestination.validate(raw),
            let host = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
              .flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController,
            host.presentedViewController == nil else {
        result(false)
        return
      }
      let listening = args?["listening"] as? Bool == true
      let screen: UIViewController
      if let media = YouTubeMedia(url, queue: args?["queue"] as? [String] ?? []), media.playlist != "LL", media.playlist != "WL",
         args?["website"] as? Bool != true {
        let player = YouTubePlayerController(url: url, media: media, listening: listening)
        let nav = UINavigationController(rootViewController: player)
        nav.overrideUserInterfaceStyle = .dark
        nav.navigationBar.tintColor = .white
        nav.modalPresentationStyle = .fullScreen
        screen = nav
      } else {
        screen = YouTubeDestination.browser(for: url)
      }
      pause()
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      host.present(screen, animated: true)
      result(true)
    case "play":
      let args = call.arguments as? [String: Any]
      do {
        try play(uri: args?["uri"] as? String)
        result(true)
      } catch {
        teardownPlayer()
        result(playerError("play", error))
      }
    case "pause":
      pause()
      result(nil)
    case "resume":
      do {
        try resume()
        result(true)
      } catch {
        playing = false
        result(playerError("resume", error))
      }
    case "stop":
      teardownPlayer()
      result(nil)
    case "seek":
      let ms = (call.arguments as? NSNumber)?.intValue ?? 0
      seek(toMilliseconds: ms)
      result(nil)
    case "state":
      result(stateMap())
    case "setVolume":
      let value = Float((call.arguments as? NSNumber)?.doubleValue ?? 1)
      volume = max(0, min(1, value))
      if engineConfigured { playerNode.volume = volume }
      direct?.volume = volume
      result(nil)
    case "eqInfo":
      result(equalizerInfo())
    case "setEq":
      let args = call.arguments as? [String: Any]
      eqEnabled = args?["enabled"] as? Bool ?? true
      if let levels = (args?["millibels"] as? [Int]) ?? (args?["levels"] as? [Int]) {
        for (index, value) in levels.enumerated() where index < eqGains.count {
          eqGains[index] = Float(value) / 100.0
        }
      }
      if needsEQ && !usingGraph, let url = currentURL, !completedFlag {
        let time = positionSeconds()
        let wasPlaying = playing
        do {
          try start(url, at: time, autoplay: wasPlaying)
        } catch {
          failure = playerError("equalizer", error).message
          playing = false
        }
      } else if usingGraph {
        applyEqualizer()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Engine

  private func prepareEngine() {
    guard !engineConfigured else { return }
    engineConfigured = true
    engine.attach(playerNode)
    engine.attach(equalizer)
    for (index, frequency) in Self.bandFrequencies.enumerated() {
      let band = equalizer.bands[index]
      band.filterType = .parametric
      band.frequency = frequency
      band.bandwidth = 1.0
      band.gain = 0
      band.bypass = false
    }
  }

  private func activate() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playback, mode: .default)
    try session.setActive(true)
  }

  private func applyEqualizer() {
    for (index, band) in equalizer.bands.enumerated() where index < eqGains.count {
      band.gain = max(-24, min(24, eqGains[index]))
      band.bypass = !eqEnabled
    }
  }

  private func equalizerInfo() -> [String: Any] {
    let bands: [[String: Any]] = Self.bandFrequencies.enumerated().map { index, frequency in
      [
        "index": index,
        "frequencyHz": frequency,
        "minMillibels": -2400,
        "maxMillibels": 2400,
      ]
    }
    return ["available": true, "bands": bands]
  }

  // MARK: Files import

  private func importAudioFiles(_ result: @escaping FlutterResult) {
    guard pendingImportResult == nil else {
      result(FlutterError(code: "import_busy", message: "Files is already open.", details: nil))
      return
    }
    guard let controller = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap({ $0.windows })
      .first(where: { $0.isKeyWindow })?.rootViewController else {
      result(FlutterError(code: "files_unavailable", message: "Cannot present Files right now.", details: nil))
      return
    }

    pendingImportResult = result
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.audio], asCopy: true)
    picker.allowsMultipleSelection = true
    picker.delegate = self
    controller.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let result = pendingImportResult
    pendingImportResult = nil
    guard !urls.isEmpty else {
      result?([])
      return
    }

    scanQueue.async { [weak self] in
      guard let self = self else { return }
      let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ImportedAudio", isDirectory: true)
      try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      var tracks: [[String: Any]] = []

      var importError: NSError?
      for source in urls {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let destination = directory.appendingPathComponent(source.lastPathComponent)
        do {
          if source.standardizedFileURL != destination.standardizedFileURL {
            let staging = directory.appendingPathComponent("." + UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: staging) }
            try FileManager.default.copyItem(at: source, to: staging)
            if FileManager.default.fileExists(atPath: destination.path) {
              _ = try FileManager.default.replaceItemAt(destination, withItemAt: staging)
            } else {
              try FileManager.default.moveItem(at: staging, to: destination)
            }
          }
          tracks.append(self.track(for: destination))
        } catch {
          importError = error as NSError
        }
      }

      DispatchQueue.main.async {
        if tracks.isEmpty, let error = importError {
          result?(FlutterError(code: "file_copy", message: "Files: " + error.localizedDescription,
                               details: error.code))
          return
        }
        result?(tracks)
      }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let result = pendingImportResult
    pendingImportResult = nil
    result?([])
  }

  // MARK: Library scan

  private func scanSongs(_ result: @escaping FlutterResult) {
    scanQueue.async { [weak self] in
      guard let self = self else { return }
      let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      var songs: [[String: Any]] = []

      if let enumerator = FileManager.default.enumerator(
        at: documents,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles]
      ) {
        for case let url as URL in enumerator where Self.isAudio(url) {
          if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            songs.append(self.track(for: url))
          }
        }
      }

      DispatchQueue.main.async {
        result(songs)
      }
    }
  }

  private static func isAudio(_ url: URL) -> Bool {
    audioExtensions.contains(url.pathExtension.lowercased())
  }

  private func track(for url: URL) -> [String: Any] {
    let asset = AVURLAsset(url: url)
    let seconds = CMTimeGetSeconds(asset.duration)
    let duration = seconds.isFinite && seconds > 0 ? seconds : 0

    let title = metadata(asset, key: .commonKeyTitle).isEmpty
      ? url.deletingPathExtension().lastPathComponent
      : metadata(asset, key: .commonKeyTitle)
    let artist = metadata(asset, key: .commonKeyArtist).isEmpty
      ? "Unknown artist" : metadata(asset, key: .commonKeyArtist)
    let album = metadata(asset, key: .commonKeyAlbumName).isEmpty
      ? "Files" : metadata(asset, key: .commonKeyAlbumName)

    return [
      "id": "file:\(url.path)",
      "title": title,
      "artist": artist,
      "album": album,
      "albumId": "files:\(album)|\(artist)",
      "durationMs": Int((duration * 1000).rounded()),
      "uri": url.absoluteString,
      "artPath": artworkPath(asset: asset, url: url),
    ]
  }

  private func metadata(_ asset: AVAsset, key: AVMetadataKey) -> String {
    for item in asset.commonMetadata where item.commonKey == key {
      if let text = item.stringValue, !text.trimmingCharacters(in: .whitespaces).isEmpty {
        return text
      }
    }
    return ""
  }

  private func artworkDirectory() -> URL {
    let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    let directory = base.appendingPathComponent("albumart", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func artworkPath(asset: AVAsset, url: URL) -> String {
    let key = url.path.replacingOccurrences(of: "/", with: "_")
    let file = artworkDirectory().appendingPathComponent("\(key).jpg")
    if FileManager.default.fileExists(atPath: file.path) {
      return file.path
    }
    for item in asset.commonMetadata where item.commonKey == .commonKeyArtwork {
      let data = (item.value as? Data) ?? item.dataValue
      guard let payload = data, let image = UIImage(data: payload),
            let jpeg = image.jpegData(compressionQuality: 0.85) else { continue }
      do {
        try jpeg.write(to: file, options: .atomic)
        return file.path
      } catch {
        return ""
      }
    }
    return ""
  }

  // MARK: Playback

  private func playerError(_ stage: String, _ error: Error) -> FlutterError {
    let e = error as NSError
    let message = "\(stage) · \(e.domain) \(e.code). \(e.localizedDescription)"
    return FlutterError(code: "audio_\(stage)", message: message, details: e.code)
  }

  private func problem(_ code: Int, _ message: String) -> NSError {
    NSError(domain: "LiquidAudio", code: code, userInfo: [NSLocalizedDescriptionKey: message])
  }

  private func play(uri: String?) throws {
    guard let raw = uri, let url = URL(string: raw), url.isFileURL,
          FileManager.default.isReadableFile(atPath: url.path) else {
      throw problem(1, "File unavailable. Download it in Files, then add it again.")
    }
    try start(url, at: 0, autoplay: true)
  }

  private func start(_ url: URL, at time: Double, autoplay: Bool) throws {
    teardownPlayer()
    try activate()
    if needsEQ {
      do {
        try startGraph(url, at: time, autoplay: autoplay)
        currentURL = url
        return
      } catch {
        // Still play the file if the output route rejects this graph format.
        teardownPlayer()
      }
    }

    let player = try AVAudioPlayer(contentsOf: url)
    player.delegate = self
    player.volume = volume
    guard player.duration.isFinite, player.duration > 0, player.prepareToPlay() else {
      throw problem(2, "Cannot decode this file. Try a downloaded MP3, AAC, WAV or M4A.")
    }
    player.currentTime = min(time, player.duration)
    if autoplay && !player.play() { throw problem(3, "Audio output did not start.") }
    durationSeconds = player.duration
    playing = autoplay
    direct = player
    currentURL = url
  }

  private func startGraph(_ url: URL, at time: Double, autoplay: Bool) throws {
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    guard format.sampleRate > 0, format.channelCount > 0, format.channelCount <= 2,
          file.length > 0, file.length <= Int64(UInt32.max) else {
      throw problem(4, "Equalizer cannot process this file.")
    }
    prepareEngine()
    engine.connect(playerNode, to: equalizer, format: format)
    engine.connect(equalizer, to: engine.mainMixerNode, format: format)
    for (index, frequency) in Self.bandFrequencies.enumerated() {
      equalizer.bands[index].frequency = min(frequency, Float(format.sampleRate * 0.48))
    }
    playerNode.volume = volume
    applyEqualizer()
    audioFile = file
    durationSeconds = Double(file.length) / format.sampleRate
    schedule(file, at: time)
    engine.prepare()
    try engine.start()
    if autoplay { playerNode.play() }
    playing = autoplay
  }

  private func schedule(_ file: AVAudioFile, at seconds: Double) {
    generation &+= 1
    let token = generation
    playerNode.stop()
    let rate = file.processingFormat.sampleRate
    let frame = min(file.length - 1, AVAudioFramePosition(max(0, seconds) * rate))
    baseSeconds = Double(frame) / rate
    completedFlag = false
    playerNode.scheduleSegment(file, startingFrame: frame,
      frameCount: AVAudioFrameCount(file.length - frame), at: nil,
      completionCallbackType: .dataPlayedBack) { [weak self] _ in
      DispatchQueue.main.async {
        guard let self = self, token == self.generation else { return }
        self.playing = false
        self.completedFlag = true
      }
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === direct else { return }
    playing = false
    completedFlag = flag
    if !flag { failure = "Playback ended unexpectedly. Try reopening the track." }
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    guard player === direct else { return }
    playing = false
    failure = error?.localizedDescription ?? "Could not decode the audio file."
  }

  private func pause() {
    if usingGraph {
      playerNode.pause()
      engine.pause()
    }
    direct?.pause()
    playing = false
  }

  private func resume() throws {
    try activate()
    if let player = direct {
      guard player.play() else { throw problem(5, "Could not restart audio.") }
    } else if usingGraph {
      if !engine.isRunning { try engine.start() }
      playerNode.play()
    } else {
      throw problem(6, "Select the file again.")
    }
    playing = true
    completedFlag = false
  }

  private func seek(toMilliseconds ms: Int) {
    let target = max(0, min(Double(ms) / 1000.0, durationSeconds))
    completedFlag = false
    if let player = direct {
      player.currentTime = target
    } else if let file = audioFile {
      schedule(file, at: target)
      if playing && engine.isRunning { playerNode.play() }
    }
  }

  private func teardownPlayer() {
    generation &+= 1
    direct?.delegate = nil
    direct?.stop()
    direct = nil
    if engineConfigured && audioFile != nil {
      playerNode.stop()
      engine.stop()
      engine.disconnectNodeOutput(playerNode)
      engine.disconnectNodeOutput(equalizer)
    }
    audioFile = nil
    currentURL = nil
    failure = nil
    durationSeconds = 0
    baseSeconds = 0
    playing = false
    completedFlag = false
  }

  private func positionSeconds() -> Double {
    if let player = direct { return player.currentTime }
    guard usingGraph, let nodeTime = playerNode.lastRenderTime,
          let playerTime = playerNode.playerTime(forNodeTime: nodeTime),
          playerTime.sampleRate > 0 else { return baseSeconds }
    return baseSeconds + Double(playerTime.sampleTime) / playerTime.sampleRate
  }

  private func stateMap() -> [String: Any] {
    let seconds = positionSeconds()
    let position = seconds.isFinite ? min(max(0, seconds), durationSeconds) : 0
    let active = direct?.isPlaying ?? (usingGraph && engine.isRunning && playerNode.isPlaying)
    var snapshot: [String: Any] = [
      "playing": playing && active,
      "positionMs": Int(position * 1000),
      "durationMs": Int(durationSeconds * 1000),
      "completed": completedFlag,
      "output": usingGraph ? "eq" : "direct",
    ]
    if let error = failure { snapshot["error"] = error }
    failure = nil
    completedFlag = false
    return snapshot
  }
}

// MARK: - YouTube

/// Google sign-in, registration, searches and private libraries use the same
/// Safari presentation. The app never sees credentials, cookies or form data.
enum YouTubeDestination {
  static func validate(_ raw: String) -> URL? {
    guard let url = URL(string: raw), url.scheme == "https", url.user == nil,
          url.password == nil, url.port == nil, url.fragment == nil else { return nil }
    if url.absoluteString == "https://accounts.google.com/SignUp?continue=https%3A%2F%2Fwww.youtube.com%2F" {
      return url
    }
    guard url.host == "www.youtube.com" else { return nil }
    switch url.path {
    case "/", "/results", "/feed/playlists", "/feed/library", "/watch", "/playlist":
      return url
    case "/signin":
      return url.absoluteString == "https://www.youtube.com/signin?next=%2Ffeed%2Fplaylists" ? url : nil
    default:
      return nil
    }
  }

  static func browser(for url: URL) -> SFSafariViewController {
    let browser = SFSafariViewController(url: url)
    browser.preferredBarTintColor = UIColor(red: 0.08, green: 0.05, blue: 0.16, alpha: 1)
    browser.preferredControlTintColor = .white
    browser.dismissButtonStyle = .done
    browser.modalPresentationStyle = .fullScreen
    return browser
  }
}

/// Only the validated identifiers below reach the official IFrame player.
/// The signed-in YouTube site is always available as a playback alternative.
struct YouTubeMedia {
  let video: String?
  let playlist: String?
  let index: Int?
  let seconds: Int

  let queue: [String]

  init?(_ url: URL, queue: [String] = []) {
    guard url.host == "www.youtube.com", url.scheme == "https",
          url.path == "/watch" || url.path == "/playlist" else { return nil }
    let params = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    func value(_ name: String) -> String? {
      params.first { $0.name == name }?.value
    }
    if let v = value("v"), v.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) == nil { return nil }
    if let list = value("list"), list.range(of: "^[A-Za-z0-9_-]{2,128}$", options: .regularExpression) == nil { return nil }
    video = value("v")
    playlist = value("list")
    guard video != nil || playlist != nil else { return nil }
    if !queue.isEmpty {
      guard let selected = video, playlist == nil, queue.contains(selected),
            queue.allSatisfy({ $0.utf8.count == 11 && $0.range(of: "^[A-Za-z0-9_-]{11}$",
              options: .regularExpression) != nil }) else { return nil }
    }
    self.queue = queue
    if let i = Int(value("index") ?? ""), (1...999999).contains(i) {
      index = i - 1
    } else {
      index = nil
    }
    var total = 0, number = 0
    for c in (value("t") ?? "").prefix(18) {
      if let digit = c.wholeNumberValue {
        number = min(604800, number * 10 + digit)
      } else {
        total += number * (c == "h" ? 3600 : c == "m" ? 60 : 1)
        number = 0
      }
    }
    seconds = min(total + number, 604800)
  }

  /// Never use a target URL supplied by web content. Retain this player's list.
  func continuationURL(_ request: URL) -> URL? {
    guard request.scheme == "liquid-player", request.host == "screen-off" else { return nil }
    let items = URLComponents(url: request, resolvingAgainstBaseURL: false)?.queryItems ?? []
    func value(_ key: String) -> String? { items.first { $0.name == key }?.value }
    guard let id = value("v") ?? video, id.utf8.count == 11,
          id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil,
          playlist != nil || queue.contains(id) || id == video else { return nil }
    var target = URLComponents()
    target.scheme = "https"
    target.host = "www.youtube.com"
    target.path = "/watch"
    var args = [URLQueryItem(name: "v", value: id)]
    if let playlist = playlist {
      args.append(URLQueryItem(name: "list", value: playlist))
      if let i = Int(value("index") ?? ""), (1...999999).contains(i) {
        args.append(URLQueryItem(name: "index", value: String(i)))
      }
    }
    if let t = Int(value("t") ?? ""), (1...604800).contains(t) {
      args.append(URLQueryItem(name: "t", value: String(t)))
    }
    target.queryItems = args
    return target.url
  }

  func document(origin: String) throws -> String {
    var vars: [String: Any] = [
      "autoplay": 1, "controls": 1, "playsinline": 1, "start": seconds, "origin": origin
    ]
    if let list = playlist {
      vars["listType"] = "playlist"
      vars["list"] = list
      if let index = index { vars["index"] = index }
    }
    var options: [String: Any] = ["width": "100%", "height": "100%", "playerVars": vars]
    if let id = video { options["videoId"] = id }
    if !queue.isEmpty { options["queue"] = queue }
    let encoded = try JSONSerialization.data(withJSONObject: options)
    let config = String(decoding: encoded, as: UTF8.self)
    let asset = "assets/youtube_player.html"
    let key = FlutterDartProject.lookupKey(forAsset: asset)
    let file = Bundle.main.url(forResource: key, withExtension: nil) ??
      Bundle.main.bundleURL.appendingPathComponent("Frameworks/App.framework/flutter_assets/" + asset)
    let template = try String(contentsOf: file, encoding: .utf8)
    return template.replacingOccurrences(of: "__PLAYER_OPTIONS__", with: config)
  }
}

final class YouTubePlayerController: UIViewController, WKNavigationDelegate {
  private let url: URL
  private let media: YouTubeMedia
  private var webView: WKWebView?
  private var leaving = false
  private var listening: Bool
  private var activeURL: URL
  private var ownsSession = false

  init(url: URL, media: YouTubeMedia, listening: Bool = false) {
    self.listening = listening
    self.activeURL = url
    self.url = url
    self.media = media
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { return nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    title = !media.queue.isEmpty ? "Saved videos" : (media.playlist == nil ? "YouTube" : "YouTube playlist")
    view.backgroundColor = UIColor(red: 0.075, green: 0.047, blue: 0.15, alpha: 1)
    navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done,
      target: self, action: #selector(close))
    navigationItem.rightBarButtonItem = UIBarButtonItem(title: "YouTube site",
      style: .plain, target: self, action: #selector(useSite))
    if listening { showListeningPage(url) }
    else { showEmbeddedPlayer() }
  }

  static func listeningConfiguration() -> WKWebViewConfiguration {
    let config = WKWebViewConfiguration()
    config.allowsInlineMediaPlayback = true
    config.allowsPictureInPictureMediaPlayback = true
    config.allowsAirPlayForMediaPlayback = true
    config.websiteDataStore = .default()
    config.mediaTypesRequiringUserActionForPlayback = []
    if #available(iOS 16.0, *) { config.preferences.isElementFullscreenEnabled = true }
    return config
  }

  private func attach(_ configuration: WKWebViewConfiguration) -> WKWebView {
    let player = WKWebView(frame: .zero, configuration: configuration)
    player.isOpaque = false
    player.navigationDelegate = self
    player.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(player)
    NSLayoutConstraint.activate([
      player.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      player.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      player.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      player.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
    ])
    webView = player
    return player
  }

  // Keep the normal YouTube watch page and its media controls in the app.
  // WebKit and the website decide whether that media can continue on lock.
  private func showListeningPage(_ link: URL) {
    guard !leaving, YouTubeDestination.validate(link.absoluteString) != nil,
          YouTubeMedia(link) != nil else { return }
    releasePlayer()
    activeURL = link
    listening = true
    title = "Listening mode"
    navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Player", style: .plain,
      target: self, action: #selector(returnToPlayer))
    let player = attach(Self.listeningConfiguration())
    player.allowsBackForwardNavigationGestures = true
    do {
      try Self.activateListeningAudio()
      ownsSession = true
    } catch {
      let e = error as NSError
      let warning = UIAlertController(title: "Audio session unavailable",
        message: "\(e.domain) \(e.code). \(e.localizedDescription)", preferredStyle: .alert)
      warning.addAction(UIAlertAction(title: "OK", style: .default))
      DispatchQueue.main.async { [weak self] in self?.present(warning, animated: true) }
    }
    player.load(URLRequest(url: link))
  }

  static func activateListeningAudio() throws {
    let audio = AVAudioSession.sharedInstance()
    try audio.setCategory(.playback, mode: .moviePlayback)
    try audio.setActive(true)
  }

  @objc private func returnToPlayer() {
    guard !leaving else { return }
    releasePlayer()
    listening = false
    title = media.playlist == nil ? "YouTube" : "YouTube playlist"
    navigationItem.rightBarButtonItem = UIBarButtonItem(title: "YouTube site",
      style: .plain, target: self, action: #selector(useSite))
    showEmbeddedPlayer()
  }

  private func showEmbeddedPlayer() {
    let configuration = WKWebViewConfiguration()
    configuration.allowsInlineMediaPlayback = true
    configuration.mediaTypesRequiringUserActionForPlayback = []
    configuration.allowsPictureInPictureMediaPlayback = false
    let player = attach(configuration)
    guard let id = Bundle.main.bundleIdentifier?.lowercased(),
          let origin = URL(string: "https://" + id),
          let html = try? media.document(origin: origin.absoluteString) else {
      DispatchQueue.main.async { [weak self] in self?.useSite() }
      return
    }
    player.loadHTMLString(html, baseURL: origin)
  }

  private func releasePlayer() {
    webView?.pauseAllMediaPlayback(completionHandler: nil)
    webView?.navigationDelegate = nil
    webView?.stopLoading()
    webView?.removeFromSuperview()
    webView = nil
    if ownsSession {
      ownsSession = false
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
  }

  @objc private func close() {
    leaving = true
    releasePlayer()
    dismiss(animated: true)
  }

  @objc private func useSite() {
    guard !leaving, let host = navigationController?.presentingViewController else { return }
    leaving = true
    releasePlayer()
    let site = YouTubeDestination.browser(for: activeURL)
    dismiss(animated: false) { host.present(site, animated: false) }
  }

  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    if listening {
      guard let destination = action.request.url else { decisionHandler(.cancel); return }
      if action.targetFrame?.isMainFrame != false {
        guard destination.scheme == "https", let host = destination.host,
              host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be" else {
          decisionHandler(.cancel)
          if destination.host == "accounts.google.com" { useSite() }
          return
        }
        if action.targetFrame == nil {
          decisionHandler(.cancel)
          webView.load(URLRequest(url: destination))
          return
        }
      }
      decisionHandler(.allow)
      return
    }
    if let request = action.request.url, request.scheme == "liquid-player", request.host == "screen-off" {
      decisionHandler(.cancel)
      guard action.sourceFrame.isMainFrame, action.targetFrame?.isMainFrame == true, !leaving else { return }
      let link = media.continuationURL(request) ?? url
      DispatchQueue.main.async { [weak self] in self?.showListeningPage(link) }
      return
    }
    if action.request.url?.scheme == "liquid-player" ||
       (action.targetFrame?.isMainFrame != false && action.navigationType == .linkActivated) {
      decisionHandler(.cancel)
      DispatchQueue.main.async { [weak self] in self?.useSite() }
      return
    }
    decisionHandler(.allow)
  }

  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
               withError error: Error) {
    let e = error as NSError
    guard e.code != NSURLErrorCancelled, !leaving, webView === self.webView else { return }
    let dialog = UIAlertController(title: "YouTube could not load",
      message: "\(e.domain) \(e.code). \(e.localizedDescription)", preferredStyle: .alert)
    dialog.addAction(UIAlertAction(title: "Retry", style: .default) { [weak self] _ in
      guard let self = self else { return }
      if self.listening { self.showListeningPage(self.activeURL) }
      else { self.returnToPlayer() }
    })
    dialog.addAction(UIAlertAction(title: "Done", style: .cancel) { [weak self] _ in self?.close() })
    present(dialog, animated: true)
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { useSite() }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    if isBeingDismissed || navigationController?.isBeingDismissed == true {
      leaving = true
      releasePlayer()
    }
  }
}
