import AVFoundation
import CoreHaptics
import Flutter
import Foundation
import MediaPlayer
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
  private var audioPlayer: AVAudioPlayer?
  private let synthesizer = AVSpeechSynthesizer()
  private var hapticEngine: CHHapticEngine?
  private var hapticPlayer: CHHapticPatternPlayer?
  private var channel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    synthesizer.delegate = self
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleVoiceOverChanged),
      name: UIAccessibility.voiceOverStatusDidChangeNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleAudioInterruption),
      name: AVAudioSession.interruptionNotification,
      object: nil
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let hostChannel = FlutterMethodChannel(
      name: "com.readchairside.app/host",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    hostChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
    self.channel = hostChannel
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "storagePaths":
      result(resolveExcludedStoragePaths())
    case "audioPlay":
      let args = call.arguments as? [String: Any]
      let path = args?["path"] as? String ?? ""
      let title = args?["title"] as? String ?? "Chairside Reset"
      result(playAudio(at: path, title: title))
    case "audioPause":
      audioPlayer?.pause()
      result(true)
    case "audioStop":
      audioPlayer?.stop()
      audioPlayer = nil
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      result(true)
    case "ttsSpeak":
      let args = call.arguments as? [String: Any]
      let text = args?["text"] as? String ?? ""
      result(speakText(text))
    case "ttsPause":
      synthesizer.pauseSpeaking(at: .word)
      result(true)
    case "ttsStop":
      synthesizer.stopSpeaking(at: .immediate)
      result(true)
    case "hapticStart":
      let args = call.arguments as? [String: Any]
      let cycles = args?["cycles"] as? Int ?? 6
      let inhaleMs = args?["inhaleMs"] as? Int ?? 4000
      let topUpInhaleMs = args?["topUpInhaleMs"] as? Int ?? 0
      let holdMs = args?["holdMs"] as? Int ?? 0
      let exhaleMs = args?["exhaleMs"] as? Int ?? 6000
      let pauseMs = args?["pauseMs"] as? Int ?? 2000
      let intensity = args?["intensityMilli"] as? Int ?? 500
      result(
        startBreathHaptic(
          cycles: cycles,
          inhaleMs: inhaleMs,
          topUpInhaleMs: topUpInhaleMs,
          holdMs: holdMs,
          exhaleMs: exhaleMs,
          pauseMs: pauseMs,
          intensityMilli: intensity
        )
      )
    case "hapticStop":
      try? hapticPlayer?.stop(atTime: 0)
      hapticPlayer = nil
      hapticEngine?.stop(completionHandler: nil)
      result(true)
    case "openUrl":
      let args = call.arguments as? [String: Any]
      let rawUrl = args?["url"] as? String ?? ""
      openExternalUrl(rawUrl, completion: result)
    case "share":
      let args = call.arguments as? [String: Any]
      let text = args?["text"] as? String ?? ""
      presentShare(text: text)
      result(true)
    case "sharePdf":
      let args = call.arguments as? [String: Any]
      let bytes = args?["bytes"] as? FlutterStandardTypedData
      let filename = args?["filename"] as? String ?? "chairside-visit-prep.pdf"
      if let data = bytes?.data, !data.isEmpty {
        result(presentSharePdf(data: data, filename: filename))
      } else {
        result(false)
      }
    case "printHtml":
      let args = call.arguments as? [String: Any]
      let html = args?["html"] as? String ?? ""
      presentPrint(html: html)
      result(true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func resolveExcludedStoragePaths() -> [String: String] {
    let fm = FileManager.default
    let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first!
      .appendingPathComponent("chairside", isDirectory: true)
    let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
      .appendingPathComponent("chairside", isDirectory: true)
    for var dir in [caches, support] {
      try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? dir.setResourceValues(values)
    }
    return ["caches": caches.path, "support": support.path]
  }

  private func resolveAllowedAudioUrl(_ path: String) -> URL? {
    let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    let fm = FileManager.default
    guard let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else {
      return nil
    }
    let audioRoot = caches
      .appendingPathComponent("chairside", isDirectory: true)
      .appendingPathComponent("audio", isDirectory: true)
      .standardizedFileURL
      .resolvingSymlinksInPath()
    let candidate: URL
    if trimmed.hasPrefix("/") {
      candidate = URL(fileURLWithPath: trimmed).standardizedFileURL.resolvingSymlinksInPath()
    } else {
      if trimmed.split(separator: "/").contains("..") { return nil }
      candidate = audioRoot.appendingPathComponent(trimmed).standardizedFileURL
        .resolvingSymlinksInPath()
    }
    let rootPrefix = audioRoot.path.hasSuffix("/") ? audioRoot.path : audioRoot.path + "/"
    guard candidate.path.hasPrefix(rootPrefix), fm.fileExists(atPath: candidate.path) else {
      return nil
    }
    return candidate
  }

  private func playAudio(at path: String, title: String) -> Bool {
    guard !UIAccessibility.isVoiceOverRunning else { return false }
    guard let url = resolveAllowedAudioUrl(path) else { return false }
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playback,
        mode: .spokenAudio,
        options: [.interruptSpokenAudioAndMixWithOthers]
      )
      try session.setActive(true)
      let player = try AVAudioPlayer(contentsOf: url)
      player.delegate = self
      player.prepareToPlay()
      audioPlayer = player
      MPNowPlayingInfoCenter.default().nowPlayingInfo = [
        MPMediaItemPropertyTitle: title,
        MPMediaItemPropertyArtist: "Chairside",
        MPMediaItemPropertyPlaybackDuration: player.duration,
      ]
      return player.play()
    } catch {
      return false
    }
  }

  private func speakText(_ text: String) -> Bool {
    guard !UIAccessibility.isVoiceOverRunning, !text.isEmpty else { return false }
    synthesizer.usesApplicationAudioSession = false
    let utterance = AVSpeechUtterance(string: text)
    utterance.prefersAssistiveTechnologySettings = true
    synthesizer.speak(utterance)
    return true
  }

  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    Task { @MainActor [weak self] in
      guard let self = self else { return }
      self.audioPlayer = nil
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      self.channel?.invokeMethod("audioFinished", arguments: nil)
    }
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    Task { @MainActor [weak self] in
      self?.channel?.invokeMethod("audioFinished", arguments: nil)
    }
  }

  private func startBreathHaptic(
    cycles: Int,
    inhaleMs: Int,
    topUpInhaleMs: Int,
    holdMs: Int,
    exhaleMs: Int,
    pauseMs: Int,
    intensityMilli: Int
  ) -> Bool {
    guard !UIAccessibility.isReduceMotionEnabled else { return false }
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return false }
    let clampedCycles = max(1, min(24, cycles))
    let inhaleSec = Double(max(200, min(8000, inhaleMs))) / 1000.0
    let topUpSec = topUpInhaleMs > 0 ? Double(max(200, min(8000, topUpInhaleMs))) / 1000.0 : 0.0
    let holdSec = holdMs > 0 ? Double(max(0, min(8000, holdMs))) / 1000.0 : 0.0
    let exhaleSec = Double(max(200, min(8000, exhaleMs))) / 1000.0
    let pauseSec = pauseMs > 0 ? Double(max(0, min(8000, pauseMs))) / 1000.0 : 0.0
    let baseIntensity = max(0.2, min(0.85, Float(intensityMilli) / 1000.0))

    var events: [CHHapticEvent] = []
    var cursor = 0.0
    for _ in 0..<clampedCycles {
      events.append(
        CHHapticEvent(
          eventType: .hapticContinuous,
          parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: baseIntensity * 0.85),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2),
          ],
          relativeTime: cursor,
          duration: inhaleSec
        )
      )
      cursor += inhaleSec
      if topUpSec > 0 {
        events.append(
          CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
              CHHapticEventParameter(parameterID: .hapticIntensity, value: baseIntensity),
              CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.35),
            ],
            relativeTime: cursor,
            duration: topUpSec
          )
        )
        cursor += topUpSec
      }
      cursor += holdSec
      events.append(
        CHHapticEvent(
          eventType: .hapticContinuous,
          parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: baseIntensity * 0.55),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.12),
          ],
          relativeTime: cursor,
          duration: exhaleSec
        )
      )
      cursor += exhaleSec + pauseSec
    }
    guard !events.isEmpty else { return false }

    do {
      try? hapticPlayer?.stop(atTime: 0)
      hapticPlayer = nil
      if hapticEngine == nil {
        hapticEngine = try CHHapticEngine()
      }
      try hapticEngine?.start()
      let pattern = try CHHapticPattern(events: events, parameters: [])
      let player = try hapticEngine?.makePlayer(with: pattern)
      hapticPlayer = player
      try player?.start(atTime: 0)
      return true
    } catch {
      return false
    }
  }

  private func openExternalUrl(_ raw: String, completion: @escaping FlutterResult) {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty,
      !trimmed.contains(where: { $0.isWhitespace || $0.isNewline }),
      let url = URL(string: trimmed),
      let scheme = url.scheme?.lowercased()
    else {
      completion(false)
      return
    }

    switch scheme {
    case "https":
      guard let host = url.host, !host.isEmpty else {
        completion(false)
        return
      }
    case "tel", "sms":
      guard !trimmed.dropFirst(scheme.count + 1).isEmpty else {
        completion(false)
        return
      }
    default:
      completion(false)
      return
    }
    UIApplication.shared.open(url, options: [:]) { opened in
      Task { @MainActor in
        completion(opened)
      }
    }
  }

  private func activeTopController() -> UIViewController? {
    var current = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }?
      .windows
      .first { $0.isKeyWindow }?
      .rootViewController
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }

  private func configurePopover(for controller: UIActivityViewController, source: UIViewController) {
    if let popover = controller.popoverPresentationController {
      popover.sourceView = source.view
      popover.sourceRect = CGRect(
        x: source.view.bounds.midX,
        y: source.view.bounds.midY,
        width: 1,
        height: 1
      )
      popover.permittedArrowDirections = []
    }
  }

  private func presentShare(text: String) {
    guard let top = activeTopController() else { return }
    let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    configurePopover(for: controller, source: top)
    top.present(controller, animated: true)
  }

  private func sanitizePdfFilename(_ filename: String) -> String {
    let base = URL(fileURLWithPath: filename).lastPathComponent
    let cleaned = base.filter { ch in
      ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-" || ch == "_" || ch == ".")
    }
    if cleaned.isEmpty || cleaned == "." || cleaned == ".." {
      return "chairside-visit-prep.pdf"
    }
    return cleaned.lowercased().hasSuffix(".pdf") ? cleaned : "\(cleaned).pdf"
  }

  private func presentSharePdf(data: Data, filename: String) -> Bool {
    guard let top = activeTopController() else { return false }
    let safeName = sanitizePdfFilename(filename)
    let fileUrl = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
    do {
      try data.write(to: fileUrl, options: [.atomic])
    } catch {
      return false
    }
    let controller = UIActivityViewController(activityItems: [fileUrl], applicationActivities: nil)
    controller.completionWithItemsHandler = { _, _, _, _ in
      try? FileManager.default.removeItem(at: fileUrl)
    }
    configurePopover(for: controller, source: top)
    top.present(controller, animated: true)
    return true
  }

  private func presentPrint(html: String) {
    let info = UIPrintInfo(dictionary: nil)
    info.outputType = .general
    info.jobName = "Chairside Visit Prep"
    let printController = UIPrintInteractionController.shared
    printController.printInfo = info
    printController.printFormatter = UIMarkupTextPrintFormatter(markupText: html)
    printController.present(animated: true)
  }

  @objc private func handleVoiceOverChanged() {
    if UIAccessibility.isVoiceOverRunning {
      audioPlayer?.pause()
      synthesizer.stopSpeaking(at: .immediate)
    }
  }

  @objc private func handleAudioInterruption(_ notification: Notification) {
    audioPlayer?.pause()
  }
}
