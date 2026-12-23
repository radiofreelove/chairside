import UIKit
import XCTest

/// The measuring that decides which complaints about contrast count.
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
    XCTAssertNil(verdict(on: button(ink), isControl: false), "Its border is as pale as that")
    XCTAssertNotNil(verdict(on: button(ink), isControl: true))
    XCTAssertNil(verdict(on: button(pale), isControl: true))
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
    XCTAssertNotNil(verdict(on: button(paper), isControl: true))
    // The corners show the page beside the button, and the page is pale enough.
    XCTAssertNil(verdict(on: button(WcagColor(0x7A6480)), isControl: true))
  }

  func testOnlyWordsInTheOpenCount() {
    let header = AuditedScreen.Cover(
      frame: CGRect(x: 0, y: 0, width: 240, height: 72), labels: ["Chairside"])
    let dock = AuditedScreen.Cover(
      frame: CGRect(x: 8, y: 400, width: 224, height: 68), labels: ["Filter"])
    let screen = AuditedScreen(
      name: "A page", picture: picture(height: 480), hasSheet: false, covers: [header, dock])
    func open(_ y: Double, _ height: Double, _ label: String = "A story") -> CGRect {
      screen.partInTheOpen(of: CGRect(x: 20, y: y, width: 200, height: height), label: label)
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
    XCTAssertEqual(
      screen.excuse(
        forPaleWords: "A story", in: CGRect(x: 20, y: 390, width: 200, height: 50),
        isControl: false), "hardly in sight")
  }

  func testOnlyHeadlinesAndTheTitleOfASheetMayStopGrowing() {
    func excuse(_ words: String, hasSheet: Bool) -> String? {
      AuditedScreen(
        name: "A page", picture: picture(), hasSheet: hasSheet, covers: [],
        headlines: ["A story"], sheetTitles: ["Comfort"]
      ).excuse(forWordsThatStopGrowing: words)
    }
    XCTAssertNotNil(excuse("A story", hasSheet: false))
    XCTAssertNotNil(excuse("Comfort", hasSheet: true))
    // Without a sheet, that is a button in the dock, and it has to grow.
    XCTAssertNil(excuse("Comfort", hasSheet: false))
    XCTAssertNil(excuse("Text size", hasSheet: true))
  }

  private func verdict(on picture: UIImage, isControl: Bool = false) -> String? {
    AuditedScreen(name: "A page", picture: picture, hasSheet: false, covers: [])
      .excuse(forPaleWords: "A story", in: whole, isControl: isControl)
  }

  // MARK: Pictures

  /// Writes on the picture that is being drawn.
  private func write(
    _ color: WcagColor, _ words: String = "Automated cancer research news", points: Double,
    at x: Double = 2
  ) {
    NSString(string: words).draw(
      at: CGPoint(x: x, y: 8),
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
