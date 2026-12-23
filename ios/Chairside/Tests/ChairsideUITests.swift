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

/// Runs Apple's own accessibility audit on every screen, in both looks.
///
/// A complaint does not end a test. All of them are listed when it is over, each
/// with a picture of the part of the screen that it is about.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
  private var complaints: [String] = []

  override func setUp() async throws { continueAfterFailure = false }

  func testSmallText() throws { try auditEverything(at: .small) }

  func testStandardText() throws { try auditEverything(at: .large) }

  func testLargeText() throws { try auditEverything(at: .extraExtraExtraLarge) }

  func testAccessibilityText() throws { try auditEverything(at: .accessibilityLarge) }

  /// The device's largest text times the reader's own 1.4, which stops at 3.1.
  func testTheLargestText() throws {
    try auditEverything(at: .accessibilityExtraExtraExtraLarge) { reader in
      reader.press(ChairsideCopy.dockComfort)
      reader.press(ChairsideCopy.textLargest)
      reader.closeSheet()
    }
  }

  private func auditEverything(
    at size: UIContentSizeCategory, preparing prepare: (AppUnderTest) -> Void = { _ in }
  ) throws {
    let reader = try AppUnderTest(textSize: size)
    prepare(reader)
    try audit("First story", in: reader)

    reader.press(ChairsideCopy.dockAbout)
    try audit("About", in: reader)
    reader.closeSheet()

    reader.press(ChairsideCopy.dockFilter)
    try audit("Filter", in: reader)
    reader.closeSheet()

    reader.press(ChairsideCopy.dockComfort)
    try audit("Comfort", in: reader)
    reader.closeSheet()

    reader.press(ChairsideCopy.saveOff)
    try audit("Saved story", in: reader)

    reader.press(ChairsideCopy.dockVisitPrep)
    try audit("Visit prep", in: reader)
    reader.closeSheet()

    reader.press(reader.any(ChairsideCopy.layerTwoToggle))
    try audit("Study notes", in: reader)
    reader.press("Median")
    try audit("Glossary", in: reader)
    reader.closeSheet()
    reader.reveal(reader.text(ChairsideCopy.sourceHeading))
    try audit("Source", in: reader)

    for story in 2...6 { reader.turn(to: story) }
    try audit("Last story", in: reader)
    reader.press(ChairsideCopy.dockNext)
    reader.expect(reader.text(ChairsideCopy.railEnd))
    try audit("End", in: reader)

    XCTAssertTrue(complaints.isEmpty, "\n" + complaints.joined(separator: "\n"))
  }

  /// What Apple's audit looks for, in parts. It has a time limit, and a slow
  /// machine cannot finish everything at once.
  private static let parts: [XCUIAccessibilityAuditType] = [
    .contrast, .dynamicType, .textClipped,
    .all.subtracting([.contrast, .dynamicType, .textClipped]),
  ]

  private func audit(_ screen: String, in reader: AppUnderTest) throws {
    try checkLayout(of: screen, in: reader)
    for look in [XCUIDevice.Appearance.light, .dark] {
      reader.wear(look)
      let name = "\(screen), \(look == .light ? "daylight" : "evening")"
      let picture = XCUIScreen.main.screenshot().image
      keep(picture, as: name, quality: .low)
      // Sizes and names are the same in both looks. Only the colors change.
      for part in look == .light ? Self.parts : [.contrast] {
        try audit(part, of: name, on: picture, in: reader)
      }
    }
  }

  private func keep(
    _ picture: UIImage, as name: String, quality: XCTAttachment.ImageQuality
  ) {
    let attachment = XCTAttachment(image: picture, quality: quality)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  private func audit(
    _ part: XCUIAccessibilityAuditType, of name: String, on picture: UIImage,
    in reader: AppUnderTest
  ) throws {
    for attempt in 1...4 {
      do {
        return try reader.app.performAccessibilityAudit(for: part) { [weak self] issue in
          let place = issue.element.map {
            "\($0.elementType.rawValue) \"\($0.label)\" \($0.frame)"
          }
          self?.complain(
            "\(name): \(issue.compactDescription) | \(issue.detailedDescription) | \(place ?? "")",
            about: issue.element?.frame, on: picture)
          return true
        }
      } catch let error as NSError where error.code == Self.ranOutOfTime && attempt < 4 {
        print("Again, because time ran out: \(name), part \(part.rawValue)")
      }
    }
  }

  /// The code of the error "Audit failed to complete in time".
  private static let ranOutOfTime = -56

  private func complain(
    _ problem: String, about place: CGRect? = nil, on picture: UIImage? = nil
  ) {
    guard !complaints.contains(problem) else { return }
    complaints.append(problem)
    print("COMPLAINT \(complaints.count). \(problem)")
    guard let place, let picture else { return }
    let part = place.intersection(CGRect(origin: .zero, size: picture.size))
    guard !part.isNull, !part.isEmpty else { return }
    let format = UIGraphicsImageRendererFormat()
    format.scale = picture.scale
    let detail = UIGraphicsImageRenderer(size: part.size, format: format).image { _ in
      picture.draw(at: CGPoint(x: -part.minX, y: -part.minY))
    }
    keep(detail, as: "Complaint \(complaints.count)", quality: .original)
  }

  /// Nothing may leave the window sideways, and every button has to be large
  /// enough for an unsteady hand.
  private func checkLayout(of screen: String, in reader: AppUnderTest) throws {
    let app = try reader.app.snapshot()
    let window = reader.app.windows.firstMatch.frame
    var controls: [(label: String, frame: CGRect)] = []
    func visit(_ node: any XCUIElementSnapshot) {
      let frame = node.frame
      let isControl = [.button, .switch, .link].contains(node.elementType)
      if isControl || node.elementType == .staticText, frame.width > 0 {
        if frame.minX < window.minX - 0.5 || frame.maxX > window.maxX + 0.5 {
          complain("\(screen): \"\(node.label)\" leaves the window at \(frame)")
        }
      }
      if isControl {
        controls.append((node.label, frame))
        return
      }
      for child in node.children { visit(child) }
    }
    visit(app)
    for control in controls where min(control.frame.width, control.frame.height) < 48 {
      complain("\(screen): \"\(control.label)\" is only \(control.frame.size)")
    }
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
    XCUIDevice.shared.appearance = .light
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
