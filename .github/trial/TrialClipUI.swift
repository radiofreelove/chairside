import UIKit
import XCTest

/// TRIAL: asks when Apple's audit calls words clipped. This file leaves again.
@MainActor
final class TrialClipTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  override func tearDown() async throws { AppUnderTest.trialVariant = "as it is" }

  func testWordsOnAPage() throws {
    AppUnderTest.trialVariant = "the page"
    let reader = try AppUnderTest()
    reader.wait(3)
    for text in reader.app.staticTexts.allElementsBoundByIndex {
      print("TRIAL row \(text.identifier): \"\(text.label)\" \(text.frame)")
    }
    try audit("the page", in: reader)
  }

  func testSheetsAsTheyAre() throws { try auditSheets("as it is") }

  func testSheetsInFullSize() throws { try auditSheets("large") }

  private func auditSheets(_ variant: String) throws {
    AppUnderTest.trialVariant = variant
    let reader = try AppUnderTest()
    for sheet in [ChairsideCopy.dockFilter, ChairsideCopy.dockComfort] {
      reader.press(sheet)
      reader.wait(2)
      print("TRIAL \(variant), \(sheet): Done \(reader.button(ChairsideCopy.sheetClose).frame)")
      try audit("\(variant), \(sheet)", in: reader)
      reader.closeSheet()
    }
  }

  private func audit(_ place: String, in reader: AppUnderTest) throws {
    var issues: [XCUIAccessibilityAuditIssue] = []
    try reader.app.performAccessibilityAudit(for: .textClipped) { issue in
      issues.append(issue)
      return true
    }
    for issue in issues {
      let element = try? issue.element?.snapshot()
      print(
        "TRIAL clipped on \(place): \(element?.identifier ?? "-") | \(element?.label ?? "-") | "
          + (element.map { "\($0.frame)" } ?? "-") + " | \(issue.detailedDescription)")
    }
    print("TRIAL \(place): \(issues.count) issues")
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = place
    picture.lifetime = .keepAlways
    add(picture)
  }
}
