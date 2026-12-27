import AVFoundation
import CoreHaptics
import Flutter
import Foundation
import MediaPlayer
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioPlayer: AVAudioPlayer?
  private let synthesizer = AVSpeechSynthesizer()
  private var hapticEngine: CHHapticEngine?
  private var channel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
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
      let intensity = (args?["intensityMilli"] as? Int ?? 500)
      result(startBreathHaptic(intensityMilli: intensity))
    case "hapticStop":
      hapticEngine?.stop(completionHandler: nil)
      result(true)
    case "share":
      let args = call.arguments as? [String: Any]
      let text = args?["text"] as? String ?? ""
      presentShare(text: text)
      result(true)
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

  private func playAudio(at path: String, title: String) -> Bool {
    guard !UIAccessibility.isVoiceOverRunning else { return false }
    let url = URL(fileURLWithPath: path)
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(
        .playback,
        mode: .spokenAudio,
        options: [.interruptSpokenAudioAndMixWithOthers]
      )
      try session.setActive(true)
      let player = try AVAudioPlayer(contentsOf: url)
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

  private func startBreathHaptic(intensityMilli: Int) -> Bool {
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return false }
    do {
      if hapticEngine == nil {
        hapticEngine = try CHHapticEngine()
      }
      try hapticEngine?.start()
      let value = max(0.2, min(0.85, Float(intensityMilli) / 1000.0))
      let event = CHHapticEvent(
        eventType: .hapticContinuous,
        parameters: [
          CHHapticEventParameter(parameterID: .hapticIntensity, value: value),
          CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
        ],
        relativeTime: 0,
        duration: 2.0
      )
      let pattern = try CHHapticPattern(events: [event], parameters: [])
      let player = try hapticEngine?.makePlayer(with: pattern)
      try player?.start(atTime: 0)
      return true
    } catch {
      return false
    }
  }

  private func activeRootController() -> UIViewController? {
    return UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }?
      .windows
      .first { $0.isKeyWindow }?
      .rootViewController
  }

  private func presentShare(text: String) {
    guard let root = activeRootController() else { return }
    let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    controller.popoverPresentationController?.sourceView = root.view
    root.present(controller, animated: true)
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
