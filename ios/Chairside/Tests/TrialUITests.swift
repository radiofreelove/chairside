import XCTest

/// TRIAL: finds out when the app stops on an iPad. This file leaves again.
@MainActor
final class TrialUITests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = false }

  /// The page under the sheet has a private field. The sheet has none.
  func testAboutClosesAfterSaving() throws {
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.saveOff)
    reader.expect(reader.field(ChairsideCopy.privateNoteLabel))
    reader.press(ChairsideCopy.dockAbout)
    reader.wait(2)
    reader.closeSheet()
    reader.expect(reader.button(ChairsideCopy.dockVisitPrep))
  }

  /// The sheet has one private field, and nothing to share or to print.
  func testAnEmptyVisitPrepCloses() throws {
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.dockVisitPrep)
    reader.wait(2)
    reader.closeSheet()
    reader.expect(reader.button(ChairsideCopy.dockVisitPrep))
  }

  /// Both have a private field, and there is something to share and to print.
  func testVisitPrepClosesAfterSaving() throws {
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.saveOff)
    reader.press(ChairsideCopy.dockVisitPrep)
    reader.wait(2)
    reader.closeSheet()
    reader.expect(reader.button(ChairsideCopy.dockVisitPrep))
  }

  /// Which button `Done` really is, and what a press on it does.
  func testWhatDoneDoes() throws {
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.saveOff)
    reader.press(ChairsideCopy.dockVisitPrep)
    reader.wait(2)
    print("TRIAL buttons \(reader.app.buttons.matching(NSPredicate(format: "label == %@", ChairsideCopy.sheetClose)).count)")
    print("TRIAL keyboards \(reader.app.keyboards.count)")
    print("TRIAL before\n\(reader.app.debugDescription)")
    reader.button(ChairsideCopy.sheetClose).tap()
    reader.wait(3)
    print("TRIAL state \(reader.app.state.rawValue) keyboards \(reader.app.keyboards.count)")
    print("TRIAL after\n\(reader.app.debugDescription)")
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = "After Done"
    picture.lifetime = .keepAlways
    add(picture)
  }
}
