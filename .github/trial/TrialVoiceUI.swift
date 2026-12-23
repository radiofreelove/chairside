#if HAS_VOICEOVER
  import XCTest

  /// TRIAL: lets VoiceOver read the app aloud. This file leaves again.
  @available(iOS 27.0, *)
  @MainActor
  final class TrialVoiceTests: XCTestCase {
    private let voice = XCUIDevice.shared.voiceOverService

    override func setUp() async throws { continueAfterFailure = true }

    override func tearDown() async throws { try? voice.disable() }

    func testAPageFromTopToBottom() throws {
      let reader = try AppUnderTest()
      reader.expect(reader.button(ChairsideCopy.listenOff))
      try voice.enable()
      reader.wait(3)
      say("start", at: 0) { try voice.currentSpeech() }
      for step in 1...45 { say("page 1 forward", at: step) { try voice.moveForward() } }
      for step in 1...6 { say("page 1 back", at: step) { try voice.moveBackward() } }
      print("TRIAL VOICE \(voice.debugDescription)")
    }

    func testWhereTheVoiceLandsWhenAPageHasTurned() throws {
      let reader = try AppUnderTest()
      reader.expect(reader.button(ChairsideCopy.listenOff))
      try voice.enable()
      reader.wait(3)
      say("start", at: 0) { try voice.currentSpeech() }
      let next = reader.button(ChairsideCopy.dockNext)
      next.tap()
      reader.wait(2)
      say("after one tap", at: 0) { try voice.currentSpeech() }
      next.doubleTap()
      reader.wait(3)
      say("after two taps", at: 0) { try voice.currentSpeech() }
      for step in 1...12 { say("page 2 forward", at: step) { try voice.moveForward() } }
      for step in 1...16 { say("page 2 back", at: step) { try voice.moveBackward() } }
    }

    func testASheet() throws {
      let reader = try AppUnderTest()
      reader.press(ChairsideCopy.saveOff)
      reader.press(ChairsideCopy.dockVisitPrep)
      reader.expect(reader.button(ChairsideCopy.sheetClose))
      try voice.enable()
      reader.wait(3)
      say("start", at: 0) { try voice.currentSpeech() }
      for step in 1...20 { say("visit prep forward", at: step) { try voice.moveForward() } }
      for step in 1...24 { say("visit prep back", at: step) { try voice.moveBackward() } }
    }

    private func say(
      _ name: String, at step: Int, _ move: () throws -> XCUIVoiceOverService.Output
    ) {
      do {
        print("TRIAL VOICE \(name) \(step): \(try move().utterance)")
      } catch {
        print("TRIAL VOICE \(name) \(step): nothing, \(error)")
      }
    }
  }
#endif
