import AVFoundation
import Flutter
import Photos
import Speech
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var exportTimer: Timer?
  private var activeExportSession: AVAssetExportSession?
  private var exportState: String = "idle"
  private var exportProgress: Int = 0
  private var exportError: String?
  private var exportResultPath: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let audioChannel = FlutterMethodChannel(name: "com.qcut.studio/audio", binaryMessenger: messenger)
    audioChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      let args = call.arguments as? [String: Any] ?? [:]
      let path = args["path"] as? String ?? ""
      switch call.method {
      case "analyzeAudio":
        let minPause = (args["minPauseMs"] as? NSNumber)?.doubleValue ?? 600.0
        DispatchQueue.global(qos: .userInitiated).async {
          let data = self.analyzeAudio(path: path, minPauseMs: minPause)
          DispatchQueue.main.async { result(data) }
        }
      case "recognizeSpeech":
        let lang = args["lang"] as? String ?? "ru"
        self.recognizeSpeech(path: path, lang: lang, result: result)
      case "extractThumbnails":
        let inMs = (args["inMs"] as? NSNumber)?.doubleValue ?? 0.0
        let outMs = (args["outMs"] as? NSNumber)?.doubleValue ?? 3000.0
        let count = max(1, min(8, (args["count"] as? NSNumber)?.intValue ?? 4))
        DispatchQueue.global(qos: .userInitiated).async {
          let paths = self.extractThumbnails(path: path, inMs: inMs, outMs: outMs, count: count)
          DispatchQueue.main.async { result(paths) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let exportChannel = FlutterMethodChannel(name: "com.qcut.studio/export", binaryMessenger: messenger)
    exportChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "startExport":
        let args = call.arguments as? [String: Any] ?? [:]
        self.startExport(args: args, result: result)
      case "getProgress":
        result([
          "state": self.exportState,
          "progress": self.exportProgress,
          "error": self.exportError as Any,
          "uri": self.exportResultPath as Any,
        ])
      case "cancelExport":
        self.activeExportSession?.cancelExport()
        self.exportTimer?.invalidate()
        self.exportState = "idle"
        self.exportProgress = 0
        result(true)
      case "shareUri", "openUri":
        if let uriStr = (call.arguments as? [String: Any])?["uri"] as? String {
          let url = URL(fileURLWithPath: uriStr)
          DispatchQueue.main.async {
            if let root = UIApplication.shared.connectedScenes
              .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first {
              let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
              root.present(vc, animated: true)
            }
          }
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func extractThumbnails(path: String, inMs: Double, outMs: Double, count: Int) -> [String] {
    let url = URL(fileURLWithPath: path)
    let asset = AVURLAsset(url: url)
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: 120, height: 120)

    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("qcut_thumbs")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let span = max(300.0, outMs - inMs)
    var paths: [String] = []
    for i in 0..<count {
      let tMs = inMs + (span * Double(i)) / Double(count)
      let time = CMTime(value: Int64(tMs), timescale: 1000)
      if let cgImg = try? generator.copyCGImage(at: time, actualTime: nil) {
        let uiImg = UIImage(cgImage: cgImg)
        let outUrl = dir.appendingPathComponent("t_\(abs(path.hashValue))_\(Int(inMs))_\(i).jpg")
        if let data = uiImg.jpegData(compressionQuality: 0.7) {
          try? data.write(to: outUrl)
          paths.append(outUrl.path)
        }
      }
    }
    return paths
  }

  private func analyzeAudio(path: String, minPauseMs: Double) -> [String: Any] {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let track = asset.tracks(withMediaType: .audio).first else {
      return ["hasAudio": false, "waveform": [], "pauses": [], "speechSegments": []]
    }
    guard let reader = try? AVAssetReader(asset: asset) else {
      return ["hasAudio": false, "waveform": [], "pauses": [], "speechSegments": []]
    }
    let outputSettings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsFloatKey: false,
      AVNumberOfChannelsKey: 1,
      AVSampleRateKey: 16000,
    ]
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
    reader.add(output)
    reader.startReading()

    let windowSamples = 800 // 50ms at 16kHz
    var rmsList: [Double] = []
    var accSq = 0.0
    var accCount = 0

    while let sampleBuffer = output.copyNextSampleBuffer(),
          let block = CMSampleBufferGetDataBuffer(sampleBuffer) {
      var length = 0
      var ptr: UnsafeMutablePointer<Int8>?
      CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &ptr)
      if let ptr = ptr {
        let count = length / 2
        ptr.withMemoryRebound(to: Int16.self, capacity: count) { shorts in
          for i in 0..<count {
            let v = Double(shorts[i]) / 32768.0
            accSq += v * v
            accCount += 1
            if accCount >= windowSamples {
              rmsList.append(sqrt(accSq / Double(accCount)))
              accSq = 0.0
              accCount = 0
            }
          }
        }
      }
    }
    if accCount > 0 { rmsList.append(sqrt(accSq / Double(accCount))) }
    if rmsList.isEmpty {
      return ["hasAudio": false, "waveform": [], "pauses": [], "speechSegments": []]
    }

    let maxRms = max(0.005, rmsList.max() ?? 0.01)
    let norm = rmsList.map { min(1.0, max(0.0, $0 / maxRms)) }
    let bars = 96
    var waveform: [Double] = []
    for i in 0..<bars {
      let from = (i * norm.count) / bars
      let to = min(norm.count, max(from + 1, ((i + 1) * norm.count) / bars))
      var peak = 0.0
      for j in from..<to { if norm[j] > peak { peak = norm[j] } }
      waveform.append(peak)
    }

    var pauses: [[String: Any]] = []
    var speeches: [[String: Any]] = []
    var silentStart: Double?
    var speechStart: Double?
    for (idx, val) in norm.enumerated() {
      let tMs = Double(idx) * 50.0
      if val < 0.12 {
        if silentStart == nil { silentStart = tMs }
        if let ss = speechStart, tMs - ss >= 350.0 {
          speeches.append(["startMs": Int(ss), "endMs": Int(tMs)])
          speechStart = nil
        }
      } else {
        if let sil = silentStart {
          if tMs - sil >= minPauseMs {
            pauses.append(["startMs": Int(sil), "endMs": Int(tMs)])
          }
          silentStart = nil
        }
        if speechStart == nil { speechStart = tMs }
      }
    }
    return ["hasAudio": true, "waveform": waveform, "pauses": pauses, "speechSegments": speeches]
  }

  private func recognizeSpeech(path: String, lang: String, result: @escaping FlutterResult) {
    SFSpeechRecognizer.requestAuthorization { status in
      guard status == .authorized else {
        DispatchQueue.main.async {
          result(FlutterError(code: "ASR_PERM", message: "Нет доступа к распознаванию речи в настройках iOS", nil))
        }
        return
      }
      let localeId = lang == "en" ? "en-US" : "ru-RU"
      guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeId)), recognizer.isAvailable else {
        DispatchQueue.main.async {
          result(FlutterError(code: "ASR_UNAVAIL", message: "Распознавание речи недоступно", nil))
        }
        return
      }
      let request = SFSpeechURLRecognitionRequest(url: URL(fileURLWithPath: path))
      if #available(iOS 13.0, *) {
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
      }
      recognizer.recognitionTask(with: request) { recResult, error in
        if let error = error {
          DispatchQueue.main.async {
            result(FlutterError(code: "ASR_ERR", message: error.localizedDescription, nil))
          }
          return
        }
        guard let recResult = recResult, recResult.isFinal else { return }
        let words = recResult.bestTranscription.segments.map { seg in
          [
            "word": seg.substring,
            "startMs": Int(seg.timestamp * 1000),
            "endMs": Int((seg.timestamp + seg.duration) * 1000),
          ] as [String: Any]
        }
        DispatchQueue.main.async {
          result(["hasAudio": true, "words": words])
        }
      }
    }
  }

  private func startExport(args: [String: Any], result: @escaping FlutterResult) {
    guard let clips = args["clips"] as? [[String: Any]], !clips.isEmpty else {
      result(FlutterError(code: "NO_CLIPS", message: "Нет клипов для экспорта", nil))
      return
    }
    let composition = AVMutableComposition()
    guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
      result(FlutterError(code: "COMP_ERR", message: "Не удалось создать видеодорожку", nil))
      return
    }
    let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
    var cursor = CMTime.zero

    for clip in clips {
      guard let path = clip["path"] as? String else { continue }
      let inMs = (clip["inMs"] as? NSNumber)?.doubleValue ?? 0.0
      let outMs = (clip["outMs"] as? NSNumber)?.doubleValue ?? 3000.0
      let asset = AVURLAsset(url: URL(fileURLWithPath: path))
      let start = CMTime(value: Int64(inMs), timescale: 1000)
      let dur = CMTime(value: Int64(max(200.0, outMs - inMs)), timescale: 1000)
      let range = CMTimeRange(start: start, duration: dur)
      if let vSrc = asset.tracks(withMediaType: .video).first {
        try? videoTrack.insertTimeRange(range, of: vSrc, at: cursor)
      }
      if let aSrc = asset.tracks(withMediaType: .audio).first {
        try? audioTrack?.insertTimeRange(range, of: aSrc, at: cursor)
      }
      cursor = CMTimeAdd(cursor, dur)
    }

    let outUrl = FileManager.default.temporaryDirectory.appendingPathComponent("qcut_export_\(Int(Date().timeIntervalSince1970)).mp4")
    try? FileManager.default.removeItem(at: outUrl)
    guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
      result(FlutterError(code: "EXP_ERR", message: "Не удалось создать сессию экспорта", nil))
      return
    }
    session.outputURL = outUrl
    session.outputFileType = .mp4
    session.shouldOptimizeForNetworkUse = true

    activeExportSession = session
    exportState = "running"
    exportProgress = 0
    exportError = nil
    exportResultPath = nil

    DispatchQueue.main.async {
      self.exportTimer?.invalidate()
      self.exportTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
        guard let self = self, let s = self.activeExportSession else { return }
        self.exportProgress = Int(s.progress * 98)
      }
      result(true)
    }

    session.exportAsynchronously { [weak self] in
      guard let self = self else { return }
      DispatchQueue.main.async {
        self.exportTimer?.invalidate()
        switch session.status {
        case .completed:
          self.exportState = "saving"
          self.exportProgress = 99
          PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outUrl)
          }) { _, _ in
            DispatchQueue.main.async {
              self.exportResultPath = outUrl.path
              self.exportProgress = 100
              self.exportState = "done"
            }
          }
        case .failed, .cancelled:
          self.exportError = session.error?.localizedDescription ?? "Ошибка экспорта"
          self.exportState = "error"
        default:
          break
        }
      }
    }
  }
}
