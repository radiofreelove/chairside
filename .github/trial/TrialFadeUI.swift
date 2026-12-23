import UIKit
import XCTest

/// TRIAL: types on a page and in a sheet on a device that prefers cross-fades,
/// and looks whether everything comes back. This file leaves again.
@MainActor
final class TrialFadeTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  func testDoneAfterTyping() throws {
    print(
      "TRIAL fades: \(UIAccessibility.prefersCrossFadeTransitions), "
        + "less motion: \(UIAccessibility.isReduceMotionEnabled)")
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.saveOff)
    type(on: "the page", in: reader)
    if reader.button(ChairsideCopy.dockVisitPrep).exists {
      reader.press(ChairsideCopy.dockVisitPrep)
      reader.wait(2)
      type(on: "the sheet", in: reader)
      reader.button(ChairsideCopy.sheetClose).tap()
      reader.wait(3)
      tell("after closing the sheet", reader)
    }
  }

  private func type(on place: String, in reader: AppUnderTest) {
    let field = reader.field(ChairsideCopy.privateNoteLabel)
    reader.press(field)
    field.typeText("A question")
    reader.wait(1)
    tell("typing on \(place)", reader)
    reader.button(ChairsideCopy.sheetClose).tap()
    reader.wait(3)
    tell("after Done on \(place)", reader)
  }

  private func tell(_ moment: String, _ reader: AppUnderTest) {
    let done = reader.button(ChairsideCopy.sheetClose)
    let next = reader.button(ChairsideCopy.dockNext)
    print(
      "TRIAL \(moment): Done \(done.exists ? "\(done.frame)" : "gone"), "
        + "Next story \(next.exists ? "\(next.frame)" : "gone"), "
        + "\(reader.app.keyboards.count) keyboards")
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = moment
    picture.lifetime = .keepAlways
    add(picture)
  }
}
