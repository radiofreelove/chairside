import UIKit
import XCTest

/// Walks through the app the way a reader does.
@MainActor
final class ReaderJourneyTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = false }

  func testButtonsAloneLeadToTheEndAndBack() throws {
    let reader = try AppUnderTest()
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 6)))
    XCTAssertFalse(reader.button(ChairsideCopy.dockPrevious).exists)

    for story in 2...6 { reader.turn(to: story) }
    reader.press(ChairsideCopy.dockPrevious)
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 5, total: 6)))
    reader.turn(to: 6)

    reader.press(ChairsideCopy.dockNext)
    reader.expect(reader.text(ChairsideCopy.railEnd))
    reader.expect(reader.text(ChairsideCopy.endCardHeadline))
    XCTAssertFalse(reader.button(ChairsideCopy.dockNext).exists)

    reader.press(ChairsideCopy.dockTop)
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 6)))
  }

  func testAPageReadsFromItsNameToTheWayOn() throws {
    let reader = try AppUnderTest()
    reader.expect(reader.button(ChairsideCopy.listenOff))
    let heard = try reader.heard()
    let expected = [
      ChairsideCopy.mastheadTitle, "Friday, 15 January", ChairsideCopy.mastheadPresenceLine,
      ChairsideCopy.mastheadDisclaimer, ChairsideCopy.storyPosition(current: 1, total: 6),
      "Strong evidence, step 3 of 4", ChairsideCopy.listenOff, ChairsideCopy.saveOff,
      ChairsideCopy.nodOff, ChairsideCopy.layerTwoToggle, ChairsideCopy.verificationFooter,
      ChairsideCopy.dockFilter, ChairsideCopy.dockComfort, ChairsideCopy.dockVisitPrep,
      ChairsideCopy.dockAbout, ChairsideCopy.dockNext,
    ]
    let met = heard.filter(expected.contains)
    if met != expected {
      // The whole tree shows why.
      for line in reader.app.debugDescription.split(separator: "\n") { print("COMPLAINT \(line)") }
    }
    XCTAssertEqual(met, expected)
  }

  func testStudyNotesOpenAndExplainAWord() throws {
    let reader = try AppUnderTest()
    let notes = reader.any(ChairsideCopy.layerTwoToggle)
    XCTAssertFalse(reader.text(ChairsideCopy.howItWorks).exists)
    reader.press(notes)
    reader.expect(reader.text(ChairsideCopy.howItWorks))
    reader.press("Disease-free survival")
    reader.expect(reader.button(ChairsideCopy.sheetClose))
    reader.closeSheet()
    reader.press(notes)
    reader.expectGone(reader.text(ChairsideCopy.howItWorks))
  }

  func testAPrivateQuestionIsThereAtTheNextVisit() throws {
    let question = "Could a program like this fit around my scans?"
    let first = try AppUnderTest()
    first.press(ChairsideCopy.saveOff)
    let field = first.field(ChairsideCopy.privateNoteLabel)
    first.press(field)
    field.typeText(question)
    first.expect(
      first.text(ChairsideCopy.questionCount(count: question.count, limit: 280)))
    // `Done` stands above the keyboard and puts it away.
    first.closeSheet()
    first.expect(first.button(ChairsideCopy.dockVisitPrep))
    first.app.terminate()

    let second = try AppUnderTest(remembers: true)
    second.expect(second.button(ChairsideCopy.saveOn))
    second.press(ChairsideCopy.dockVisitPrep)
    let saved = second.field(ChairsideCopy.privateNoteLabel)
    second.expect(saved)
    XCTAssertEqual(saved.value as? String, question)
    second.press(ChairsideCopy.visitRemove)
    second.expect(second.text(ChairsideCopy.visitEmpty))
  }

  /// A saved story brings a field onto the page below the sheets.
  func testEverySheetClosesOverAPageWithAField() throws {
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.saveOff)
    reader.expect(reader.field(ChairsideCopy.privateNoteLabel))
    let sheets = [
      ChairsideCopy.dockFilter, ChairsideCopy.dockComfort, ChairsideCopy.dockVisitPrep,
      ChairsideCopy.dockAbout,
    ]
    for sheet in sheets {
      reader.press(sheet)
      reader.closeSheet()
    }
  }

  func testTopicsNarrowTheEditionAndComeBack() throws {
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.dockFilter)
    XCTAssertEqual(reader.toggle(ChairsideCopy.filterAll).value as? String, "1")
    reader.press(reader.toggle(CancerTag.lung.rawValue))
    XCTAssertEqual(reader.toggle(CancerTag.lung.rawValue).value as? String, "1")
    XCTAssertEqual(reader.toggle(ChairsideCopy.filterAll).value as? String, "0")
    reader.closeSheet()
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 1)))

    reader.press(ChairsideCopy.dockFilter)
    reader.press(reader.toggle(ChairsideCopy.filterSaved))
    reader.closeSheet()
    reader.expect(reader.text(ChairsideCopy.visitEmpty))
    reader.press(ChairsideCopy.filterClear)
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 6)))
  }

  func testComfortChoicesApplyAtOnce() throws {
    let reader = try AppUnderTest()
    reader.turn(to: 2)
    let footer = reader.text(ChairsideCopy.verificationFooter)
    let before = footer.frame.height

    reader.press(ChairsideCopy.dockComfort)
    XCTAssertTrue(reader.button(ChairsideCopy.textStandard).isSelected)
    reader.press(ChairsideCopy.textLargest)
    XCTAssertTrue(reader.button(ChairsideCopy.textLargest).isSelected)
    XCTAssertFalse(reader.button(ChairsideCopy.textStandard).isSelected)
    reader.press(ChairsideCopy.handLeft)
    reader.closeSheet()

    XCTAssertGreaterThan(footer.frame.height, before * 1.3)
    XCTAssertLessThan(
      reader.button(ChairsideCopy.dockNext).frame.minX,
      reader.button(ChairsideCopy.dockPrevious).frame.minX)
  }

  func testWithoutAConnectionTheAppSaysSoAndOffersToTryAgain() throws {
    let reader = try AppUnderTest(answer: .offline)
    reader.expect(reader.text(ChairsideCopy.offlineEmpty))
    XCTAssertTrue(reader.button(ChairsideCopy.retry).isHittable)
    XCTAssertFalse(reader.button(ChairsideCopy.dockNext).exists)
  }

  func testAFileThatNobodySignedIsNeverShown() throws {
    let reader = try AppUnderTest(answer: .nonsense)
    reader.expect(reader.text(ChairsideCopy.verifyFailed))
    XCTAssertFalse(reader.button(ChairsideCopy.dockNext).exists)
  }
}

/// Takes the five pictures for the App Store on the device that runs the test.
@MainActor
final class StoreScreenshotTests: XCTestCase {
  override func setUp() async throws {
    continueAfterFailure = false
    guard AppUnderTest.machine["CHAIRSIDE_STORE"] != nil else {
      throw XCTSkip("Only the sizes for the App Store take pictures.")
    }
  }

  func testFiveScenes() throws {
    let reader = try AppUnderTest()
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 6)))
    take("1-first-story")

    reader.press(ChairsideCopy.saveOff)
    reader.press(reader.any(ChairsideCopy.layerTwoToggle))
    reader.reveal(reader.text(ChairsideCopy.glossaryHeading))
    take("2-study-notes")

    reader.press(ChairsideCopy.dockVisitPrep)
    reader.expect(reader.button(ChairsideCopy.visitShare))
    take("3-visit-prep")
    reader.closeSheet()

    reader.press(ChairsideCopy.dockComfort)
    reader.press(ChairsideCopy.lookEvening)
    take("4-comfort")
    reader.closeSheet()

    for story in 2...6 { reader.turn(to: story) }
    reader.press(ChairsideCopy.dockNext)
    reader.expect(reader.text(ChairsideCopy.endCardHeadline))
    take("5-rest")
  }

  private func take(_ name: String) {
    // Whatever was moving has to come to rest first.
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
    // The store takes a picture only in the exact size of the screen.
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
  }
}
