import MediaPlayer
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
    engineBridge.applicationRegistrar.register(InlineFactory(messenger), withId: "com.worldis391/inline")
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

  // Advance in the native completion callback, even when Flutter's frame
  // scheduler and polling timer are suspended by the lock screen.
  private struct Slot {
    let key: Int
    let url: URL
    let title: String
    let artist: String
  }
  private var slots: [Slot] = []
  private var activeKey: Int?
  private var repeatMode = "off"
  private var shuffle = false
  private var baseVolume: Float = 1
  private var targets: [(MPRemoteCommand, Any)] = []

  private func configure(_ plan: [String: Any]?, starting: Bool) {
    if starting {
      if plan == nil { clearPlan() }
      activeKey = plan?["key"] as? Int
    }
    repeatMode = plan?["repeat"] as? String ?? "off"
    shuffle = plan?["shuffle"] as? Bool ?? false
    baseVolume = (plan?["volume"] as? NSNumber)?.floatValue ?? volume
    let rows = plan?["rows"] as? [[String: Any]] ?? []
    slots = rows.compactMap { row in
      guard let key = row["key"] as? Int, let raw = row["uri"] as? String,
            let url = URL(string: raw) else { return nil }
      return Slot(key: key, url: url, title: row["title"] as? String ?? "",
                  artist: row["artist"] as? String ?? "")
    }
    if activeKey != nil {
      installCommands()
      publish()
    }
  }

  private func publish() {
    guard let slot = slots.first(where: { $0.key == activeKey }) else { return }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = [
      MPMediaItemPropertyTitle: slot.title,
      MPMediaItemPropertyArtist: slot.artist,
      MPMediaItemPropertyPlaybackDuration: durationSeconds,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: positionSeconds(),
      MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
    ]
  }

  private func installCommands() {
    guard targets.isEmpty else { return }
    let center = MPRemoteCommandCenter.shared()
    func bind(_ command: MPRemoteCommand, _ action: @escaping (MusicBridge, MPRemoteCommandEvent) throws -> Void) {
      let target = command.addTarget { [weak self] event in
        DispatchQueue.main.async {
          guard let self = self, self.activeKey != nil else { return }
          do { try action(self, event) } catch { self.failure = error.localizedDescription }
          self.publish()
        }
        return .success
      }
      targets.append((command, target))
    }
    bind(center.pauseCommand) { bridge, _ in bridge.pause() }
    bind(center.playCommand) { bridge, _ in try bridge.resume() }
    bind(center.togglePlayPauseCommand) { bridge, _ in
      if bridge.playing { bridge.pause() } else { try bridge.resume() }
    }
    bind(center.changePlaybackPositionCommand) { bridge, event in
      if let change = event as? MPChangePlaybackPositionCommandEvent {
        bridge.seek(toMilliseconds: Int(change.positionTime * 1000))
      }
    }
    bind(center.nextTrackCommand) { bridge, _ in bridge.advance(manual: 1) }
    bind(center.previousTrackCommand) { bridge, _ in
      if bridge.positionSeconds() > 3 { bridge.seek(toMilliseconds: 0) }
      else { bridge.advance(manual: -1) }
    }
  }

  private func clearPlan() {
    for (command, target) in targets { command.removeTarget(target) }
    if !targets.isEmpty { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
    targets.removeAll()
    slots.removeAll()
    activeKey = nil
  }

  private func advance(manual: Int? = nil) {
    if manual == nil && !playing { return }
    guard let index = slots.firstIndex(where: { $0.key == activeKey }) else {
      playing = false
      completedFlag = true
      return
    }
    // Inspect each eligible slot at most once. Missing Files entries must
    // neither strand the lock-screen Next button nor create a retry loop.
    handoff = nil
    let order: [Int]
    if manual == nil && repeatMode == "one" {
      order = [index]
    } else if shuffle && manual != -1 {
      order = slots.count == 1 ? [index] : slots.indices.filter { $0 != index }.shuffled()
    } else if manual != nil || repeatMode == "all" {
      let direction = manual ?? 1
      order = (1...slots.count).map { (index + slots.count + direction * $0) % slots.count }
    } else {
      order = Array(slots.indices.dropFirst(index + 1))
    }
    if order.isEmpty {
      playing = false
      completedFlag = true
      publish()
      return
    }
    for candidate in order {
      let item = slots[candidate]
      // An online item needs the visible Flutter player.
      guard item.url.isFileURL else {
        pause()
        failure = nil
        handoff = item.key
        publish()
        return
      }
      activeKey = item.key
      do {
        volume = baseVolume
        try start(item.url, at: 0, autoplay: true)
        publish()
        return
      } catch {
        playing = false
        failure = "Next track: " + error.localizedDescription
      }
    }
    publish()
  }

  private var handoff: Int?

  deinit { clearPlan() }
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
      let screen = YouTubeDestination.browser(for: url)
      pause()
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      host.present(screen, animated: true)
      result(true)
    case "queuePlan":
      configure(call.arguments as? [String: Any], starting: false)
      result(nil)
    case "play":
      handoff = nil
      let args = call.arguments as? [String: Any]
      do {
        try play(uri: args?["uri"] as? String)
        configure(args?["plan"] as? [String: Any], starting: true)
        result(true)
      } catch {
        teardownPlayer()
        clearPlan()
        result(playerError("play", error))
      }
    case "pause":
      pause()
      publish()
      result(nil)
    case "resume":
      do {
        try resume()
        publish()
        result(true)
      } catch {
        playing = false
        result(playerError("resume", error))
      }
    case "stop":
      clearPlan()
      handoff = nil
      teardownPlayer()
      result(nil)
    case "seek":
      let ms = (call.arguments as? NSNumber)?.intValue ?? 0
      seek(toMilliseconds: ms)
      publish()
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
        self.advance()
      }
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === direct else { return }
    if flag { advance() }
    else {
      playing = false
      failure = "Playback ended unexpectedly. Try reopening the track."
    }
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
    handoff = nil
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
    handoff = nil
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
    if let key = activeKey { snapshot["slot"] = key }
    if let key = handoff { snapshot["handoff"] = key; handoff = nil }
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

// The only script calls run against our own document. YouTube lives in
// a cross-origin iframe and is controlled through its public Player API.
final class InlineFactory: NSObject, FlutterPlatformViewFactory {
  let messenger: FlutterBinaryMessenger
  init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    InlineVideo(frame, id: viewId, messenger: messenger, source: args)
  }
}

final class InlineVideo: NSObject, FlutterPlatformView, WKNavigationDelegate {
  private let web: WKWebView
  private let channel: FlutterMethodChannel
  private var loadError: String?

  static func document(_ source: Any) throws -> String {
    let url = Bundle.main.bundleURL.appendingPathComponent(
      "Frameworks/App.framework/flutter_assets/assets/inline_player.html")
    let template = try String(contentsOf: url, encoding: .utf8)
    let json = try JSONSerialization.data(withJSONObject: source)
    let value = String(decoding: json, as: UTF8.self).replacingOccurrences(of: "<", with: "\\u003c")
    return template.replacingOccurrences(of: "__SOURCE__", with: value)
  }

  init(_ frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, source: Any?) {
    let config = WKWebViewConfiguration()
    config.allowsInlineMediaPlayback = true
    config.allowsPictureInPictureMediaPlayback = false
    config.mediaTypesRequiringUserActionForPlayback = []
    web = WKWebView(frame: frame, configuration: config)
    channel = FlutterMethodChannel(name: "com.worldis391/inline/\(id)", binaryMessenger: messenger)
    super.init()
    web.navigationDelegate = self
    web.scrollView.isScrollEnabled = false
    web.isOpaque = false
    web.backgroundColor = .black
    do {
      let html = try Self.document(source ?? [:])
      let origin = (Bundle.main.bundleIdentifier ?? "com.worldis391.liquidGlassPlayer").lowercased()
      web.loadHTMLString(html, baseURL: URL(string: "https://\(origin)/"))
    } catch { loadError = error.localizedDescription }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      guard ["play", "pause", "seek", "state"].contains(call.method) else {
        result(FlutterMethodNotImplemented); return
      }
      if let message = self.loadError {
        result(FlutterError(code: "inline", message: message, details: nil)); return
      }
      let x = (call.arguments as? NSNumber)?.doubleValue ?? 0
      let command = "window.transport && window.transport('\(call.method)',\(x.isFinite ? x : 0))"
      self.web.evaluateJavaScript(command) { value, error in
        if let error = error {
          result(FlutterError(code: "video", message: error.localizedDescription, details: nil))
        } else { result(value) }
      }
    }
  }

  func view() -> UIView { web }

  func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    let replacingPage = navigationAction.targetFrame?.isMainFrame == true && webView.url != nil
    decisionHandler(replacingPage && navigationAction.navigationType != .other ? .cancel : .allow)
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    loadError = "Video stopped. Tap Retry to reconnect."
  }

  deinit {
    channel.setMethodCallHandler(nil)
    web.stopLoading()
    web.navigationDelegate = nil
  }
}
