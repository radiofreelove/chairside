import SwiftUI
import UIKit
import XCTest

@testable import Chairside

/// What a screen reader meets, from the first word of a page to the last.
///
/// A test that uses the app from outside sees the parts of a page sorted from
/// the back to the front. This one asks the app for the list that VoiceOver
/// walks through.
@MainActor
final class ReadingOrderTests: XCTestCase {
  private let tools = [
    ChairsideCopy.dockFilter, ChairsideCopy.dockComfort, ChairsideCopy.dockVisitPrep,
    ChairsideCopy.dockAbout,
  ]

  private var window: UIWindow?

  override func setUp() async throws {
    try describeViews(true)
  }

  override func tearDown() async throws {
    window?.isHidden = true
    window = nil
    try describeViews(false)
  }

  // MARK: Order

  func testAPageReadsFromItsNameToTheWayOn() async throws {
    let model = try await openEdition()
    try show(ReaderWindow(model: model))
    try await expectToHear(
      [
        ChairsideCopy.mastheadTitle, "Friday, 15 January", ChairsideCopy.mastheadPresenceLine,
        ChairsideCopy.mastheadDisclaimer, ChairsideCopy.storyPosition(current: 1, total: 6),
      ], words(of: model.stories[0]), tools, [ChairsideCopy.dockNext])
  }

  func testALaterPageStartsWithItsNameAndItsPlace() async throws {
    let model = try await openEdition()
    try show(ReaderWindow(model: model))
    model.turnOn()
    try await expectToHear(
      [ChairsideCopy.mastheadTitle, ChairsideCopy.storyPosition(current: 2, total: 6)],
      words(of: model.stories[1]), tools, [ChairsideCopy.dockPrevious, ChairsideCopy.dockNext])
  }

  func testASavedLaterPageReadsModeAndBannerBeforeStory() async throws {
    let model = try await openEdition()
    model.toggleSave(model.stories[0].id)
    model.toggleSave(model.stories[1].id)
    model.showSavedOnly()
    model.turnOn()
    try show(ReaderWindow(model: model))
    let savedTools = [
      ChairsideCopy.filterSaved, ChairsideCopy.dockComfort, ChairsideCopy.dockVisitPrep,
      ChairsideCopy.dockAbout,
    ]
    let labels = try await stops().map { label($0) }
    let expectedPrefix = [
      ChairsideCopy.mastheadTitle,
      ChairsideCopy.mastheadSaved,
      ChairsideCopy.storyPosition(current: 2, total: 2),
      ChairsideCopy.filterBannerSaved(count: 2),
      ChairsideCopy.backToToday,
    ]
    XCTAssertEqual(Array(labels.prefix(expectedPrefix.count)), expectedPrefix)
    XCTAssertEqual(
      Array(labels.suffix(savedTools.count + 2)),
      savedTools + [ChairsideCopy.dockPrevious, ChairsideCopy.dockNext])
  }

  func testTheDockReadsTheSameForLeftHandThumb() async throws {
    let model = try await openEdition()
    model.updateComfort(thumbSide: .left)
    model.turnOn()
    try show(ReaderWindow(model: model))
    try await expectToHear(
      [ChairsideCopy.mastheadTitle, ChairsideCopy.storyPosition(current: 2, total: 6)],
      words(of: model.stories[1]), tools, [ChairsideCopy.dockPrevious, ChairsideCopy.dockNext])
  }

  func testTheLastPageSaysThatItIsTheEnd() async throws {
    let model = try await openEdition()
    for _ in model.stories { model.turnOn() }
    try show(ReaderWindow(model: model))
    try await expectToHear(
      [
        ChairsideCopy.mastheadTitle, ChairsideCopy.railEnd, ChairsideCopy.endCardHeadline,
        ChairsideCopy.endCardReminder,
      ], tools, [ChairsideCopy.dockPrevious, ChairsideCopy.dockTop])
  }

  func testTheLargestTextIsReadInTheSameOrder() async throws {
    let model = try await openEdition()
    model.updateComfort(textSize: .largest)
    model.turnOn()
    try show(ReaderWindow(model: model), textSize: .accessibilityExtraExtraExtraLarge)
    // The tools have left the dock and follow the page, with the way back first.
    try await expectToHear(
      [ChairsideCopy.mastheadTitle, ChairsideCopy.storyPosition(current: 2, total: 6)],
      words(of: model.stories[1]), [ChairsideCopy.dockPrevious], tools,
      [ChairsideCopy.dockNext])
  }

  func testASheetStartsWithItsTitleAndEndsWithDone() async throws {
    let model = try await openEdition()
    model.toggleSave(model.stories[0].id)
    let sheets: [(OpenSheet, String, String)] = [
      (.filter, ChairsideCopy.filterTitle, ChairsideCopy.filterDone(count: 6)),
      (.comfort, ChairsideCopy.comfortTitle, ChairsideCopy.sheetClose),
      (.visitPrep, ChairsideCopy.visitTitle, ChairsideCopy.sheetClose),
      (.about, ChairsideCopy.aboutTitle, ChairsideCopy.sheetClose),
    ]
    for (sheet, title, closeLabel) in sheets {
      try show(SheetView(sheet: sheet, model: model))
      let labels = try await stops().map { label($0) }
      XCTAssertEqual(labels.first, title)
      XCTAssertEqual(labels.last, closeLabel, title)
    }
  }

  // MARK: State

  /// The study notes are folded away at first, and a reader has to hear that.
  func testTheStudyNotesSayWhetherTheyAreOpen() async throws {
    let model = try await openEdition()
    try show(ReaderWindow(model: model))
    for state in [
      ChairsideCopy.layerTwoClosed, ChairsideCopy.layerTwoOpen, ChairsideCopy.layerTwoClosed,
    ] {
      let found = try await stops().first { label($0) == ChairsideCopy.layerTwoToggle }
      let control = try XCTUnwrap(found)
      XCTAssertEqual(control.accessibilityValue, state)
      XCTAssertTrue(control.accessibilityTraits.contains(.button), state)
      XCTAssertTrue(control.accessibilityActivate(), state)
    }
  }

  // MARK: Place

  /// The header of the first page folds while the page moves under it. None of its
  /// words may end up outside, where nobody can see them.
  func testAHeaderThatFoldsHoldsAllItsWords() async throws {
    var theme = ChairsideTheme(width: 393, height: 852, safeTop: 59, safeBottom: 34)
    let place = EditionPlace.story(1, of: 6)
    for scale in [1, 1.9] {
      theme.scale = scale
      let layout = MastheadLayout.opening(
        theme, date: ChairsideDate("2027-01-15"), place: place)
      for distance in [0, 40, layout.full - layout.strip] {
        try show(HeaderAlone(layout: layout, foldedBy: distance).environment(\.theme, theme))
        let words = try await stops()
        XCTAssertEqual(words.last.map { label($0) }, place.words)
        let end = layout.height(foldedBy: distance)
        for stop in words {
          let frame = stop.accessibilityFrame
          let isInside = Double(frame.minY) >= theme.safeTop && Double(frame.maxY) <= end
          XCTAssertTrue(
            isInside, "\(label(stop)) is at \(frame), and the header ends at \(end)")
        }
      }
    }
  }

  // MARK: Size

  /// VoiceOver finds things under a finger that explores the screen, so
  /// everything that does something has to be as large as it looks.
  func testAFingerThatExploresFindsWholeButtons() async throws {
    let model = try await openEdition()
    model.toggleSave(model.stories[0].id)
    model[hasOpenNotes: model.stories[0].id] = true
    try show(ReaderWindow(model: model))
    try await expectWholeButtons(
      tools + [ChairsideCopy.dockNext, ChairsideCopy.saveOn, ChairsideCopy.layerTwoToggle])
    try show(SheetView(sheet: .filter, model: model))
    try await expectWholeButtons([
      ChairsideCopy.filterCountAccessible(label: ChairsideCopy.filterAll, count: 6),
      ChairsideCopy.filterDone(count: 6),
    ])
    try show(SheetView(sheet: .comfort, model: model))
    try await expectWholeButtons([ChairsideCopy.lookEvening, ChairsideCopy.sheetClose])
    try show(SheetView(sheet: .visitPrep, model: model))
    try await expectWholeButtons([ChairsideCopy.visitPrint, ChairsideCopy.sheetClose])
    try show(SheetView(sheet: .about, model: model))
    try await expectWholeButtons([ChairsideCopy.aboutMethodLink, ChairsideCopy.sheetClose])
  }

  /// A reader can change the text size of the device while a sheet is open.
  func testWordsInAnOpenSheetGrowWithTheDevice() async throws {
    let model = try await openEdition()
    model.toggleSave(model.stories[0].id)
    try show(ReaderWindow(model: model))
    for tool in tools {
      try await press(tool)
      let before = try await rooms()
      window?.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
      let after = try await rooms()
      XCTAssertEqual(Set(before.keys), Set(after.keys), tool)
      for (words, room) in before {
        XCTAssertGreaterThan(after[words] ?? 0, room, "\(tool): \(words)")
      }
      window?.traitOverrides.preferredContentSizeCategory = .large
      try await press(
        tool == ChairsideCopy.dockFilter
          ? ChairsideCopy.filterDone(count: 6) : ChairsideCopy.sheetClose)
    }
  }

  /// How much room each stop takes, in square points.
  private func rooms() async throws -> [String: Double] {
    var rooms: [String: Double] = [:]
    for stop in try await stops() {
      let size = stop.accessibilityFrame.size
      rooms[label(stop)] = Double(size.width * size.height)
    }
    return rooms
  }

  /// Expects `labels`, and nothing to press that is smaller than a finger.
  private func expectWholeButtons(
    _ labels: [String], file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let least = ChairsideLayoutTokens.Target.compact
    let buttons = try await stops().filter {
      $0.accessibilityTraits.isDisjoint(with: [.staticText, .header])
    }
    let names = buttons.map { label($0) }
    XCTAssertTrue(Set(names).isSuperset(of: labels), "\(names)", file: file, line: line)
    for button in buttons {
      let size = button.accessibilityFrame.size
      XCTAssertGreaterThanOrEqual(
        min(size.width, size.height), least, "\(label(button)): \(size)", file: file, line: line)
    }
  }

  // MARK: Helpers

  private func openEdition() async throws -> ReaderModel {
    let device = try TestDevice(for: self)
    await device.server.serve(try SampleEditions().first())
    return await device.launch()
  }

  /// Everything that a page says about a story that nobody has touched.
  private func words(of story: ChairsideStory) -> [String] {
    let certainty = ChairsideCertainty.of(story.evidenceStage, story.approvalPathway)
    var words = [story.badgeLine, story.headline, certainty.text, story.whyItMatters]
    for takeaway in story.keyTakeaways { words.append("\(takeaway.label) \(takeaway.text)") }
    if !story.glossary.isEmpty {
      words.append(ChairsideCopy.glossaryHeading)
      for item in story.glossary { words.append(item.term) }
    }
    words.append(contentsOf: [
      ChairsideCopy.listenOff, ChairsideCopy.saveOff, ChairsideCopy.nodOff,
      ChairsideCopy.layerTwoToggle, ChairsideCopy.verificationFooter,
    ])
    return words
  }

  private func show(_ view: some View, textSize: UIContentSizeCategory = .large) throws {
    window?.isHidden = true
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = UIWindow(windowScene: try XCTUnwrap(scenes.first))
    window.traitOverrides.preferredContentSizeCategory = textSize
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    self.window = window
  }

  private func expectToHear(
    _ parts: [String]..., file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let labels = try await stops().map { label($0) }
    XCTAssertEqual(labels, parts.flatMap { $0 }, file: file, line: line)
  }

  private func label(_ stop: NSObject) -> String { stop.accessibilityLabel ?? "" }

  /// Presses what says `label`, as VoiceOver does after two taps.
  private func press(_ label: String) async throws {
    let stop = try await stops().first { self.label($0) == label }
    XCTAssertTrue(try XCTUnwrap(stop, label).accessibilityActivate(), label)
  }

  /// Everything at which VoiceOver stops, once nothing moves any more. While a
  /// sheet is open, that is only the sheet.
  private func stops() async throws -> [NSObject] {
    let root = try XCTUnwrap(window)
    var last: [String] = []
    for _ in 0..<20 {
      try await Task.sleep(for: .seconds(0.7))
      let sheet = root.rootViewController?.presentedViewController?.view
      let found = stops(in: sheet ?? root)
      let places = found.map { "\(label($0)) \($0.accessibilityFrame)" }
      if !places.isEmpty, places == last { return found }
      last = places
    }
    XCTFail("The page never comes to rest: \(last)")
    return []
  }

  private func stops(in object: NSObject) -> [NSObject] {
    if object.isAccessibilityElement { return [object] }
    var parts: [Any] = (object as? UIView)?.subviews ?? []
    if let elements = object.accessibilityElements { parts = elements }
    return parts.compactMap { $0 as? NSObject }.flatMap { stops(in: $0) }
  }

  /// Makes SwiftUI describe its views, as it does when VoiceOver is on.
  ///
  /// Apple offers no public way to ask for that. Nothing of it is in the app.
  private func describeViews(_ isOn: Bool) throws {
    let library = try XCTUnwrap(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
    let change = try XCTUnwrap(dlsym(library, "_AXSSetAutomationEnabled"))
    unsafeBitCast(change, to: (@convention(c) (Int32) -> Void).self)(isOn ? 1 : 0)
  }
}

/// The header of a page at the top of the screen, without the page.
private struct HeaderAlone: View {
  let layout: MastheadLayout
  let foldedBy: Double

  @AccessibilityFocusState private var focus: String?
  @FocusState private var keyboardFocus: String?

  var body: some View {
    Masthead(
      layout: layout, foldedBy: foldedBy, page: "a page", focus: $focus,
      keyboardFocus: $keyboardFocus, allowsKeyboardFocus: false)
      .frame(maxHeight: .infinity, alignment: .top)
      .ignoresSafeArea()
  }
}
