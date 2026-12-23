import UIKit
import XCTest

/// TRIAL: finds out why `Done` leaves a sheet open on an iPad once a private
/// field stands on the page below. This file leaves again.
@MainActor
final class TrialDoneTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  func testA() throws { try close("as it is") }
  func testB() throws { try close("always-dismiss") }
  func testC() throws { try close("plain") }
  func testD() throws { try close("same-regions") }
  func testE() throws { try close("large") }

  private func close(_ variant: String) throws {
    AppUnderTest.trialVariant = variant
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.saveOff)
    reader.wait(1)
    print("TRIAL \(variant): \(reader.app.keyboards.count) keyboards after saving")
    for sheet in [ChairsideCopy.dockAbout, ChairsideCopy.dockVisitPrep] {
      reader.press(sheet)
      reader.wait(2)
      let done = reader.button(ChairsideCopy.sheetClose)
      print("TRIAL \(variant), \(sheet): \(done.frame), can be pressed: \(done.isHittable)")
      done.tap()
      reader.wait(3)
      if !done.exists {
        print("TRIAL \(variant), \(sheet): CLOSED at once")
        continue
      }
      let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
      picture.name = "\(variant), \(sheet)"
      picture.lifetime = .keepAlways
      add(picture)
      done.tap()
      reader.wait(2)
      if !done.exists {
        print("TRIAL \(variant), \(sheet): CLOSED by a second press")
        continue
      }
      done.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.2)).tap()
      reader.wait(2)
      if !done.exists {
        print("TRIAL \(variant), \(sheet): CLOSED by a press at its upper left end")
        continue
      }
      reader.app.windows.firstMatch
        .coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
      reader.wait(2)
      print("TRIAL \(variant), \(sheet): \(done.exists ? "STAYS" : "CLOSED by a press beside it")")
      if done.exists { return }
    }
  }
}
