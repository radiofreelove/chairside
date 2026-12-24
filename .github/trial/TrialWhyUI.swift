import UIKit
import XCTest

/// TRIAL: asks why Apple's audit calls the badge clipped, and how long each part
/// of an audit takes. This file leaves again.
@MainActor
final class TrialWhyTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  override func tearDown() async throws { AppUnderTest.trial = [:] }

  func testTheBadge() throws {
    let variants = [
      "as it is", "no dock", "frozen", "one line", "short", "longer", "body font",
      "as wide as the page", "lower",
    ]
    for variant in variants {
      AppUnderTest.trial = ["TRIAL_VARIANT": variant]
      let reader = try AppUnderTest()
      reader.waitForRest()
      try lookForClippedWords("badge, \(variant)", in: reader)
    }
  }

  func testTheBadgeAtOtherSizes() throws {
    let sizes: [UIContentSizeCategory] = [
      .small, .extraExtraExtraLarge, .accessibilityMedium, .accessibilityLarge,
      .accessibilityExtraLarge, .accessibilityExtraExtraLarge,
      .accessibilityExtraExtraExtraLarge,
    ]
    for size in sizes {
      let reader = try AppUnderTest(textSize: size)
      reader.waitForRest()
      let top = reader.button(ChairsideCopy.dockFilter).frame.minY
      print("TRIAL \(size.rawValue): the tools begin at \(top)")
      for text in reader.app.staticTexts.allElementsBoundByIndex.prefix(8) {
        print("TRIAL \(size.rawValue): \"\(text.label.prefix(30))\" \(text.frame)")
      }
      try lookForClippedWords("size \(size.rawValue)", in: reader)
    }
  }

  func testTheFilter() throws {
    for form in ["large", "without Done"] {
      AppUnderTest.trial = ["TRIAL_SHEETS": form]
      let reader = try AppUnderTest()
      reader.press(ChairsideCopy.dockFilter)
      reader.waitForRest()
      try lookForClippedWords("filter, \(form)", in: reader)
    }
  }

  func testHowLongEachPartTakes() throws {
    let parts: [(String, XCUIAccessibilityAuditType)] = [
      ("contrast", .contrast), ("dynamicType", .dynamicType), ("textClipped", .textClipped),
      ("hitRegion", .hitRegion), ("elementDetection", .elementDetection),
      ("sufficientElementDescription", .sufficientElementDescription), ("trait", .trait),
    ]
    let reader = try AppUnderTest()
    try reader.visitEveryScreen { screen in
      reader.waitForRest()
      for (name, part) in parts {
        let start = Date()
        var issues = 0
        do {
          try reader.app.performAccessibilityAudit(for: part) { _ in
            issues += 1
            return true
          }
          print("TRIAL time \(screen), \(name): \(seconds(since: start)) s, \(issues) issues")
        } catch {
          print("TRIAL time \(screen), \(name): \(seconds(since: start)) s, FAILED \(error)")
        }
      }
    }
  }

  private func seconds(since start: Date) -> Double {
    (Date().timeIntervalSince(start) * 10).rounded() / 10
  }

  private func lookForClippedWords(_ place: String, in reader: AppUnderTest) throws {
    var issues: [XCUIAccessibilityAuditIssue] = []
    for _ in 1...4 {
      issues = []
      do {
        try reader.app.performAccessibilityAudit(for: .textClipped) { issue in
          issues.append(issue)
          return true
        }
        break
      } catch { print("TRIAL \(place): \(error)") }
    }
    for issue in issues {
      let element = try? issue.element?.snapshot()
      print(
        "TRIAL clipped, \(place): \(element?.label ?? "-") | "
          + (element.map { "\($0.frame)" } ?? "-"))
    }
    print("TRIAL \(place): \(issues.count) issues")
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = place
    picture.lifetime = .keepAlways
    add(picture)
  }
}
