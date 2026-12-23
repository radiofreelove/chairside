import AVFoundation
import UIKit

/// Something that can read a story aloud.
@MainActor
protocol ReadingVoice: AnyObject {
  func read(_ lines: [String], whenDone: @escaping @MainActor () -> Void)
  func stop()
}

/// Reads aloud on the device.
@MainActor
final class SpeechController: NSObject, ReadingVoice {
  init(
    makeSynthesizer: @escaping @MainActor () -> AVSpeechSynthesizer = { AVSpeechSynthesizer() },
    isVoiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }
  ) {
    super.init()
  }

  func read(_ lines: [String], whenDone: @escaping @MainActor () -> Void) {}

  func stop() {}
}

extension SpeechController: AVSpeechSynthesizerDelegate {
  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {}

  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance
  ) {}
}
