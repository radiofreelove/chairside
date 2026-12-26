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

  func testStudyNotesOpenAndExplainAWord() throws {
    let reader = try AppUnderTest()
    let notes = reader.button(ChairsideCopy.layerTwoToggle)
    XCTAssertFalse(reader.text(ChairsideCopy.howItWorks).exists)
    reader.press("Disease-free survival")
    reader.expect(reader.button(ChairsideCopy.sheetClose))
    reader.closeSheet()
    reader.press(notes)
    reader.expect(reader.text(ChairsideCopy.howItWorks))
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
    let headline = second.headlines[0]
    second.expect(second.button(ChairsideCopy.saveOn))
    second.press(ChairsideCopy.dockVisitPrep)
    let saved = second.field(ChairsideCopy.visitQuestionLabel(headline: headline))
    second.expect(saved)
    XCTAssertEqual(saved.value as? String, question)
    second.press(ChairsideCopy.visitRemoveStory(headline: headline))
    second.expect(second.text(ChairsideCopy.visitRemoveConfirmQuestion))
    second.press(ChairsideCopy.visitKeepSaved)
    second.expectGone(second.text(ChairsideCopy.visitRemoveConfirmQuestion))
    second.expect(saved)

    second.press(ChairsideCopy.visitRemoveStory(headline: headline))
    second.press(ChairsideCopy.visitConfirmRemove)
    second.expect(second.text(ChairsideCopy.visitEmpty))
    second.expect(second.text(ChairsideCopy.visitRemoved(headline: headline)))

    second.press(ChairsideCopy.visitUndo)
    second.expect(saved)
    XCTAssertEqual(saved.value as? String, question)
  }

  /// Each saved story in visit prep exposes its own question field and remove button.
  func testVisitPrepNamesEachSavedStoryControl() throws {
    let reader = try AppUnderTest()
    let firstHeadline = reader.headlines[0]
    let secondHeadline = reader.headlines[1]
    reader.press(ChairsideCopy.saveOff)
    reader.expect(reader.button(ChairsideCopy.saveOn))
    reader.turn(to: 2)
    reader.press(ChairsideCopy.saveOff)
    reader.expect(reader.button(ChairsideCopy.saveOn))

    reader.press(ChairsideCopy.dockVisitPrep)
    let firstField = reader.field(ChairsideCopy.visitQuestionLabel(headline: firstHeadline))
    let secondField = reader.field(ChairsideCopy.visitQuestionLabel(headline: secondHeadline))
    let firstRemove = reader.button(ChairsideCopy.visitRemoveStory(headline: firstHeadline))
    let secondRemove = reader.button(ChairsideCopy.visitRemoveStory(headline: secondHeadline))
    reader.expect(firstField)
    reader.expect(secondField)
    reader.expect(firstRemove)
    reader.expect(secondRemove)

    reader.press(firstRemove)
    reader.expectGone(firstRemove)
    reader.expect(secondRemove)

    reader.press(secondRemove)
    reader.expect(reader.text(ChairsideCopy.visitEmpty))
  }

  /// While the keyboard is up, `Done` puts it away before it closes the sheet.
  func testNotesTypedInASheetStayThere() throws {
    let notes = "Ask how to sleep better"
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.dockVisitPrep)
    let field = reader.field(ChairsideCopy.visitNoteLabel)
    reader.expect(
      reader.text(ChairsideCopy.questionCount(count: 0, limit: ChairsideLimits.maxVisitNoteLength)))
    reader.press(field)
    field.typeText(notes)
    reader.expect(
      reader.text(
        ChairsideCopy.questionCount(count: notes.count, limit: ChairsideLimits.maxVisitNoteLength)))
    let keyboard = reader.app.keyboards.firstMatch
    reader.expect(keyboard)
    reader.press(ChairsideCopy.sheetClose)
    reader.expectGone(keyboard)
    // The keyboard of a large iPad can leave the sheet free, which then closes
    // at the first press.
    reader.wait(1)
    if field.exists { reader.closeSheet() }

    reader.press(ChairsideCopy.dockVisitPrep)
    reader.expect(field)
    XCTAssertEqual(field.value as? String, notes)
    reader.expect(
      reader.text(
        ChairsideCopy.questionCount(count: notes.count, limit: ChairsideLimits.maxVisitNoteLength)))
  }

  /// Typing past a private field's limit shows a trim notice that clears below the limit.
  func testPrivateFieldShowsAndClearsTrimNotice() throws {
    let reader = try AppUnderTest()
    reader.press(ChairsideCopy.saveOff)
    let field = reader.field(ChairsideCopy.privateNoteLabel)
    reader.press(field)
    let overLimit = String(repeating: "a", count: ChairsideLimits.maxQuestionLength + 1)
    field.typeText(overLimit)
    let notice = reader.text(ChairsideCopy.textTrimmed(limit: ChairsideLimits.maxQuestionLength))
    reader.expect(notice)
    reader.expect(
      reader.text(
        ChairsideCopy.questionCount(
          count: ChairsideLimits.maxQuestionLength, limit: ChairsideLimits.maxQuestionLength)))
    field.typeText(XCUIKeyboardKey.delete.rawValue)
    reader.expectGone(notice)
    reader.expect(
      reader.text(
        ChairsideCopy.questionCount(
          count: ChairsideLimits.maxQuestionLength - 1, limit: ChairsideLimits.maxQuestionLength)))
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

  /// iPadOS draws the buttons of a small window over its upper left corner. They
  /// sit lower when the window touches the top of the screen.
  func testTheButtonsOfAWindowCoverNoWords() throws {
    guard #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .pad else {
      throw XCTSkip("Only an iPad has windows with buttons.")
    }
    let reader = try AppUnderTest()
    // iPadOS remembers a small window, and every other test needs the whole screen.
    addTeardownBlock { @MainActor in reader.fillScreen() }

    func expectInSight(_ title: String, line: UInt = #line) {
      let words = reader.text(title)
      reader.expect(words, line: line)
      let buttons = reader.windowButtons
      XCTAssertFalse(
        words.frame.intersects(buttons), "\(title) at \(words.frame) is behind \(buttons)",
        line: line)
    }
    func expectAllInSight() {
      expectInSight(ChairsideCopy.mastheadTitle)
      reader.press(ChairsideCopy.dockAbout)
      expectInSight(ChairsideCopy.aboutTitle)
      reader.closeSheet()
      // Further down, the header is only a strip.
      reader.reveal(reader.button(ChairsideCopy.layerTwoToggle))
      expectInSight(ChairsideCopy.mastheadTitle)
    }
    reader.shrinkWindow()
    expectAllInSight()
    reader.pushWindowToTheTop()
    expectAllInSight()
  }

  func testTopicsNarrowTheEditionAndComeBack() throws {
    let reader = try AppUnderTest()
    let allLabel = ChairsideCopy.filterCountAccessibleMany(
      label: ChairsideCopy.filterAll, count: 6)
    let lungLabel = ChairsideCopy.filterCountAccessibleOne(label: CancerTag.lung.rawValue)
    let savedLabel = ChairsideCopy.filterCountAccessibleMany(
      label: ChairsideCopy.filterSaved, count: 0)

    reader.press(ChairsideCopy.dockFilter)
    reader.expect(reader.button(ChairsideCopy.filterDoneMany(count: 6)))
    XCTAssertEqual(reader.toggle(allLabel).value as? String, "1")
    reader.press(reader.toggle(lungLabel))
    XCTAssertEqual(reader.toggle(lungLabel).value as? String, "1")
    XCTAssertEqual(reader.toggle(allLabel).value as? String, "0")
    reader.expect(reader.button(ChairsideCopy.filterDoneOne))
    reader.closeSheet()
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 1)))
    reader.expect(reader.text(ChairsideCopy.filterBannerTopicsOne(topics: CancerTag.lung.rawValue)))

    reader.press(ChairsideCopy.dockFilterCount(count: 1))
    reader.press(reader.toggle(savedLabel))
    reader.expect(reader.button(ChairsideCopy.filterDoneSavedZero))
    reader.closeSheet()
    reader.expect(reader.text(ChairsideCopy.mastheadSaved))
    reader.expect(reader.text(ChairsideCopy.visitEmpty))
    reader.press(ChairsideCopy.backToToday)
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

  /// Removing the last or only saved story in Saved mode keeps the inline undo
  /// bar on the resting and notice pages and returns directly to the restored story.
  func testInlineUndoOnSavedRestingAndNoticePages() throws {
    let reader = try AppUnderTest()
    let firstHeadline = reader.headlines[0]
    let secondHeadline = reader.headlines[1]

    reader.press(ChairsideCopy.saveOff)
    reader.turn(to: 2)
    reader.press(ChairsideCopy.saveOff)

    reader.press(ChairsideCopy.dockFilter)
    let savedLabel = ChairsideCopy.filterCountAccessibleMany(
      label: ChairsideCopy.filterSaved, count: 2)
    reader.press(reader.toggle(savedLabel))
    reader.closeSheet()

    // Saved stories are ordered most-recently-saved first: secondHeadline at 1, firstHeadline at 2.
    reader.turn(to: 2, of: 2)
    reader.expect(reader.text(firstHeadline))
    reader.press(ChairsideCopy.saveOn)
    reader.expect(reader.text(ChairsideCopy.endCardSavedHeadline))
    reader.expect(reader.text(ChairsideCopy.visitRemoved(headline: firstHeadline)))

    reader.press(ChairsideCopy.visitUndo)
    reader.expect(reader.text(firstHeadline))
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 2, total: 2)))

    // Remove the last story again, step back to the remaining one, and remove it too.
    reader.press(ChairsideCopy.saveOn)
    reader.press(ChairsideCopy.dockPrevious)
    reader.expect(reader.text(secondHeadline))
    reader.press(ChairsideCopy.saveOn)
    reader.expect(reader.text(ChairsideCopy.visitEmpty))
    reader.expect(reader.text(ChairsideCopy.visitRemoved(headline: secondHeadline)))

    reader.press(ChairsideCopy.visitUndo)
    reader.expect(reader.text(secondHeadline))
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 1)))
  }

  /// Retracted-only Visit prep shows the exclusion notice while hiding Share
  /// and Print, keeps previously saved questions read-only on both Visit prep
  /// and the story page, and reveals Share and Print once a visit note exists.
  func testRetractedVisitPrepShowsNoticeAndLocksQuestion() throws {
    let question = "Saved before retraction"
    let first = try AppUnderTest()
    let headline = first.headlines[0]
    first.press(ChairsideCopy.saveOff)
    let field = first.field(ChairsideCopy.privateNoteLabel)
    first.press(field)
    field.typeText(question)
    first.closeSheet()
    first.app.terminate()

    let second = try AppUnderTest(answer: .retractedEdition, remembers: true)
    second.press(ChairsideCopy.dockVisitPrepRetractedOne)
    second.expect(second.text(ChairsideCopy.retractedSaved))
    second.expect(second.text(ChairsideCopy.retractedQuestionLabel))
    second.expect(second.text(question))
    XCTAssertFalse(second.field(ChairsideCopy.visitQuestionLabel(headline: headline)).exists)
    second.expect(second.text(ChairsideCopy.visitRetractedOnly))
    XCTAssertFalse(second.button(ChairsideCopy.visitShare).exists)
    XCTAssertFalse(second.button(ChairsideCopy.visitPrint).exists)

    let noteField = second.field(ChairsideCopy.visitNoteLabel)
    second.press(noteField)
    noteField.typeText("Bring blood work")
    if second.app.keyboards.firstMatch.exists {
      second.press(ChairsideCopy.sheetClose)
      second.wait(1)
    }
    if !noteField.exists {
      second.press(ChairsideCopy.dockVisitPrepRetractedOne)
    }
    second.expect(second.text(ChairsideCopy.visitRetractedExcluded))
    second.expect(second.button(ChairsideCopy.visitShare))
    second.expect(second.button(ChairsideCopy.visitPrint))

    // Removing the retracted story still asks for confirmation because it has a saved question.
    second.press(ChairsideCopy.visitRemoveStory(headline: headline))
    second.expect(second.text(ChairsideCopy.visitRemoveConfirmQuestion))
    second.press(ChairsideCopy.visitKeepSaved)

    // Jumping to the retracted story page shows the read-only question and no editable field.
    second.press(ChairsideCopy.visitReadStoryLabel(headline: headline))
    second.expect(second.text(ChairsideCopy.retractedSaved))
    second.expect(second.text(ChairsideCopy.retractedQuestionLabel))
    second.expect(second.text(question))
    XCTAssertFalse(second.field(ChairsideCopy.privateNoteLabel).exists)
  }

  /// Non-first pages in topic-filtered and Saved modes keep the mode banner and one-tap reset.
  func testFilteredAndSavedLaterPagesShowModeBanner() throws {
    let reader = try AppUnderTest()
    let breastLabel = ChairsideCopy.filterCountAccessibleOne(label: CancerTag.breast.rawValue)
    let lungLabel = ChairsideCopy.filterCountAccessibleOne(label: CancerTag.lung.rawValue)

    reader.press(ChairsideCopy.dockFilter)
    reader.press(reader.toggle(breastLabel))
    reader.press(reader.toggle(lungLabel))
    reader.closeSheet()

    reader.turn(to: 2, of: 2)
    reader.expect(
      reader.text(
        ChairsideCopy.filterBannerTopics(
          count: 2, topics: "\(CancerTag.breast.rawValue), \(CancerTag.lung.rawValue)")))
    reader.press(ChairsideCopy.filterClear)
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 6)))

    reader.press(ChairsideCopy.saveOff)
    reader.turn(to: 2)
    reader.press(ChairsideCopy.saveOff)
    reader.press(ChairsideCopy.dockFilter)
    let savedLabel = ChairsideCopy.filterCountAccessibleMany(
      label: ChairsideCopy.filterSaved, count: 2)
    reader.press(reader.toggle(savedLabel))
    reader.closeSheet()

    reader.turn(to: 2, of: 2)
    reader.expect(reader.text(ChairsideCopy.mastheadSaved))
    reader.expect(reader.text(ChairsideCopy.filterBannerSaved(count: 2)))
    reader.press(ChairsideCopy.backToToday)
    reader.expect(reader.text(ChairsideCopy.storyPosition(current: 1, total: 6)))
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
    reader.press(ChairsideCopy.layerTwoToggle)
    reader.reveal(reader.text(ChairsideCopy.whatsMissing))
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
