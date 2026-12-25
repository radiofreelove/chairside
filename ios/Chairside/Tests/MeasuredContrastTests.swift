import UIKit
import XCTest

@testable import Chairside

/// The measuring that decides which complaints of Apple's audit count.
@MainActor
final class MeasuredContrastTests: XCTestCase {
  private let paper = WcagColor(0xF1ECEC)
  private let ink = WcagColor(0x2A2230)
  private let border = WcagColor(0x8C8287)
  private let pale = WcagColor(0x9A8F96)
  private let whole = CGRect(x: 0, y: 0, width: 240, height: 40)

  // MARK: The numbers

  func testSmallDarkWordsMeasureWhatTheirColorsSay() throws {
    for scale in [2.0, 3.0] {
      for points in [11.0, 13.5, 17] {
        let words = picture(scale: scale) { self.write(self.ink, points: points) }
        let found = try XCTUnwrap(MeasuredContrast.range(in: whole, of: words))
        XCTAssertEqual(
          found.lowerBound, ink.contrast(with: paper), accuracy: 0.8, "\(points) at \(scale)")
      }
    }
  }

  func testPaleWordsAreFoundOut() throws {
    let words = picture { self.write(self.pale, points: 17) }
    let found = try XCTUnwrap(MeasuredContrast.range(in: whole, of: words))
    XCTAssertEqual(found.upperBound, pale.contrast(with: paper), accuracy: 0.4)
  }

  func testTheWorstPartOfTheWordsIsFound() throws {
    let words = picture {
      self.write(self.ink, "Dark words", points: 13.5)
      self.write(self.pale, "pale words", points: 13.5, at: 130)
    }
    let found = try XCTUnwrap(MeasuredContrast.range(in: whole, of: words))
    XCTAssertEqual(found.lowerBound, pale.contrast(with: paper), accuracy: 0.4)
    XCTAssertEqual(found.upperBound, ink.contrast(with: paper), accuracy: 0.8)
  }

  func testTheFloorIsMeasuredExactly() throws {
    // Both have nearly 4.5 to 1. Only the second one reaches it.
    let words = "Automated cancer"
    let tooPale = picture(on: WcagColor(0xF0F0F0)) {
      self.write(WcagColor(0x6F6F6F), words, points: 24)
    }
    XCTAssertNil(verdict(on: tooPale))
    let darkEnough = picture(on: WcagColor(0xF7F7F7)) {
      self.write(WcagColor(0x707070), words, points: 24)
    }
    XCTAssertNotNil(verdict(on: darkEnough))
  }

  /// In the evening the panes of window light are paler than the bars between them.
  /// Both are paper, and words lie across them.
  func testTwoTonesOfPaperAreNoWords() throws {
    let (pane, bar) = (WcagColor(0x443A3B), WcagColor(0x1F1B1E))
    let (light, dim) = (WcagColor(0xF0E6DC), WcagColor(0x85777B))
    func page(_ write: () -> Void = {}) -> UIImage {
      picture(height: 80, on: pane) {
        bar.shown.setFill()
        UIRectFill(CGRect(x: 0, y: 60, width: 240, height: 20))
        for x in [30.0, 120] {
          let slanted = UIBezierPath()
          slanted.move(to: CGPoint(x: x + 24, y: 0))
          slanted.addLine(to: CGPoint(x: x + 33, y: 0))
          slanted.addLine(to: CGPoint(x: x + 9, y: 60))
          slanted.addLine(to: CGPoint(x: x, y: 60))
          slanted.fill()
        }
        write()
      }
    }
    for points in [13.5, 17, 30] {
      let words = page { self.write(light, points: points) }
      let found = try XCTUnwrap(MeasuredContrast.range(in: whole, of: words))
      XCTAssertGreaterThan(found.lowerBound, 7, "\(points) points")
      XCTAssertNotNil(verdict(on: words))

      let pale = page { self.write(dim, points: points) }
      XCTAssertNil(verdict(on: pale), "\(points) points")
    }
    XCTAssertNil(MeasuredContrast.range(in: whole, of: page()), "Nobody wrote on it")
    XCTAssertNil(verdict(on: page()), "Words that nobody can see")
  }

  func testAPartWithoutWordsSaysNothing() {
    XCTAssertNil(MeasuredContrast.range(in: whole, of: picture()))
    XCTAssertNil(
      MeasuredContrast.range(in: CGRect(x: 500, y: 0, width: 9, height: 9), of: picture()))
  }

  // MARK: The verdict

  func testAComplaintAboutDarkWordsDoesNotCount() {
    XCTAssertNotNil(verdict(on: picture { self.write(self.ink, points: 13.5) }))
  }

  func testAComplaintCountsWhenThePictureProvesIt() {
    XCTAssertNil(verdict(on: picture { self.write(self.pale, points: 17) }))
    XCTAssertNil(verdict(on: picture()), "Words that nobody can see")
  }

  func testTheBorderOfAControlMayBePalerThanItsWords() {
    func button(_ words: WcagColor) -> UIImage {
      picture {
        let border = UIBezierPath(roundedRect: self.whole.insetBy(dx: 1, dy: 1), cornerRadius: 19)
        border.lineWidth = 1.25
        self.border.shown.setStroke()
        border.stroke()
        self.write(words, "Share", points: 17, at: 90)
      }
    }
    XCTAssertNil(verdict(on: button(ink)), "Its border is as pale as that")
    XCTAssertNotNil(verdict(on: button(ink), controls: [whole]))
    XCTAssertNil(verdict(on: button(pale), controls: [whole]))
    // Two looks at the same button can differ by a fraction of a point.
    XCTAssertNotNil(verdict(on: button(ink), controls: [whole.offsetBy(dx: 0.4, dy: -0.4)]))
    XCTAssertNil(
      verdict(on: button(ink), controls: [whole.insetBy(dx: 30, dy: 4)]),
      "A button among other words is no reason to look at less of them")
  }

  func testPaleWordsOnAFilledButtonCount() {
    let fill = WcagColor(0x3D2A40)
    func button(_ words: WcagColor) -> UIImage {
      picture {
        fill.shown.setFill()
        UIBezierPath(roundedRect: self.whole, cornerRadius: 20).fill()
        self.write(words, "Done", points: 17, at: 100)
      }
    }
    XCTAssertNotNil(verdict(on: button(paper), controls: [whole]))
    // The corners show the page beside the button, and the page is pale enough.
    XCTAssertNil(verdict(on: button(WcagColor(0x7A6480)), controls: [whole]))
  }

  func testOnlyWordsInTheOpenCount() {
    let page = coveredPage
    func open(_ y: Double, _ height: Double, _ label: String = "A story") -> CGRect {
      page.partInTheOpen(of: CGRect(x: 20, y: y, width: 200, height: height), label: label)
    }
    XCTAssertEqual(open(100, 50), CGRect(x: 20, y: 100, width: 200, height: 50))
    XCTAssertEqual(open(50, 50), CGRect(x: 20, y: 72, width: 200, height: 28))
    XCTAssertEqual(open(380, 50), CGRect(x: 20, y: 380, width: 200, height: 20))
    XCTAssertEqual(open(20, 420), CGRect(x: 20, y: 72, width: 200, height: 328))
    XCTAssertEqual(
      open(300, 900), CGRect(x: 20, y: 300, width: 200, height: 100), "Runs past the end")
    XCTAssertEqual(
      open(-500, 650), CGRect(x: 20, y: 72, width: 200, height: 78), "Began further up")
    XCTAssertEqual(open(410, 20).height, 0, "Behind the dock")
    XCTAssertEqual(open(410, 20, "Filter").height, 20, "On the dock")
    XCTAssertEqual(open(20, 30, "Chairside").height, 30, "On the header")
  }

  func testOnlyWordsInSightCanBePale() {
    let page = coveredPage
    func excuse(_ frame: CGRect) -> String? {
      // The screen goes on below the window, and nothing is there.
      let screen = picture(height: 600) {
        self.write(self.pale, points: 17, at: 22)
        self.write(self.pale, "Below the window", points: 17, at: 22, down: 520)
      }
      return AuditedScreen(name: "A page", picture: screen, page: page)
        .excuse(forPaleWords: "A story", in: frame)
    }
    XCTAssertEqual(excuse(CGRect(x: 20, y: 390, width: 200, height: 50)), "hardly in sight")
    XCTAssertEqual(
      excuse(CGRect(x: 20, y: 385, width: 200, height: 180)), "hardly in sight",
      "The rest lies under the dock and below the window")
    XCTAssertEqual(
      excuse(CGRect(x: 20, y: 360, width: 200, height: 180)), "none of its words are in sight")
    XCTAssertNil(excuse(CGRect(x: 20, y: 200, width: 200, height: 50)), "It is all in sight")
  }

  /// With very large text the header leaves with the page. The battery on the strip
  /// behind the clock was once taken for pale letters of a story.
  func testTheClockIsNoPartOfAStory() {
    let screen = picture(height: 480) {
      self.write(self.pale, "9:41", points: 17, at: 22, down: 20)
      self.write(self.ink, "the study.", points: 40, at: 22, down: 62)
    }
    let header = CoveredPage.Cover(
      frame: CGRect(x: 0, y: -900, width: 240, height: 130), labels: ["Chairside"])
    var page = CoveredPage(
      window: CGRect(x: 0, y: 0, width: 240, height: 480), covers: [header])
    func excuse() -> String? {
      AuditedScreen(name: "A page", picture: screen, page: page)
        .excuse(forPaleWords: "A story", in: CGRect(x: 20, y: -600, width: 200, height: 712))
    }
    XCTAssertNil(excuse(), "The clock is as pale as that")
    page.coverClock(downTo: 62)
    XCTAssertNotNil(excuse())
    XCTAssertEqual(page.middle, 271, "Between the clock and the end of the window")
  }

  func testAFingerNeedsTheMiddleOfAButton() {
    let page = coveredPage
    func isInReach(_ y: Double, _ height: Double, _ label: String = "Save") -> Bool {
      page.isInReach(CGRect(x: 20, y: y, width: 200, height: height), label: label)
    }
    XCTAssertTrue(isInReach(200, 52))
    XCTAssertTrue(isInReach(352, 52), "Only its rim is under the dock")
    XCTAssertFalse(isInReach(374, 52), "Half of it is under the dock")
    XCTAssertFalse(isInReach(396, 52), "Its rim is all that is in the open")
    XCTAssertFalse(isInReach(410, 52), "Behind the dock")
    XCTAssertFalse(isInReach(40, 52), "Behind the header")
    XCTAssertFalse(isInReach(470, 52), "Below the window")
    XCTAssertFalse(isInReach(-900, 52), "Far above it")
    XCTAssertTrue(isInReach(408, 52, "Filter"), "On the dock")
    XCTAssertTrue(isInReach(100, 340), "A tall one goes on under the dock")
    XCTAssertTrue(isInReach(378, 22), "A line of text")
    XCTAssertFalse(isInReach(384, 22), "A line that the dock cuts in two")
  }

  func testOnlyWordsThatSomebodySawGrowDoGrow() {
    func excuse(_ standard: Double?, _ largest: Double?) -> String? {
      AuditedScreen.excuse(
        forWordsGrowingFrom: standard.map { CGSize(width: 300, height: $0) },
        to: largest.map { CGSize(width: 300, height: $0) })
    }
    XCTAssertNotNil(excuse(17.5, 53.5))
    XCTAssertNotNil(excuse(56, 85), "A main button")
    XCTAssertNil(excuse(20, 20))
    XCTAssertNil(excuse(19.2, 20), "iOS draws a low sheet a little smaller than a high one")
    XCTAssertNil(excuse(20, nil), "Gone when large")
    XCTAssertNil(excuse(nil, 60), "Not there before")
  }

  // MARK: Room

  func testWordsWithEnoughRoomAreNotCutOff() {
    let meaning = "The middle value: half are higher and half are lower."
    XCTAssertNotNil(cutOff(meaning, (286, 47), (292, 380)))
    XCTAssertNotNil(cutOff("Phase 3 trial\u{A0}· Colon", (166, 17), (197, 164)))
    // It shrinks a little to stay on one line.
    XCTAssertNotNil(cutOff("End of today's edition", (191, 19), (360, 36)))
    XCTAssertNotNil(cutOff("Next story", (412, 56), (412, 77), onAControl: true))
    XCTAssertNotNil(cutOff("Saved for my oncologist", (230, 52), (362, 140), onAControl: true))
  }

  func testWordsWithTooLittleRoomAreCutOff() {
    let meaning = "The middle value: half are higher and half are lower."
    XCTAssertNil(cutOff(meaning, (286, 47), (286, 47)), "The room did not grow")
    XCTAssertNil(cutOff(meaning, (286, 47), (292, 68)), "One line is left")
    XCTAssertNil(cutOff("Phase 3 trial\u{A0}· Colon", (166, 17), (170, 40)))
    XCTAssertNil(cutOff("Saved for my oncologist", (230, 52), (362, 78), onAControl: true))
    XCTAssertNil(cutOff(meaning, (286, 47), nil), "Gone when large")
    XCTAssertNil(cutOff(meaning, nil, (292, 380)), "Not there before")
    XCTAssertNil(cutOff(meaning, (286, 47), (0, 0)), "Folded to nothing")
  }

  func testSpokenControlLabelsMapToVisibleWordsBeforeMeasuringRoom() {
    XCTAssertEqual(
      AuditedScreen.visibleWords(forControlLabel: "Saved, 0 stories", copy: controlCopy),
      "Saved (0)")
    XCTAssertEqual(
      AuditedScreen.visibleWords(forControlLabel: "Lung, 1 story", copy: controlCopy),
      "Lung (1)")
    XCTAssertEqual(
      AuditedScreen.visibleWords(forControlLabel: "Read story: Headline", copy: controlCopy),
      "Read story")
    XCTAssertEqual(
      AuditedScreen.visibleWords(forControlLabel: "Remove Headline", copy: controlCopy),
      "Remove")
    XCTAssertEqual(
      AuditedScreen.visibleWords(
        forControlLabel: ChairsideCopy.visitConfirmRemove, copy: controlCopy),
      ChairsideCopy.visitConfirmRemove)
    XCTAssertTrue(
      ChairsideCopy.dockVisitPrepRetractedOne.hasPrefix(
        ChairsideCopy.dockVisitPrepCount(count: 1)))
    XCTAssertTrue(
      ChairsideCopy.dockVisitPrepRetractedMany(count: 2).hasPrefix(
        ChairsideCopy.dockVisitPrepCount(count: 2)))
    XCTAssertEqual(
      AuditedScreen.visibleWords(
        forControlLabel: ChairsideCopy.dockVisitPrepRetractedOne, copy: controlCopy),
      ChairsideCopy.dockVisitPrepCount(count: 1))
    XCTAssertEqual(
      AuditedScreen.visibleWords(
        forControlLabel: ChairsideCopy.dockVisitPrepRetractedMany(count: 2), copy: controlCopy),
      ChairsideCopy.dockVisitPrepCount(count: 2))
    XCTAssertEqual(
      AuditedScreen.visibleWords(forControlLabel: "Show 6 stories", copy: controlCopy),
      "Show 6 stories")
    XCTAssertNotNil(
      cutOff("Saved, 0 stories", (120, 52), (288, 70), onAControl: true))
  }

  private var controlCopy: AuditedScreen.ControlCopy {
    AuditedScreen.ControlCopy(
      rules: [
        .init(
          spoken: ChairsideCopy.dockVisitPrepRetractedOne,
          drawn: ChairsideCopy.dockVisitPrepCount(count: 1),
          isPrefix: false),
        .init(
          spoken: ChairsideCopy.visitConfirmRemove,
          drawn: ChairsideCopy.visitConfirmRemove,
          isPrefix: false),
        .init(
          spoken: ChairsideCopy.visitReadStoryLabel(headline: ""),
          drawn: ChairsideCopy.visitReadStory,
          isPrefix: true),
        .init(
          spoken: ChairsideCopy.visitRemoveStory(headline: ""),
          drawn: ChairsideCopy.visitRemove,
          isPrefix: true),
      ],
      oneStorySuffix: ChairsideCopy.filterCountAccessibleOne(label: ""),
      retractedManySuffix: String(
        ChairsideCopy.dockVisitPrepRetractedMany(count: 2).dropFirst(
          ChairsideCopy.dockVisitPrepCount(count: 2).count)),
      drawnFilterCount: { ChairsideCopy.filterCount(label: $0, count: $1) },
      spokenFilterMany: { ChairsideCopy.filterCountAccessibleMany(label: $0, count: $1) })
  }

  private func cutOff(
    _ words: String, _ standard: (Double, Double)?, _ largest: (Double, Double)?,
    onAControl isOnControl: Bool = false
  ) -> String? {
    AuditedScreen.excuse(
      forWordsCutOff: words, from: standard.map { CGSize(width: $0.0, height: $0.1) },
      to: largest.map { CGSize(width: $0.0, height: $0.1) }, onAControl: isOnControl,
      copy: controlCopy)
  }

  // MARK: Screens

  /// A window with a header above and a dock below.
  private var coveredPage: CoveredPage {
    var page = CoveredPage(
      window: CGRect(x: 0, y: 0, width: 240, height: 480),
      covers: [
        CoveredPage.Cover(
          frame: CGRect(x: 0, y: 0, width: 240, height: 72), labels: ["Chairside"]),
        CoveredPage.Cover(
          frame: CGRect(x: 8, y: 400, width: 224, height: 80), labels: ["Filter"]),
      ])
    // The header covers the clock already, and its own words stay in sight.
    page.coverClock(downTo: 72)
    return page
  }

  private func verdict(on picture: UIImage, controls: [CGRect] = []) -> String? {
    let window = CGRect(origin: .zero, size: picture.size)
    return AuditedScreen(
      name: "A page", picture: picture, page: CoveredPage(window: window, controls: controls)
    ).excuse(forPaleWords: "A story", in: whole)
  }

  // MARK: Pictures

  /// Writes on the picture that is being drawn.
  private func write(
    _ color: WcagColor, _ words: String = "Automated cancer research news", points: Double,
    at x: Double = 2, down y: Double = 8
  ) {
    NSString(string: words).draw(
      at: CGPoint(x: x, y: y),
      withAttributes: [.font: UIFont.systemFont(ofSize: points), .foregroundColor: color.shown])
  }

  /// A piece of paper with whatever `draw` puts on it.
  private func picture(
    scale: Double = 2, height: Double = 40, on color: WcagColor? = nil, draw: () -> Void = {}
  ) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.preferredRange = .standard
    let page = CGRect(x: 0, y: 0, width: whole.width, height: height)
    return UIGraphicsImageRenderer(size: page.size, format: format).image { context in
      (color ?? paper).shown.setFill()
      context.fill(page)
      draw()
    }
  }
}

extension WcagColor {
  /// The same color for drawing.
  fileprivate var shown: UIColor {
    let parts = channels.map { CGFloat($0) / 255 }
    return UIColor(red: parts[0], green: parts[1], blue: parts[2], alpha: 1)
  }
}
