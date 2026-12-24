import UIKit
import XCTest

/// Runs Apple's own accessibility audit on every screen.
///
/// A complaint does not end a test. All of them are listed when it is over, each
/// with a picture of the part of the screen that it is about. The audit also
/// guesses, so `excuse(for:about:on:)` and `settleDoubts()` measure. They have the
/// only three reasons for which a complaint does not count, and the log names each
/// one that was let pass.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
  /// What Apple's audit looks for, in parts. It has 15 seconds, and a slow machine
  /// cannot finish everything in that time.
  private var parts: [XCUIAccessibilityAuditType] = [
    .contrast, .dynamicType, .textClipped, .elementDetection,
    .all.subtracting([.contrast, .dynamicType, .textClipped, .elementDetection]),
  ]

  /// Whether the reader chooses the evening look first.
  private var isEvening = false

  private var complaints: [String] = []

  /// Some words that do not grow, in the opinion of the audit.
  private struct Doubt {
    let problem: String
    let label: String
    let frame: CGRect
    let screen: AuditedScreen
  }

  private var doubts: [Doubt] = []

  override func setUp() async throws { continueAfterFailure = false }

  func testSmallText() throws { try auditEverything(at: .small) }

  func testStandardText() throws { try auditEverything(at: .large) }

  func testLargeText() throws { try auditEverything(at: .extraExtraExtraLarge) }

  func testAccessibilityText() throws { try auditEverything(at: .accessibilityLarge) }

  func testTheLargestText() throws {
    // Nothing grows any further there, so the audit does not look for that.
    parts.removeAll { $0 == .dynamicType }
    try auditTheLargestText()
  }

  func testStandardTextInTheEvening() throws {
    waitForTheEvening()
    try auditEverything(at: .large)
  }

  func testTheLargestTextInTheEvening() throws {
    waitForTheEvening()
    try auditTheLargestText()
  }

  /// Sizes and names are the same in both looks. Only the colors change.
  private func waitForTheEvening() {
    isEvening = true
    parts = [.contrast]
  }

  /// The device's largest text times the reader's own 1.4, which stops at 3.1.
  private func auditTheLargestText() throws {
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
    if isEvening { reader.chooseEvening() }
    try reader.visitEveryScreen { try audit($0, in: reader) }
    try settleDoubts()
    XCTAssertTrue(complaints.isEmpty, "\n" + complaints.joined(separator: "\n"))
  }

  private func audit(_ name: String, in reader: AppUnderTest) throws {
    try checkLayout(of: name, in: reader)
    reader.waitForRest()
    let screen = try reader.look(at: name)
    keep(screen.picture, as: screen.name, quality: .low)
    for part in parts { try audit(part, of: screen, in: reader) }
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
    _ part: XCUIAccessibilityAuditType, of screen: AuditedScreen, in reader: AppUnderTest
  ) throws {
    for attempt in 1...4 {
      // Measuring takes time as well, so it waits until the audit is over.
      var issues: [XCUIAccessibilityAuditIssue] = []
      do {
        try reader.app.performAccessibilityAudit(for: part) { issue in
          issues.append(issue)
          return true
        }
        return issues.forEach { judge($0, on: screen) }
      } catch let error as NSError where error.code == Self.ranOutOfTime && attempt < 4 {
        print("Again, because time ran out: \(screen.name), part \(part.rawValue)")
      }
    }
  }

  /// The code of the error "Audit failed to complete in time".
  private static let ranOutOfTime = -56

  private func judge(_ issue: XCUIAccessibilityAuditIssue, on screen: AuditedScreen) {
    // Every question to the app takes time, so one look at the element has to do.
    let element = try? issue.element?.snapshot()
    let place = element.map { "\($0.elementType.rawValue) \"\($0.label)\" \($0.frame)" }
    let problem = [
      "\(screen.name): \(issue.compactDescription)", issue.detailedDescription,
      place ?? "no element",
    ].joined(separator: " | ")
    if issue.auditType == .dynamicType, let element {
      doubts.append(
        Doubt(problem: problem, label: element.label, frame: element.frame, screen: screen))
    } else if let excuse = excuse(for: issue, about: element, on: screen) {
      print("LET PASS \(problem) | \(excuse)")
    } else {
      complain(problem, about: element?.frame, on: screen.picture)
    }
  }

  /// Why a complaint about `element` does not count, or nil when it does.
  private func excuse(
    for issue: XCUIAccessibilityAuditIssue, about element: (any XCUIElementSnapshot)?,
    on screen: AuditedScreen
  ) -> String? {
    switch issue.auditType {
    case .contrast:
      // The audit guesses the colors, and the picture shows them.
      guard let element else { return nil }
      return screen.excuse(forPaleWords: element.label, in: element.frame)
    case .elementDetection where screen.hasSheet && issue.element == nil:
      return "the page behind a sheet is out of reach until the sheet is closed"
    default:
      return nil
    }
  }

  /// Decides about the words that do not grow, in the opinion of the audit.
  ///
  /// It is wrong about many of them on a slow machine, and about headlines, which
  /// stop at 56 points. So the same words are measured twice: in an app that starts
  /// at the standard text size, and in one that starts at the largest.
  private func settleDoubts() throws {
    guard !doubts.isEmpty else { return }
    let standard = try Self.heights(at: .large)
    let largest = try Self.heights(at: .accessibilityExtraExtraExtraLarge)
    for doubt in doubts {
      let (screen, label) = (doubt.screen.name, doubt.label)
      let excuse = AuditedScreen.excuse(
        forWordsGrowingFrom: standard[screen]?[label], to: largest[screen]?[label])
      if let excuse {
        print("LET PASS \(doubt.problem) | \(excuse)")
      } else {
        complain(doubt.problem, about: doubt.frame, on: doubt.screen.picture)
      }
    }
  }

  /// How high all words are, by text size and by screen. All tests share it.
  private static var heights: [UIContentSizeCategory: [String: [String: Double]]] = [:]

  private static func heights(
    at size: UIContentSizeCategory
  ) throws -> [String: [String: Double]] {
    if let known = heights[size] { return known }
    let reader = try AppUnderTest(textSize: size)
    var found: [String: [String: Double]] = [:]
    try reader.visitEveryScreen { screen in
      reader.waitForRest()
      found[screen] = try reader.heights()
    }
    heights[size] = found
    return found
  }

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
      let isControl = AppUnderTest.controls.contains(node.elementType)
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
