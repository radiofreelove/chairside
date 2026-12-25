import SwiftUI
import XCTest

@testable import Chairside

/// Sizes, fonts, and arrangements, before anything is drawn.
@MainActor
final class ThemeTests: XCTestCase {
  /// The smallest screen: a small phone with Display Zoom, or a narrow window.
  private let small = ChairsideTheme(width: 320, height: 568, safeTop: 20)

  /// A phone of the usual size.
  private let phone = ChairsideTheme(width: 393, height: 852, safeTop: 59, safeBottom: 34)

  /// A 13-inch tablet held upright.
  private let tablet = ChairsideTheme(width: 1024, height: 1366, safeTop: 24, safeBottom: 20)

  private func scaled(_ theme: ChairsideTheme, by scale: Double) -> ChairsideTheme {
    var copy = theme
    copy.scale = scale
    return copy
  }

  // MARK: Fonts

  func testTheBundledFontsAreInTheApp() {
    XCTAssertEqual(ChairsideType.fonts.count, 3)
    for name in ChairsideType.fonts.values {
      XCTAssertNotNil(UIFont(name: name, size: 20), name)
    }
    for (style, family) in [
      (ChairsideType.headline, "Chairside Display"),
      (ChairsideType.body, "Chairside Text"),
      (ChairsideType.badge, "Chairside Figures"),
    ] {
      XCTAssertTrue(phone.font(style).familyName.hasPrefix(family), phone.font(style).familyName)
    }
  }

  func testWeightsComeFromTheVariableFont() {
    let words = "Quiet company in the chair"
    let regular = phone.width(of: words, in: ChairsideType.body)
    let strong = phone.width(of: words, in: ChairsideType.bodyStrong)
    XCTAssertGreaterThan(strong, regular)

    var bold = phone
    bold.isBold = true
    XCTAssertGreaterThan(bold.width(of: words, in: ChairsideType.body), regular)
    XCTAssertGreaterThan(bold.width(of: words, in: ChairsideType.bodyStrong), strong)
  }

  func testTextNeverStandsWiderApartThanTheDesignWants() {
    // SwiftUI can add space between lines and cannot take any away.
    for style in [
      ChairsideType.headline, ChairsideType.endHeadline, ChairsideType.sheetTitle,
      ChairsideType.lead, ChairsideType.body, ChairsideType.bodyStrong, ChairsideType.note,
      ChairsideType.caption, ChairsideType.badge, ChairsideType.date,
    ] {
      let font = phone.font(style)
      XCTAssertLessThanOrEqual(font.lineHeight / font.pointSize, style.lineHeight + 0.001)
    }
  }

  func testResolvedFontLineHeightMatchesStyleLineHeight() {
    let styles = [
      ChairsideType.masthead, ChairsideType.headline, ChairsideType.endHeadline,
      ChairsideType.sheetTitle, ChairsideType.lead, ChairsideType.body,
      ChairsideType.bodyStrong, ChairsideType.control, ChairsideType.note,
      ChairsideType.caption, ChairsideType.dockLabel, ChairsideType.dockPrimary,
      ChairsideType.badge, ChairsideType.date, ChairsideType.figure,
    ]
    var boldPhone = phone
    boldPhone.isBold = true
    let large = scaled(phone, by: 3.1)
    var boldLarge = large
    boldLarge.isBold = true

    for theme in [phone, boldPhone, large, boldLarge] {
      for style in styles {
        let letters = theme.font(style)
        XCTAssertEqual(
          theme.lineHeight(for: letters, in: style), theme.lineHeight(style), accuracy: 1e-9)
        let custom = theme.font(style, points: 22.5)
        XCTAssertEqual(
          theme.lineHeight(for: custom, in: style), theme.lineHeight(style, points: 22.5),
          accuracy: 1e-9)
      }
    }
  }

  func testTextFollowsTheReadersSize() {
    XCTAssertEqual(phone.points(ChairsideType.body), 17)
    XCTAssertEqual(scaled(phone, by: 3.1).points(ChairsideType.body), 52.7, accuracy: 1e-9)
    XCTAssertEqual(scaled(phone, by: 3.1).points(ChairsideType.headline), 56)
    XCTAssertEqual(scaled(phone, by: 2).font(ChairsideType.note).pointSize, 30)
  }

  func testEveryWordOfAHeadlineStaysWhole() throws {
    let theme = scaled(small, by: 3.1)
    for headline in try SampleEditions().edition().stories.map(\.headline) {
      let points = theme.pointsForWholeWords(
        headline, in: ChairsideType.headline, room: theme.textWidth)
      XCTAssertGreaterThanOrEqual(points, 24 * 1.75)
      for word in headline.split(whereSeparator: { $0 == " " || $0 == "-" }) {
        XCTAssertLessThanOrEqual(
          theme.width(of: String(word), in: ChairsideType.headline, points: points),
          theme.textWidth, String(word))
      }
    }
  }

  func testNoLineStartsWithTheDotOfABadge() throws {
    let theme = scaled(small, by: 3.1)
    for story in try SampleEditions().edition().stories {
      let line = story.badgeLine
      XCTAssertFalse(line.contains(" ·"), line)
      XCTAssertEqual(line.replacingOccurrences(of: "\u{A0}", with: " "), story.badge)
      let points = theme.pointsForWholeWords(
        line, in: ChairsideType.badge, room: theme.textWidth)
      for part in line.split(separator: " ") {
        XCTAssertLessThanOrEqual(
          theme.width(of: String(part), in: ChairsideType.badge, points: points),
          theme.textWidth, String(part))
      }
    }
  }

  func testShortLabelsTryToStayOnOneLine() {
    let theme = scaled(small, by: 3.1)
    let words = ChairsideCopy.storyPosition(current: 5, total: 6)
    let points = theme.pointsForWholeWords(
      words, in: ChairsideType.date, room: theme.textWidth, onOneLine: true)
    XCTAssertLessThanOrEqual(
      theme.width(of: words, in: ChairsideType.date, points: points), theme.textWidth)
  }

  func testALongNumberStandsAboveItsBar() throws {
    let long = try XCTUnwrap(
      NumberComparison(
        in: "People lived without growth of the cancer for more than 11 months with the new "
          + "drug, compared with less than 5 months with chemotherapy."))
    XCTAssertEqual(long.first.value, "more than 11 months")
    XCTAssertTrue(phone.stacks(long))
    XCTAssertTrue(scaled(phone, by: 1.4).stacks(long))
    XCTAssertFalse(scaled(tablet, by: 1.4).stacks(long))

    let short = try XCTUnwrap(
      NumberComparison(
        in: "After five years, 80.3% of people were cancer-free, compared with 73.9% of others."))
    XCTAssertFalse(phone.stacks(short))
    XCTAssertFalse(scaled(phone, by: 1.4).stacks(short))
    XCTAssertTrue(scaled(phone, by: 1.6).stacks(short))
    XCTAssertTrue(small.stacks(short))
  }

  // MARK: The page

  func testTheColumnIsNeverWiderThanItReadsWell() {
    XCTAssertEqual(small.gutter, 16)
    XCTAssertEqual(small.textWidth, 288)
    XCTAssertEqual(phone.gutter, 20)
    XCTAssertEqual(phone.columnInset, 0)
    XCTAssertEqual(tablet.columnWidth, 768)
    XCTAssertEqual(tablet.textWidth, 680)
    XCTAssertEqual(tablet.columnInset, 128)
    for width in stride(from: 320.0, through: 1366, by: 1) {
      let theme = ChairsideTheme(width: width, height: 800)
      XCTAssertLessThanOrEqual(theme.textWidth, 680)
      XCTAssertGreaterThanOrEqual(theme.gutter, 16)
      XCTAssertEqual(theme.columnWidth + 2 * theme.columnInset, width, accuracy: 1e-9)
    }
  }

  func testAPhoneOnItsSideKeepsClearOfTheCamera() {
    let theme = ChairsideTheme(width: 812, height: 375, safeBottom: 21, safeSides: 50)
    XCTAssertEqual(theme.columnWidth, 712)
    XCTAssertGreaterThanOrEqual(theme.columnInset, 50)
    XCTAssertGreaterThanOrEqual(DockShape(theme, hasTurns: true).left, 50)
  }

  func testNothingMovesWithReduceMotion() {
    let seconds = ChairsideLayoutTokens.Motion.advance
    XCTAssertEqual(phone.animation(seconds), .easeOut(duration: 0.42))
    var still = phone
    still.reducesMotion = true
    XCTAssertNil(still.animation(seconds))
  }

  func testTheReadersLookWinsOverTheDevice() {
    var comfort = ComfortPreferences()
    XCTAssertTrue(comfort.isDark(onDarkDevice: true))
    XCTAssertFalse(comfort.isDark(onDarkDevice: false))
    comfort.look = .evening
    XCTAssertTrue(comfort.isDark(onDarkDevice: false))
    comfort.look = .daylight
    XCTAssertFalse(comfort.isDark(onDarkDevice: true))
  }

  // MARK: The header

  private func openingHeader(_ theme: ChairsideTheme) throws -> MastheadLayout {
    .opening(
      theme, date: try XCTUnwrap(ChairsideDate("2027-01-15")),
      place: .story(1, of: ChairsideLimits.maxStories))
  }

  func testTheOpeningTakesLessThanAQuarterOfTheSmallestScreen() throws {
    XCTAssertLessThan(try openingHeader(small).linesBottom - small.safeTop, 568 / 4)
  }

  func testItFoldsIntoAStripOf72Points() throws {
    for theme in [small, phone, tablet] {
      let opening = try openingHeader(theme)
      XCTAssertEqual(opening.strip, theme.safeTop + 72, accuracy: 0.01)
      XCTAssertGreaterThan(opening.full, opening.strip + 60)
      XCTAssertFalse(opening.scrollsAway)
      let later = MastheadLayout.strip(theme, place: .story(2, of: 6))
      XCTAssertEqual(later.full, opening.strip)
      XCTAssertEqual(later.strip, opening.strip)
      XCTAssertTrue(later.lines.isEmpty)
      XCTAssertNil(later.stripLine)
    }
  }

  func testSavedStripShowsModeLineWithoutOverlap() {
    for theme in [small, phone, tablet, scaled(small, by: 3.1)] {
      let saved = MastheadLayout.strip(theme, place: .story(2, of: 3), savedOnly: true)
      XCTAssertEqual(saved.full, saved.strip)
      XCTAssertTrue(saved.lines.isEmpty)
      XCTAssertEqual(saved.stripLine?.text, ChairsideCopy.mastheadSaved)
      if let stripLine = saved.stripLine {
        XCTAssertGreaterThan(stripLine.top, saved.stripNameTop)
        XCTAssertLessThan(stripLine.bottom, saved.placeTop(foldedBy: 0))
      }
    }
  }

  func testALineIsAllThereUntilThePlaceComesNear() throws {
    for theme in [small, phone, tablet, scaled(phone, by: 1.9)] {
      let header = try openingHeader(theme)
      XCTAssertEqual(header.linesLeft(foldedBy: 0), header.lines)
      for fold in stride(from: 0, through: header.full - header.strip, by: 1) {
        let place = header.placeTop(foldedBy: fold)
        for line in header.linesLeft(foldedBy: fold) {
          XCTAssertLessThan(line.bottom, place, "\(line.text), \(fold)")
        }
      }
      XCTAssertTrue(header.linesLeft(foldedBy: header.full).isEmpty)
    }
  }

  func testAPageWithoutAStoryKeepsEveryLine() throws {
    let day = try XCTUnwrap(ChairsideDate("2027-01-15"))
    let header = MastheadLayout.opening(phone, date: day, place: nil)
    XCTAssertEqual(header.linesLeft(foldedBy: 0).count, 3)
  }

  func testWordsStandBesideThePanesWhileThereIsRoom() {
    let place = EditionPlace.story(2, of: 6)
    XCTAssertTrue(MastheadLayout.strip(small, place: place).placeIsBesidePanes)
    XCTAssertFalse(
      MastheadLayout.strip(scaled(small, by: 1.6), place: place).placeIsBesidePanes)
  }

  func testVeryLargeTextScrollsAwayWithItsHeader() {
    let place = EditionPlace.story(2, of: 6)
    XCTAssertFalse(MastheadLayout.strip(scaled(phone, by: 2), place: place).scrollsAway)
    XCTAssertTrue(MastheadLayout.strip(scaled(phone, by: 2.01), place: place).scrollsAway)
    XCTAssertTrue(
      MastheadLayout.strip(phone, place: .end(of: 6), isClear: true).scrollsAway)
  }

  func testOnlyAnEditionHasPanes() {
    XCTAssertTrue(EditionPlace.story(1, of: 1).hasPanes)
    XCTAssertTrue(EditionPlace.end(of: 6).hasPanes)
    XCTAssertFalse(EditionPlace.end(of: 0).hasPanes)
    XCTAssertFalse(EditionPlace.story(1, of: 8).hasPanes, "A long list of saved stories")
    XCTAssertEqual(EditionPlace.story(2, of: 6).words, "Story 2 of 6")
    XCTAssertEqual(EditionPlace.end(of: 6).words, ChairsideCopy.railEnd)
  }

  func testScrollOffsetQuantizesInHalfPointStepsAndKeepsEndpoints() {
    let scroll = PageScroll()
    let limit = 100.3

    scroll.move(to: -12, limit: limit)
    XCTAssertEqual(scroll.offset, 0)

    scroll.move(to: 0.24, limit: limit)
    XCTAssertEqual(scroll.offset, 0)

    scroll.move(to: 0.26, limit: limit)
    XCTAssertEqual(scroll.offset, 0.5)

    scroll.move(to: 12.3, limit: limit)
    XCTAssertEqual(scroll.offset, 12.5)

    scroll.move(to: 12.74, limit: limit)
    XCTAssertEqual(scroll.offset, 12.5)

    scroll.move(to: 12.76, limit: limit)
    XCTAssertEqual(scroll.offset, 13.0)

    scroll.move(to: 100.2, limit: limit)
    XCTAssertEqual(scroll.offset, 100.0)

    scroll.move(to: 100.26, limit: limit)
    XCTAssertEqual(scroll.offset, limit)

    scroll.move(to: 150, limit: limit)
    XCTAssertEqual(scroll.offset, limit)

    scroll.move(to: 0, limit: limit)
    XCTAssertEqual(scroll.offset, 0)

    scroll.move(to: 5, limit: 0)
    XCTAssertEqual(scroll.offset, 0)
  }

  // MARK: The dock

  func testThePhoneDockHasTwoLevelRows() {
    let dock = DockShape(phone, hasTurns: true)
    XCTAssertEqual(dock.layout, .twoRows)
    XCTAssertEqual(dock.toolHeight, 56)
    XCTAssertEqual(dock.turnHeight, 56)
    XCTAssertEqual(dock.height, 6 + 56 + 8 + 56 + 6)
    XCTAssertEqual(dock.left, 8)
    XCTAssertEqual(dock.width, 393 - 16)
  }

  func testTheTabletDockHasOneRowAndFloatsInTheMiddle() {
    let dock = DockShape(tablet, hasTurns: true)
    XCTAssertEqual(dock.layout, .oneRow)
    XCTAssertEqual(dock.height, 68)
    XCTAssertEqual(dock.width, 768)
    XCTAssertEqual(dock.left, 128)
    XCTAssertEqual(dock.toolsWidth + 8 + dock.turnsWidth, 768 - 12, accuracy: 1e-9)
    XCTAssertGreaterThan(dock.turnsWidth, dock.toolsWidth)
  }

  func testAnEmptyDockTakesNoRoom() {
    XCTAssertEqual(DockShape(scaled(small, by: 3.1), hasTurns: false).height, 0)
    XCTAssertGreaterThan(DockShape(scaled(small, by: 3.1), hasTurns: true).height, 56)
    XCTAssertEqual(DockShape(phone, hasTurns: false).height, 6 + 56 + 6)
  }

  func testEveryButtonIsLargeEnoughForItsWordsAndForAThumb() {
    for width in stride(from: 320.0, through: 1366, by: 7) {
      for scale in stride(from: 0.85, through: 2, by: 0.05) {
        var theme = ChairsideTheme(width: width, height: 800)
        theme.scale = scale
        let dock = DockShape(theme, hasTurns: true)
        guard dock.layout != .stacked else { continue }
        let tool = (dock.toolsWidth - 3 * 8) / 4
        let word = theme.width(of: ChairsideCopy.dockVisitPrep, in: ChairsideType.dockLabel)
        XCTAssertGreaterThanOrEqual(tool, 56, "\(width) at \(scale)")
        XCTAssertGreaterThanOrEqual(tool, word, "\(width) at \(scale)")

        let turns = dock.turns(
          previous: ChairsideCopy.dockPrevious, main: ChairsideCopy.dockNext, in: theme)
        XCTAssertGreaterThanOrEqual(turns.previousWidth, 56)
        XCTAssertGreaterThan(turns.mainWidth, turns.previousWidth)
        XCTAssertEqual(
          turns.previousWidth + 8 + turns.mainWidth, dock.turnsWidth, accuracy: 1e-9)
      }
    }
  }
}
