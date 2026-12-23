import UIKit
import XCTest

/// The app as a test starts and uses it.
///
/// The app runs in a process of its own, so a test tells it everything when it
/// starts: a signed sample edition, the key that signed it, and the time.
/// Nothing here needs a network. Only a debug build listens to these settings.
@MainActor
final class AppUnderTest {
  /// What the server answers.
  enum Answer {
    /// The signed sample edition with six stories.
    case edition

    /// A file that nobody signed.
    case nonsense

    /// Nothing, because there is no connection.
    case offline
  }

  /// The settings of the machine that runs the test.
  private static let machine = ProcessInfo.processInfo.environment

  /// The app itself.
  let app = XCUIApplication()

  /// Starts the app. With `remembers` it still knows what the last start saved.
  init(
    answer: Answer = .edition, textSize: UIContentSizeCategory = .large, remembers: Bool = false
  ) throws {
    let file = try Self.sampleFile()
    let envelope = try XCTUnwrap((file["envelopes"] as? [String: Any])?["first"])
    let edition = try JSONSerialization.data(withJSONObject: envelope)
    let key = try XCTUnwrap((file["trusted_keys"] as? [String: String])?.first)

    var settings = [
      "CHAIRSIDE_TEST_NOW": try XCTUnwrap(file["now"] as? String),
      "CHAIRSIDE_TEST_KEY_ID": key.key,
      "CHAIRSIDE_TEST_KEY": key.value,
    ]
    settings["CHAIRSIDE_TEST_ANSWER"] =
      switch answer {
      case .edition: String(decoding: edition, as: UTF8.self)
      case .nonsense: "nonsense"
      case .offline: "offline"
      }
    settings["CHAIRSIDE_TEST_REMEMBERS"] = remembers ? "yes" : nil
    settings["CHAIRSIDE_TEST_WINDOW"] = Self.machine["CHAIRSIDE_WINDOW"]
    app.launchEnvironment = settings
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", textSize.rawValue]
    app.launch()

    // One run turns on every setting that asks for less motion and more
    // contrast. If the device did not take them, that run would prove nothing.
    if Self.machine["CHAIRSIDE_CAREFUL"] != nil {
      XCTAssertTrue(UIAccessibility.isReduceMotionEnabled, "Reduce Motion is off")
      XCTAssertTrue(UIAccessibility.isReduceTransparencyEnabled, "Reduce Transparency is off")
      XCTAssertTrue(UIAccessibility.isDarkerSystemColorsEnabled, "Increase Contrast is off")
    }
  }

  /// The file in `test_vectors/` that holds the signed samples.
  private static func sampleFile() throws -> [String: Any] {
    let url = try XCTUnwrap(
      Bundle(for: AppUnderTest.self).url(forResource: "edition_retracted", withExtension: "json"))
    let file = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    return try XCTUnwrap(file as? [String: Any])
  }

  // MARK: Finding

  /// Whatever says exactly `label`.
  func any(_ label: String) -> XCUIElement { find(label, in: app.descendants(matching: .any)) }

  /// The button that says `label`.
  func button(_ label: String) -> XCUIElement { find(label, in: app.buttons) }

  /// The switch that says `label`.
  func toggle(_ label: String) -> XCUIElement { find(label, in: app.switches) }

  /// The text that says `label`.
  func text(_ label: String) -> XCUIElement { find(label, in: app.staticTexts) }

  /// The text field that is called `label`.
  func field(_ label: String) -> XCUIElement {
    let kinds: [XCUIElement.ElementType] = [.textField, .textView]
    let isField = NSPredicate(
      format: "elementType IN %@ AND label == %@", kinds.map(\.rawValue), label)
    return app.descendants(matching: .any).matching(isField).firstMatch
  }

  private func find(_ label: String, in query: XCUIElementQuery) -> XCUIElement {
    query.matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  // MARK: Using

  /// Scrolls until a finger can reach `element`.
  func reveal(
    _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line
  ) {
    guard element.waitForExistence(timeout: 10) else {
      return XCTFail("\(element) is missing", file: file, line: line)
    }
    for _ in 0..<60 where !element.isHittable {
      if element.frame.midY > app.frame.midY { app.swipeUp() } else { app.swipeDown() }
    }
    XCTAssertTrue(element.isHittable, "\(element) is out of reach", file: file, line: line)
  }

  /// Presses `element`, wherever it is on the page.
  func press(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
    reveal(element, file: file, line: line)
    element.tap()
  }

  /// Presses the button that says `label`.
  func press(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
    press(button(label), file: file, line: line)
  }

  /// Expects `element` within a few seconds.
  func expect(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(
      element.waitForExistence(timeout: 10), "\(element) is missing", file: file, line: line)
  }

  /// Expects `element` to be gone within a few seconds.
  func expectGone(
    _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line
  ) {
    let isGone = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == false"), object: element)
    XCTAssertEqual(
      XCTWaiter().wait(for: [isGone], timeout: 10), .completed, "\(element) is still there",
      file: file, line: line)
  }

  /// Closes the open sheet.
  func closeSheet(file: StaticString = #filePath, line: UInt = #line) {
    let done = button(ChairsideCopy.sheetClose)
    press(done, file: file, line: line)
    expectGone(done, file: file, line: line)
  }

  /// Turns to the next page and expects the reader's new place.
  func turn(to story: Int, file: StaticString = #filePath, line: UInt = #line) {
    press(ChairsideCopy.dockNext, file: file, line: line)
    expect(
      text(ChairsideCopy.storyPosition(current: story, total: 6)), file: file, line: line)
  }

  /// What assistive technology meets, from the first thing to the last.
  func heard() throws -> [String] {
    var labels: [String] = []
    func listen(to node: any XCUIElementSnapshot) {
      let speaks: [XCUIElement.ElementType] = [
        .button, .link, .staticText, .switch, .textField, .textView, .disclosureTriangle,
      ]
      if speaks.contains(node.elementType), !node.label.isEmpty {
        // A button often holds a text that says the same.
        if labels.last != node.label { labels.append(node.label) }
      }
      for child in node.children { listen(to: child) }
    }
    listen(to: try app.snapshot())
    return labels
  }
}
