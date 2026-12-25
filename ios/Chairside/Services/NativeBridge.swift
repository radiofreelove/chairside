import AVFoundation
import UIKit

/// Something that can read a story aloud.
@MainActor
protocol ReadingVoice: AnyObject {
  /// Reads `lines` one after another.
  ///
  /// Calls `whenDone` when the last word was read or something other than
  /// `stop()` ended the reading.
  func read(_ lines: [String], whenDone: @escaping @MainActor () -> Void)

  /// Pauses reading at a word boundary.
  func pause()

  /// Resumes reading from where it paused.
  func resume()

  /// Falls silent at once.
  func stop()
}

/// Reads aloud with the voices that are on the device.
///
/// No text and no sound leaves the device. It yields to VoiceOver, because two
/// voices at once help nobody. The screen stays on while it reads and sleeps
/// normally while paused: a locked device would cut an active sentence in half.
/// Everything runs on the main actor, and the synthesizer's own thread only
/// hands over which line ended.
@MainActor
final class SpeechController: NSObject, ReadingVoice {
  private let makeSynthesizer: @MainActor () -> AVSpeechSynthesizer
  private let isVoiceOverRunning: @MainActor () -> Bool
  private var whenDone: (@MainActor () -> Void)?

  /// The lines of this reading that have not ended.
  private var lines: [AVSpeechUtterance] = [] {
    didSet { updateIdleTimer() }
  }

  /// Whether the current reading is paused at a word boundary.
  private var isPaused = false {
    didSet { updateIdleTimer() }
  }

  private lazy var synthesizer: AVSpeechSynthesizer = {
    let synthesizer = makeSynthesizer()
    // The system lowers other sound while it reads, and raises it afterward.
    synthesizer.usesApplicationAudioSession = false
    synthesizer.delegate = self
    return synthesizer
  }()

  /// Creates a controller. Tests pass a synthesizer that stays quiet.
  init(
    makeSynthesizer: @escaping @MainActor () -> AVSpeechSynthesizer = { AVSpeechSynthesizer() },
    isVoiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }
  ) {
    self.makeSynthesizer = makeSynthesizer
    self.isVoiceOverRunning = isVoiceOverRunning
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(voiceOverChanged),
      name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
  }

  func read(_ lines: [String], whenDone: @escaping @MainActor () -> Void) {
    stop()
    guard !lines.isEmpty, !isVoiceOverRunning() else { return whenDone() }
    self.whenDone = whenDone
    isPaused = false
    self.lines = lines.map { Self.utterance(of: $0) }
    for line in self.lines { synthesizer.speak(line) }
  }

  func pause() {
    guard !lines.isEmpty, !isPaused else { return }
    guard synthesizer.pauseSpeaking(at: .word) else {
      let tellReader = whenDone
      stop()
      tellReader?()
      return
    }
    isPaused = true
  }

  func resume() {
    guard !lines.isEmpty, isPaused else { return }
    guard !isVoiceOverRunning(), synthesizer.continueSpeaking() else {
      let tellReader = whenDone
      stop()
      tellReader?()
      return
    }
    isPaused = false
  }

  func stop() {
    guard !lines.isEmpty else { return }
    isPaused = false
    lines = []
    whenDone = nil
    synthesizer.stopSpeaking(at: .immediate)
  }

  private func updateIdleTimer() {
    UIApplication.shared.isIdleTimerDisabled = !lines.isEmpty && !isPaused
  }

  /// Takes note that a line ended. A line of an earlier reading changes nothing.
  private func end(_ line: AVSpeechUtterance) {
    guard lines.contains(where: { $0 === line }) else { return }
    lines.removeAll { $0 === line }
    guard lines.isEmpty else { return }
    isPaused = false
    let tellReader = whenDone
    whenDone = nil
    tellReader?()
  }

  @objc private func voiceOverChanged() {
    guard isVoiceOverRunning(), !lines.isEmpty else { return }
    let tellReader = whenDone
    stop()
    tellReader?()
  }

  private static func utterance(of line: String) -> AVSpeechUtterance {
    let utterance = AVSpeechUtterance(string: line)
    utterance.prefersAssistiveTechnologySettings = true
    utterance.postUtteranceDelay = 0.35
    // The stories are in English, whatever language the device uses.
    let language = AVSpeechSynthesisVoice.currentLanguageCode()
    utterance.voice = AVSpeechSynthesisVoice(
      language: language.hasPrefix("en") ? language : "en-US")
    return utterance
  }
}

extension SpeechController: AVSpeechSynthesizerDelegate {
  /// A line on its way to the main actor, where it is only compared.
  private struct EndedLine: @unchecked Sendable {
    let utterance: AVSpeechUtterance
  }

  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    handOver(utterance)
  }

  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance
  ) {
    handOver(utterance)
  }

  nonisolated private func handOver(_ utterance: AVSpeechUtterance) {
    let ended = EndedLine(utterance: utterance)
    Task { @MainActor in end(ended.utterance) }
  }
}

/// Prints one page with the system's own print sheet.
///
/// The page goes only to the printer that the reader chooses.
@MainActor
enum PagePrinter {
  /// Offers to print `html`. On an iPad the sheet points at `button`.
  static func printPage(_ html: String, named name: String, from button: UIView?) {
    let formatter = UIMarkupTextPrintFormatter(markupText: html)
    formatter.perPageContentInsets = UIEdgeInsets(top: 54, left: 54, bottom: 54, right: 54)
    let info = UIPrintInfo.printInfo()
    info.jobName = name
    let controller = UIPrintInteractionController.shared
    controller.printInfo = info
    controller.printFormatter = formatter
    if UIDevice.current.userInterfaceIdiom == .pad, let button {
      controller.present(from: button.bounds, in: button, animated: true)
    } else {
      controller.present(animated: true)
    }
  }
}
