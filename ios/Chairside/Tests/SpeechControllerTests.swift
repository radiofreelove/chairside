import AVFoundation
import UIKit
import XCTest

@testable import Chairside

/// A synthesizer that stays quiet and writes down what it was given.
private final class QuietSynthesizer: AVSpeechSynthesizer, @unchecked Sendable {
  private(set) var queue: [AVSpeechUtterance] = []
  private(set) var pauseBoundaries: [AVSpeechBoundary] = []
  private(set) var resumes = 0
  private(set) var stops = 0
  var canPause = true
  var canResume = true

  override func speak(_ utterance: AVSpeechUtterance) { queue.append(utterance) }

  override func pauseSpeaking(at boundary: AVSpeechBoundary) -> Bool {
    pauseBoundaries.append(boundary)
    return canPause
  }

  override func continueSpeaking() -> Bool {
    resumes += 1
    return canResume
  }

  override func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
    stops += 1
    return true
  }
}

/// Reading aloud on the device.
@MainActor
final class SpeechControllerTests: XCTestCase {
  private let synthesizer = QuietSynthesizer()
  private var isVoiceOverRunning = false
  private var timesDone = 0

  private func makeController() -> SpeechController {
    SpeechController(
      makeSynthesizer: { [synthesizer] in synthesizer },
      isVoiceOverRunning: { [unowned self] in self.isVoiceOverRunning })
  }

  private func finish(_ utterance: AVSpeechUtterance, with controller: SpeechController) async {
    controller.speechSynthesizer(synthesizer, didFinish: utterance)
    await settle()
  }

  /// Lets everything run that was sent to the main actor.
  private func settle() async {
    for _ in 0..<5 { await Task.yield() }
  }

  func testEachLineIsOneBreathInEnglish() {
    let controller = makeController()
    controller.read(["A headline", "Why it matters. Because."]) {}
    XCTAssertEqual(
      synthesizer.queue.map(\.speechString), ["A headline", "Why it matters. Because."])
    for utterance in synthesizer.queue {
      XCTAssertTrue(utterance.prefersAssistiveTechnologySettings)
      XCTAssertTrue(utterance.voice?.language.hasPrefix("en") ?? true)
    }
    XCTAssertFalse(synthesizer.usesApplicationAudioSession)
  }

  func testItSaysOnceThatItIsDone() async {
    let controller = makeController()
    controller.read(["One", "Two"]) { self.timesDone += 1 }
    await finish(synthesizer.queue[0], with: controller)
    XCTAssertEqual(timesDone, 0)
    await finish(synthesizer.queue[1], with: controller)
    XCTAssertEqual(timesDone, 1)
    await finish(synthesizer.queue[1], with: controller)
    XCTAssertEqual(timesDone, 1)
  }

  func testStoppingIsImmediateAndSaysNothing() async {
    let controller = makeController()
    controller.read(["One", "Two"]) { self.timesDone += 1 }
    controller.stop()
    XCTAssertEqual(synthesizer.stops, 1)
    controller.speechSynthesizer(synthesizer, didCancel: synthesizer.queue[0])
    await settle()
    XCTAssertEqual(timesDone, 0)
  }

  func testALateGoodbyeDoesNotEndTheNextReading() async {
    let controller = makeController()
    controller.read(["Old"]) { XCTFail("It was stopped") }
    controller.stop()
    controller.read(["New"]) { self.timesDone += 1 }
    controller.speechSynthesizer(synthesizer, didCancel: synthesizer.queue[0])
    await settle()
    XCTAssertEqual(timesDone, 0)
    await finish(synthesizer.queue[1], with: controller)
    XCTAssertEqual(timesDone, 1)
  }

  func testTheScreenStaysOnWhileItReads() async {
    let controller = makeController()
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
    controller.read(["One"]) {}
    XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)
    controller.stop()
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)

    controller.read(["Two"]) {}
    XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)
    await finish(synthesizer.queue[1], with: controller)
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
  }

  func testItYieldsToVoiceOver() async {
    let controller = makeController()
    controller.read(["One"]) { self.timesDone += 1 }
    isVoiceOverRunning = true
    NotificationCenter.default.post(
      name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
    await settle()
    XCTAssertEqual(synthesizer.stops, 1)
    XCTAssertEqual(timesDone, 1)

    controller.read(["Two"]) { self.timesDone += 1 }
    XCTAssertEqual(synthesizer.queue.count, 1, "Two voices at once help nobody")
    XCTAssertEqual(timesDone, 2)
  }

  func testAReadingThatTheSystemEndsIsOver() async {
    let controller = makeController()
    controller.read(["One", "Two"]) { self.timesDone += 1 }
    for utterance in synthesizer.queue {
      controller.speechSynthesizer(synthesizer, didCancel: utterance)
    }
    await settle()
    XCTAssertEqual(timesDone, 1)
  }

  func testPauseAndResumeToggleTheIdleTimerAtWordBoundaries() {
    let controller = makeController()
    controller.read(["One", "Two"]) { self.timesDone += 1 }
    XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)

    controller.pause()
    XCTAssertEqual(synthesizer.pauseBoundaries, [.word])
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)

    // Pausing again while paused does nothing.
    controller.pause()
    XCTAssertEqual(synthesizer.pauseBoundaries, [.word])

    controller.resume()
    XCTAssertEqual(synthesizer.resumes, 1)
    XCTAssertTrue(UIApplication.shared.isIdleTimerDisabled)

    // Resuming again while already speaking does nothing.
    controller.resume()
    XCTAssertEqual(synthesizer.resumes, 1)

    controller.stop()
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
    XCTAssertEqual(timesDone, 0)
  }

  func testSystemCancellationWhilePausedEndsCleanly() async {
    let controller = makeController()
    controller.read(["One", "Two"]) { self.timesDone += 1 }
    controller.pause()
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)

    for utterance in synthesizer.queue {
      controller.speechSynthesizer(synthesizer, didCancel: utterance)
    }
    await settle()

    XCTAssertEqual(timesDone, 1)
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
    // Subsequent resume after cancellation is a no-op.
    controller.resume()
    XCTAssertEqual(synthesizer.resumes, 0)
  }

  func testFailedResumeFallsBackToIdleCleanly() {
    let controller = makeController()
    controller.read(["One"]) { self.timesDone += 1 }
    controller.pause()
    synthesizer.canResume = false

    controller.resume()

    XCTAssertEqual(synthesizer.resumes, 1)
    XCTAssertEqual(synthesizer.stops, 1)
    XCTAssertEqual(timesDone, 1)
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
  }

  func testVoiceOverTurningOnWhilePausedStopsSpeech() async {
    let controller = makeController()
    controller.read(["One"]) { self.timesDone += 1 }
    controller.pause()
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)

    isVoiceOverRunning = true
    NotificationCenter.default.post(
      name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
    await settle()

    XCTAssertEqual(synthesizer.stops, 1)
    XCTAssertEqual(timesDone, 1)
    XCTAssertFalse(UIApplication.shared.isIdleTimerDisabled)
  }
}
