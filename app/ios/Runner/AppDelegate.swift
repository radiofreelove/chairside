import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, AVSpeechSynthesizerDelegate {
  private let channelName = "com.readchairside.app/clinic_tools"
  private var clinicChannel: FlutterMethodChannel?
  private let speechSynthesizer = AVSpeechSynthesizer()
  private var currentUtterance: AVSpeechUtterance?
  private var lifecycleObservers: [NSObjectProtocol] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    speechSynthesizer.delegate = self
    registerLifecycleObservers()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    speechSynthesizer.delegate = self
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ChairsideClinicTools") {
      let channel = FlutterMethodChannel(
        name: channelName,
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleMethodCall(call, result: result)
      }
      clinicChannel = channel
    }
  }

  deinit {
    for observer in lifecycleObservers {
      NotificationCenter.default.removeObserver(observer)
    }
    lifecycleObservers.removeAll()
  }

  private func registerLifecycleObservers() {
    if !lifecycleObservers.isEmpty {
      return
    }
    let names: [Notification.Name] = [
      UIApplication.willResignActiveNotification,
      UIApplication.didEnterBackgroundNotification,
    ]
    for name in names {
      let token = NotificationCenter.default.addObserver(
        forName: name,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        self?.stopSpeechInternal(notifyFlutter: true)
      }
      lifecycleObservers.append(token)
    }
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "shareText":
      let args = call.arguments as? [String: Any]
      let text = (args?["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let subject = (args?["subject"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else {
        result(false)
        return
      }
      DispatchQueue.main.async { [weak self] in
        self?.presentShareSheet(text: text, subject: subject, result: result)
      }

    case "isTtsAvailable":
      result(true)

    case "speak":
      let args = call.arguments as? [String: Any]
      let text = (args?["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      guard !text.isEmpty else {
        result(false)
        return
      }
      DispatchQueue.main.async { [weak self] in
        self?.speakInternal(text: text, result: result)
      }

    case "stopSpeech":
      DispatchQueue.main.async { [weak self] in
        self?.stopSpeechInternal(notifyFlutter: false)
        result(true)
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
    let keyWindow = scenes
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
      ?? scenes.first?.windows.first
    var current = keyWindow?.rootViewController
    while let presented = current?.presentedViewController {
      current = presented
    }
    return current
  }

  private func presentShareSheet(
    text: String,
    subject: String,
    result: @escaping FlutterResult
  ) {
    guard let presenter = topViewController() else {
      result(false)
      return
    }
    let controller = UIActivityViewController(
      activityItems: [text],
      applicationActivities: nil
    )
    if !subject.isEmpty {
      controller.setValue(subject, forKey: "subject")
    }
    if let popover = controller.popoverPresentationController {
      popover.sourceView = presenter.view
      popover.sourceRect = CGRect(
        x: presenter.view.bounds.midX,
        y: presenter.view.bounds.midY,
        width: 1,
        height: 1
      )
      popover.permittedArrowDirections = []
    }
    presenter.present(controller, animated: true) {
      result(true)
    }
  }

  private func speakInternal(text: String, result: @escaping FlutterResult) {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    try? session.setActive(true)

    let utterance = AVSpeechUtterance(string: text)
    utterance.rate = 0.46
    utterance.pitchMultiplier = 1.0
    utterance.voice =
      AVSpeechSynthesisVoice(language: Locale.current.identifier)
      ?? AVSpeechSynthesisVoice(language: "en-US")

    currentUtterance = utterance
    if speechSynthesizer.isSpeaking {
      speechSynthesizer.stopSpeaking(at: .immediate)
    }
    speechSynthesizer.speak(utterance)
    result(true)
  }

  private func stopSpeechInternal(notifyFlutter: Bool) {
    let wasActive = currentUtterance != nil || speechSynthesizer.isSpeaking
    currentUtterance = nil
    if speechSynthesizer.isSpeaking {
      speechSynthesizer.stopSpeaking(at: .immediate)
    }
    try? AVAudioSession.sharedInstance().setActive(
      false,
      options: [.notifyOthersOnDeactivation]
    )
    if notifyFlutter && wasActive {
      clinicChannel?.invokeMethod("onSpeechFinished", arguments: nil)
    }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer,
    didFinish utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, utterance === self.currentUtterance else { return }
      self.currentUtterance = nil
      try? AVAudioSession.sharedInstance().setActive(
        false,
        options: [.notifyOthersOnDeactivation]
      )
      self.clinicChannel?.invokeMethod("onSpeechFinished", arguments: nil)
    }
  }

  func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer,
    didCancel utterance: AVSpeechUtterance
  ) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self, utterance === self.currentUtterance else { return }
      self.currentUtterance = nil
      try? AVAudioSession.sharedInstance().setActive(
        false,
        options: [.notifyOthersOnDeactivation]
      )
      self.clinicChannel?.invokeMethod("onSpeechFinished", arguments: nil)
    }
  }
}
