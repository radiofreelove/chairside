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
  ///
  /// GitHub hands over an empty value where a machine has no setting of its own.
  static let machine = ProcessInfo.processInfo.environment.filter { !$0.value.isEmpty }

  /// The app itself.
  let app = XCUIApplication()

  /// The headlines of the sample edition.
  let headlines: [String]

  /// Starts the app by day on a device with this `textSize`. With `remembers` it
  /// still knows what the last start saved.
  init(
    answer: Answer = .edition, textSize: UIContentSizeCategory = .large,
    remembers: Bool = false
  ) throws {
    let file = try Self.sampleFile()
    let envelope = try XCTUnwrap((file["envelopes"] as? [String: Any])?["first"])
    let edition = try JSONSerialization.data(withJSONObject: envelope)
    headlines = try Self.headlines(in: edition)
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
    XCUIDevice.shared.appearance = .light
    app.launch()
    expectLook(.light)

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

  private static func headlines(in signedEdition: Data) throws -> [String] {
    let envelope = try JSONDecoder().decode(ChairsideEditionEnvelope.self, from: signedEdition)
    let payload = try XCTUnwrap(Data(base64Encoded: envelope.payload))
    return try JSONDecoder().decode(ChairsideEdition.self, from: payload).stories.map(\.headline)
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

  /// Moves the page until a finger can reach `element`.
  func reveal(
    _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line
  ) {
    guard element.waitForExistence(timeout: 10) else {
      return fail("\(element) is missing", file: file, line: line)
    }
    // A sheet that is still on its way takes no touches yet.
    let patience = Date(timeIntervalSinceNow: 3)
    while !element.isHittable, Date() < patience { wait(0.2) }
    for _ in 0..<60 {
      if element.isHittable { return }
      guard element.exists else {
        return fail("\(element) went away", file: file, line: line)
      }
      movePage(by: app.windows.firstMatch.frame.midY - element.frame.midY)
    }
    fail("\(element) is out of reach", file: file, line: line)
  }

  /// Drags the page by `distance` points, or as far as one drag can.
  ///
  /// The finger is slow and rests before it lets go. After a flick the page
  /// would run past its goal, and a flick downward can close a sheet.
  private func movePage(by distance: Double) {
    let window = app.windows.firstMatch
    // A shorter drag would count as a tap.
    let length = min(max(abs(distance), 40), window.frame.height * 0.45)
    let start = window.coordinate(
      withNormalizedOffset: CGVector(dx: 0.5, dy: distance < 0 ? 0.6 : 0.3))
    let end = start.withOffset(CGVector(dx: 0, dy: distance < 0 ? -length : length))
    start.press(
      forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
  }

  /// Drags the corner of the window until it is as narrow as a phone.
  func shrinkWindow(file: StaticString = #filePath, line: UInt = #line) {
    let window = app.windows.firstMatch
    for _ in 0..<5 where window.frame.width > 450 {
      let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
        .withOffset(CGVector(dx: -5, dy: -5))
      corner.press(
        forDuration: 0.4, thenDragTo: corner.withOffset(CGVector(dx: -250, dy: -250)),
        withVelocity: .slow, thenHoldForDuration: 0.4)
      wait(1)
    }
    if window.frame.width > 450 {
      fail("The window stays \(window.frame.width) points wide", file: file, line: line)
    }
  }

  /// Lets `seconds` pass.
  func wait(_ seconds: Double) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
  }

  /// Ends the test, with a note and a picture of what was there instead.
  private func fail(_ problem: String, file: StaticString, line: UInt) {
    let state = app.state == .runningForeground ? "The app is open" : "The app is gone"
    let labels = (try? shown())?.prefix(60).joined(separator: " | ") ?? "nothing"
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = "Problem"
    picture.lifetime = .keepAlways
    XCTContext.runActivity(named: problem) { $0.add(picture) }
    XCTFail("\(problem). \(state) and shows: \(labels)", file: file, line: line)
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
    if !element.waitForExistence(timeout: 10) {
      fail("\(element) is missing", file: file, line: line)
    }
  }

  /// Expects `element` to be gone within a few seconds.
  func expectGone(
    _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line
  ) {
    if !element.waitForNonExistence(timeout: 10) {
      fail("\(element) is still there", file: file, line: line)
    }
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

  /// Chooses the evening look, as a reader does.
  ///
  /// The device is no help here. A simulator can say that it is dark while every
  /// app on it stays light (seen on iOS 26.5). That the app follows the device is
  /// the business of `LookTests`.
  func chooseEvening(file: StaticString = #filePath, line: UInt = #line) {
    press(ChairsideCopy.dockComfort, file: file, line: line)
    press(ChairsideCopy.lookEvening, file: file, line: line)
    closeSheet(file: file, line: line)
    expectLook(.dark, file: file, line: line)
  }

  // MARK: Looking

  /// Expects the app to wear `look` within a few seconds. A test of the evening
  /// that sees the day would prove nothing.
  func expectLook(
    _ look: XCUIDevice.Appearance, file: StaticString = #filePath, line: UInt = #line
  ) {
    let patience = Date(timeIntervalSinceNow: 10)
    while Date() < patience {
      if (Self.brightness() > 0.3) == (look == .light) { return }
      wait(0.2)
    }
    fail("The app is not \(look == .light ? "light" : "dark")", file: file, line: line)
  }

  /// Waits until nothing on the screen moves any more.
  func waitForRest() {
    let patience = Date(timeIntervalSinceNow: 5)
    var last = -1.0
    while Date() < patience {
      let now = Self.brightness()
      if abs(now - last) < 0.002 { return }
      last = now
      wait(0.2)
    }
  }

  /// How bright the whole screen is, from 0 to 1.
  private static func brightness() -> Double {
    guard let picture = XCUIScreen.main.screenshot().image.cgImage else { return 0 }
    // Drawn this small, each dot is the average of a large part of the screen.
    let side = 16
    var dots = [UInt8](repeating: 0, count: side * side)
    dots.withUnsafeMutableBytes { memory in
      let context = CGContext(
        data: memory.baseAddress, width: side, height: side, bitsPerComponent: 8,
        bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue)
      context?.interpolationQuality = .high
      context?.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
    }
    return Double(dots.reduce(0) { $0 + Int($1) }) / Double(dots.count * 255)
  }

  /// A picture of the screen, with whatever lies over the page.
  func look(at name: String) throws -> AuditedScreen {
    let window = app.windows.firstMatch.frame
    let done = button(ChairsideCopy.sheetClose)
    let hasSheet = done.exists
    var covers: [AuditedScreen.Cover] = []
    if hasSheet {
      // Words fade out above the bar with `Done`.
      let top = done.frame.minY - ChairsideLayoutTokens.Space.s - ChairsideLayoutTokens.Space.xl
      covers.append(
        AuditedScreen.Cover(
          frame: CGRect(x: 0, y: top, width: window.maxX, height: window.maxY - top),
          labels: [ChairsideCopy.sheetClose]))
    } else {
      func search(_ node: any XCUIElementSnapshot) {
        if ["header", "dock"].contains(node.identifier) {
          var frame = node.frame
          // The page fades out behind the dock and does not come back under it.
          if node.identifier == "dock" { frame.size.height = window.maxY - frame.minY }
          covers.append(AuditedScreen.Cover(frame: frame, labels: Self.labels(in: node)))
        }
        for child in node.children { search(child) }
      }
      search(try app.snapshot())
    }
    return AuditedScreen(
      name: name, picture: XCUIScreen.main.screenshot().image, hasSheet: hasSheet,
      covers: covers, headlines: Set(headlines),
      sheetTitles: [
        ChairsideCopy.filterTitle, ChairsideCopy.comfortTitle, ChairsideCopy.visitTitle,
        ChairsideCopy.aboutTitle,
      ])
  }

  private static func labels(in node: any XCUIElementSnapshot) -> Set<String> {
    node.children.reduce(into: [node.label]) { $0.formUnion(labels(in: $1)) }
  }

  /// Everything on the screen that has words, sorted from the back to the front.
  /// VoiceOver reads in another order, which `ReadingOrderTests` checks.
  private func shown() throws -> [String] {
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
