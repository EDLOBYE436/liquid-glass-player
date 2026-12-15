import AVFoundation
import Flutter
import MediaPlayer
import UniformTypeIdentifiers
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let musicBridge = MusicBridge()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      musicBridge.register(messenger: controller.binaryMessenger)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

/// Native side of `com.worldis391/liquidmusic`.
///
/// Library: `MPMediaQuery.songs()` — the iPod / Apple Music library on device.
/// Playback: `AVPlayer` over the item's `assetURL` (`ipod-library://…`), with an
/// `.playback` audio session so audio continues with the silent switch on.
///
/// Cloud / DRM-only Apple Music items have no local asset and are skipped; the
/// app only plays audio that physically exists on the device.
final class MusicBridge: NSObject, UIDocumentPickerDelegate {
  private let channelName = "com.worldis391/liquidmusic"
  private let scanQueue = DispatchQueue(label: "com.worldis391.liquidmusic.scan", qos: .userInitiated)
  private let artSize = CGSize(width: 512, height: 512)

  private var player: AVPlayer?
  private var pendingImportResult: FlutterResult?
  private var finishedFlag = false
  private var endObserver: NSObjectProtocol?

  // MARK: - Channel

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "hasMediaPermission":
      // iOS Files imports do not require Apple Music permission.
      result(true)
    case "requestMediaPermission":
      // Keep the shared Flutter bootstrap flow, but never ask for Apple Music.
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
    case "play":
      let args = call.arguments as? [String: Any]
      result(play(uri: args?["uri"] as? String))
    case "pause":
      player?.pause()
      result(nil)
    case "resume":
      player?.play()
      result(nil)
    case "stop":
      teardownPlayer()
      finishedFlag = false
      result(nil)
    case "seek":
      let ms = (call.arguments as? NSNumber)?.doubleValue ?? 0
      player?.seek(to: CMTime(seconds: ms / 1000.0, preferredTimescale: 600))
      result(nil)
    case "state":
      result(stateMap())
    case "setVolume":
      let value = Float((call.arguments as? NSNumber)?.doubleValue ?? 1)
      player?.volume = max(0, min(1, value))
      result(nil)
    case "eqInfo":
      // AVPlayer exposes no equalizer; the Dart side disables the screen.
      result(["available": false])
    case "setEq":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Permission

  private func requestPermission(_ result: @escaping FlutterResult) {
    if MPMediaLibrary.authorizationStatus() == .authorized {
      result(true)
      return
    }
    MPMediaLibrary.requestAuthorization { status in
      DispatchQueue.main.async {
        result(status == .authorized)
      }
    }
  }

  // MARK: - Library scan

  private func scanSongs(_ result: @escaping FlutterResult) {
    // Deliberately scan only files previously imported through Files.
    scanQueue.async { [weak self] in
      guard let self = self else { return }
      let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ImportedAudio", isDirectory: true)
      let urls = (try? FileManager.default.contentsOfDirectory(
        at: directory,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles]
      )) ?? []
      let songs = self.fileTracks(urls: urls)
      DispatchQueue.main.async {
        result(songs)
      }
    }
  }

  private func fileTracks(urls: [URL]) -> [[String: Any]] {
    urls.filter { $0.isFileURL }.compactMap { url in
      let asset = AVURLAsset(url: url)
      let seconds = CMTimeGetSeconds(asset.duration)
      guard seconds.isFinite, seconds > 0 else { return nil }
      return [
        "id": "file:\(url.path)",
        "title": url.deletingPathExtension().lastPathComponent,
        "artist": "Imported file",
        "album": "Files",
        "albumId": "files",
        "durationMs": Int((seconds * 1000).rounded()),
        "uri": url.absoluteString,
        "artPath": "",
      ]
    }
  }

  // MARK: - Files import

  private func importAudioFiles(_ result: @escaping FlutterResult) {
    guard let controller = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .flatMap({ $0.windows })
      .first(where: { $0.isKeyWindow })?.rootViewController else {
      result([])
      return
    }

    pendingImportResult = result
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [UTType.audio],
      asCopy: true
    )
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
        let name = source.lastPathComponent
        let destination = directory.appendingPathComponent(name)
        do {
          if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
          }
          try FileManager.default.copyItem(at: source, to: destination)
          let asset = AVURLAsset(url: destination)
          let duration = CMTimeGetSeconds(asset.duration)
          let title = source.deletingPathExtension().lastPathComponent
          tracks.append([
            "id": "file:\(destination.path)",
            "title": title,
            "artist": "Imported file",
            "album": "Files",
            "albumId": "files",
            "durationMs": duration.isFinite ? Int((duration * 1000).rounded()) : 0,
            "uri": destination.absoluteString,
            "artPath": "",
          ])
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

  private func artworkDirectory() -> URL {
    let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    let directory = base.appendingPathComponent("albumart", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  private func artworkPath(for item: MPMediaItem, albumKey: String, directory: URL) -> String {
    let safeKey = albumKey.replacingOccurrences(of: "/", with: "_")
    let file = directory.appendingPathComponent("\(safeKey).jpg")
    if FileManager.default.fileExists(atPath: file.path) {
      return file.path
    }
    guard
      let image = item.artwork?.image(at: artSize),
      let data = image.jpegData(compressionQuality: 0.88)
    else {
      return ""
    }
    do {
      try data.write(to: file, options: .atomic)
      return file.path
    } catch {
      return ""
    }
  }

  // MARK: - Playback

  private func play(uri: String?) -> Bool {
    guard let uriString = uri, let url = URL(string: uriString) else { return false }

    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .default, options: [])
      try session.setActive(true)
    } catch {
      // Non-fatal: playback may still succeed with the default session.
    }

    teardownPlayer()
    finishedFlag = false

    let item = AVPlayerItem(asset: AVURLAsset(url: url))
    let newPlayer = AVPlayer(playerItem: item)
    newPlayer.automaticallyWaitsToMinimizeStalling = false
    player = newPlayer

    endObserver = NotificationCenter.default.addObserver(
      forName: AVPlayerItem.didPlayToEndTimeNotification,
      object: item,
      queue: .main
    ) { [weak self] _ in
      self?.finishedFlag = true
    }

    newPlayer.play()
    return true
  }

  private func teardownPlayer() {
    if let observer = endObserver {
      NotificationCenter.default.removeObserver(observer)
      endObserver = nil
    }
    player?.pause()
    player = nil
  }

  private func stateMap() -> [String: Any] {
    var positionMs = 0
    var durationMs = 0
    var playing = false

    if let player = player, let item = player.currentItem {
      let seconds = CMTimeGetSeconds(player.currentTime())
      if seconds.isFinite && seconds > 0 {
        positionMs = Int(seconds * 1000)
      }
      let total = CMTimeGetSeconds(item.duration)
      if total.isFinite && total > 0 {
        durationMs = Int(total * 1000)
      }
      playing = player.rate > 0
    }

    let finished = finishedFlag
    if finished { finishedFlag = false }

    return [
      "playing": playing,
      "positionMs": positionMs,
      "durationMs": durationMs,
      "completed": finished,
    ]
  }
}
