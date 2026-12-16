import AVFoundation
import CoreMotion
import Flutter
import UIKit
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
/// Playback: `AVAudioEngine` + `AVAudioUnitEQ`. The equalizer belongs to this
/// app and runs on the decoded signal, not the device's system effect chain.
final class MusicBridge: NSObject, UIDocumentPickerDelegate {
  private let channelName = "com.worldis391/liquidmusic"
  private let scanQueue = DispatchQueue(label: "com.worldis391.liquidmusic.scan", qos: .userInitiated)
  private let artSize = CGSize(width: 600, height: 600)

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
    prepareEngine()
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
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
    case "openYouTube":
      let args = call.arguments as? [String: Any]
      guard let raw = args?["url"] as? String, let url = URL(string: raw),
            url.scheme == "https", url.host == "www.youtube.com",
            url.user == nil, url.password == nil, url.port == nil else {
        result(false)
        return
      }
      // Universal links leave the Google session in YouTube or the system browser.
      UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
    case "play":
      let args = call.arguments as? [String: Any]
      result(play(uri: args?["uri"] as? String))
    case "pause":
      pause()
      result(nil)
    case "resume":
      resume()
      result(nil)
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
      playerNode.volume = volume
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
      applyEqualizer()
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
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .default, options: [])
    try? session.setActive(true)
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
      result([])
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

      for source in urls {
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
          continue
        }
      }

      DispatchQueue.main.async {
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
          songs.append(self.track(for: url))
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

  private func play(uri: String?) -> Bool {
    guard let raw = uri, let url = URL(string: raw), url.isFileURL else { return false }
    prepareEngine()

    do {
      let file = try AVAudioFile(forReading: url)
      teardownPlayer()

      let format = file.processingFormat
      let session = AVAudioSession.sharedInstance()
      try? session.setCategory(.playback, mode: .default, options: [])
      try? session.setActive(true)

      engine.connect(playerNode, to: equalizer, format: format)
      engine.connect(equalizer, to: engine.mainMixerNode, format: format)
      engine.prepare()
      try engine.start()

      audioFile = file
      durationSeconds = Double(file.length) / format.sampleRate
      baseSeconds = 0
      completedFlag = false

      playerNode.volume = volume
      playerNode.scheduleFile(file, at: nil, completionHandler: nil)
      playerNode.play()
      playing = true

      applyEqualizer()
      return true
    } catch {
      teardownPlayer()
      return false
    }
  }

  private func pause() {
    guard playing else { return }
    // AVAudioPlayerNode keeps its sample timeline when paused.
    playerNode.pause()
    playing = false
  }

  private func resume() {
    guard audioFile != nil, !playing else { return }
    if engine.isRunning == false {
      try? engine.start()
    }
    playerNode.play()
    playing = true
  }

  private func seek(toMilliseconds ms: Int) {
    guard let file = audioFile else { return }
    let format = file.processingFormat
    let clamped = max(0, min(Double(ms) / 1000.0, durationSeconds))
    let frame = AVAudioFramePosition(clamped * format.sampleRate)
    let remaining = file.length - frame
    guard remaining > 0 else { return }

    let wasPlaying = playing
    playerNode.stop()
    baseSeconds = clamped

    let frames = AVAudioFrameCount(min(remaining, AVAudioFramePosition(UInt32.max)))
    playerNode.scheduleSegment(file, startingFrame: frame, frameCount: frames, at: nil)
    if wasPlaying {
      playerNode.play()
    }
    completedFlag = false
  }

  private func teardownPlayer() {
    playerNode.stop()
    if engine.isRunning {
      engine.stop()
    }
    engine.disconnectNodeOutput(playerNode)
    engine.disconnectNodeOutput(equalizer)
    audioFile = nil
    durationSeconds = 0
    baseSeconds = 0
    playing = false
    completedFlag = false
  }

  private func positionSeconds() -> Double {
    guard let nodeTime = playerNode.lastRenderTime,
          let playerTime = playerNode.playerTime(forNodeTime: nodeTime),
          playerTime.sampleRate > 0 else {
      return baseSeconds
    }
    return baseSeconds + Double(playerTime.sampleTime) / playerTime.sampleRate
  }

  private func stateMap() -> [String: Any] {
    var positionMs = Int(positionSeconds() * 1000)
    let durationMs = Int(durationSeconds * 1000)
    if positionMs < 0 { positionMs = 0 }
    if durationMs > 0 { positionMs = min(positionMs, durationMs) }

    var finished = completedFlag
    if playing, durationMs > 0, positionMs >= durationMs - 250 {
      finished = true
      completedFlag = true
      playing = false
    }
    if finished { completedFlag = false }

    return [
      "playing": playing,
      "positionMs": positionMs,
      "durationMs": durationMs,
      "completed": finished,
    ]
  }
}
