import UIKit
import XCTest

/// Runs Apple's own accessibility audit on every screen.
///
/// A complaint does not end a test. All of them are listed when it is over, each
/// with a picture of the part of the screen that it is about. The audit also
/// guesses, and `AuditVerdicts.swift` measures whether it is right.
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

  /// Complaints that only a look at two text sizes can settle.
  var doubts: [Doubt] = []

  /// Complaints about words on the picture that belong to nothing in the app.
  var unnamed: [String] = []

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
      reader.visitSheet(behind: ChairsideCopy.dockComfort) {
        reader.insist(on: ChairsideCopy.textLargest) {
          reader.button(ChairsideCopy.textLargest).isSelected
        }
      }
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
    reader.waitForRest()
    try checkLayout(of: name, in: reader)
    let screen = try reader.look(at: name)
    keep(screen.picture, as: screen.name, quality: .low)
    for part in parts {
      for issue in try issues(about: part, on: name, in: reader) { judge(issue, on: screen) }
    }
    try askAgain(on: screen, in: reader)
  }

  /// What the audit says about one `part`.
  func issues(
    about part: XCUIAccessibilityAuditType, on screen: String, in reader: AppUnderTest
  ) throws -> [XCUIAccessibilityAuditIssue] {
    var attempt = 1
    while true {
      // Measuring takes time as well, so it waits until the audit is over.
      var found: [XCUIAccessibilityAuditIssue] = []
      do {
        try reader.app.performAccessibilityAudit(for: part) { issue in
          found.append(issue)
          return true
        }
        return found
      } catch let error as NSError where error.code == Self.ranOutOfTime && attempt < 4 {
        print("Again, because time ran out: \(screen), part \(part.rawValue)")
        attempt += 1
      }
    }
  }

  /// The code of the error "Audit failed to complete in time".
  private static let ranOutOfTime = -56

  // MARK: The list

  /// Notes a complaint that counts, with a picture of its `place`.
  func complain(_ problem: String, about place: CGRect? = nil, on picture: UIImage? = nil) {
    guard !complaints.contains(problem) else { return }
    complaints.append(problem)
    print("COMPLAINT \(testName) \(complaints.count). \(problem)")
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

  /// Notes a complaint that does not count, with the reason.
  func letPass(_ problem: String, because reason: String) {
    print("LET PASS \(testName) \(problem) | \(reason)")
  }

  /// The last part of a name such as `-[AccessibilityAuditTests testSmallText]`.
  private var testName: String {
    String(name.split(separator: " ").last?.dropLast() ?? "")
  }

  private func keep(
    _ picture: UIImage, as name: String, quality: XCTAttachment.ImageQuality
  ) {
    let attachment = XCTAttachment(image: picture, quality: quality)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  // MARK: Our own check

  /// Nothing may leave the window sideways, the header and the dock have to hold
  /// all their words, and every button has to be large enough for an unsteady hand.
  private func checkLayout(of screen: String, in reader: AppUnderTest) throws {
    let app = try reader.app.snapshot()
    let window = reader.app.windows.firstMatch.frame
    var controls: [(label: String, frame: CGRect)] = []
    func visit(_ node: any XCUIElementSnapshot, inside cover: CGRect?) {
      let frame = node.frame
      let isControl = AppUnderTest.controls.contains(node.elementType)
      if isControl || node.elementType == .staticText, frame.width > 0 {
        if frame.minX < window.minX - 0.5 || frame.maxX > window.maxX + 0.5 {
          complain("\(screen): \"\(node.label)\" leaves the window at \(frame)")
        }
        if let cover, !cover.insetBy(dx: -1, dy: -1).contains(frame) {
          complain("\(screen): \"\(node.label)\" at \(frame) is cut off by \(cover)")
        }
      }
      if isControl {
        controls.append((node.label, frame))
        return
      }
      let inner = AppUnderTest.covers.contains(node.identifier) ? frame : cover
      for child in node.children { visit(child, inside: inner) }
    }
    visit(app, inside: nil)
    for control in controls where min(control.frame.width, control.frame.height) < 48 {
      complain("\(screen): \"\(control.label)\" is only \(control.frame.size)")
    }
  }
}
