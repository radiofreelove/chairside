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

    /// A newer signed edition that retracts the first story.
    case retractedEdition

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

  /// The headlines of the sample edition's stories, in order.
  let headlines: [String]

  /// Starts the app by day on a device with this `textSize`. With `remembers` it
  /// still knows what the last start saved.
  init(
    answer: Answer = .edition, textSize: UIContentSizeCategory = .large,
    remembers: Bool = false
  ) throws {
    let file = try Self.sampleFile()
    let envelopes = try XCTUnwrap(file["envelopes"] as? [String: Any])
    let firstEnvelope = try XCTUnwrap(envelopes["first"])
    let firstObject = try XCTUnwrap(firstEnvelope as? [String: Any])
    let payload = try XCTUnwrap(firstObject["payload"] as? String)
    let payloadData = try XCTUnwrap(Data(base64Encoded: payload))
    let decoded = try XCTUnwrap(
      JSONSerialization.jsonObject(with: payloadData) as? [String: Any])
    let stories = try XCTUnwrap(decoded["stories"] as? [[String: Any]])
    headlines = try stories.map { try XCTUnwrap($0["headline"] as? String) }
    let selectedEnvelope =
      answer == .retractedEdition ? try XCTUnwrap(envelopes["second"]) : firstEnvelope
    let edition = try JSONSerialization.data(withJSONObject: selectedEnvelope)
    let key = try XCTUnwrap((file["trusted_keys"] as? [String: String])?.first)

    var settings = [
      "CHAIRSIDE_TEST_NOW": try XCTUnwrap(file["now"] as? String),
      "CHAIRSIDE_TEST_KEY_ID": key.key,
      "CHAIRSIDE_TEST_KEY": key.value,
    ]
    settings["CHAIRSIDE_TEST_ANSWER"] =
      switch answer {
      case .edition, .retractedEdition: String(decoding: edition, as: UTF8.self)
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

  // MARK: Finding

  /// The kinds of elements that can be pressed.
  static let controls: Set<XCUIElement.ElementType> = [.button, .switch, .link]

  /// The names of what stays in its place while the page moves under it.
  static let covers: Set<String> = ["header", "dock"]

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

  /// Moves the page until a finger can reach `element` and the page stands still.
  ///
  /// The system alone cannot tell. It also says yes when a last bit of a button
  /// looks out from under the dock, and a press on such a bit can go nowhere. So the
  /// middle of the element has to be in the open.
  func reveal(
    _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line
  ) {
    guard element.waitForExistence(timeout: 10) else {
      return fail("\(element) is missing", file: file, line: line)
    }
    // A sheet that is still on its way takes no touches yet.
    let patience = Date(timeIntervalSinceNow: 3)
    while !element.isHittable, Date() < patience { wait(0.2) }
    // Where its middle was after each drag, and how many drags in a row did nothing.
    var trail: [Double] = []
    var idle = 0
    // How often it was in reach and still on its way.
    var restless = 0
    for _ in 0..<60 {
      guard let goal = try? element.snapshot(), let page = try? currentPage() else {
        // A busy app does not always answer.
        if element.exists { continue }
        return fail("\(element) went away", file: file, line: line)
      }
      let isOpen = page.isInReach(goal.frame, label: goal.label)
      // Nobody presses plain text, and the system is often wrong about it.
      if isOpen, goal.elementType == .staticText || element.isHittable {
        // A page that still moves takes a press as the order to stop. Only a second
        // snapshot can tell: in a small window of an iPad, `frame` never agrees with
        // the first one (seen 2026-12-24).
        wait(0.2)
        if let next = try? element.snapshot(),
          abs(next.frame.midY - goal.frame.midY) < 0.5,
          abs(next.frame.midX - goal.frame.midX) < 0.5
        {
          return
        }
        restless += 1
        continue
      }
      let middle = Double(goal.frame.midY).rounded()
      let hasMoved = trail.last.map { abs($0 - middle) >= 20 } ?? true
      idle = hasMoved ? 0 : idle + 1
      if idle == 9 { break }
      trail.append(middle)
      movePage(by: page.middle - goal.frame.midY, attempt: idle)
    }
    let history = "Its middle was at \(trail), and \(restless) times it was in reach but moved"
    fail("\(element) is out of reach. \(history)", file: file, line: line)
  }

  /// Drags the page by `distance` points, or as far as one drag can.
  ///
  /// The finger is slow and rests before it lets go. After a quick one the page runs
  /// on, by 140 to 200 points (measured 2026-12-24), and on a small screen it could
  /// swing past its goal and back for ever. Only a long way starts with quick ones.
  ///
  /// A busy simulator sometimes sees nothing but the end of a drag, and then the
  /// page stays where it is (seen 2026-12-24). Each further `attempt` starts at
  /// another place, and is always slow.
  func movePage(by distance: Double, attempt: Int = 0) {
    let window = app.windows.firstMatch
    let longest = Double(window.frame.height) * 0.45
    // A shorter drag would count as a tap.
    let length = min(max(abs(distance), 40), longest)
    let places = [0.5, 0.25, 0.75]
    let start = window.coordinate(
      withNormalizedOffset: CGVector(dx: places[attempt % 3], dy: distance < 0 ? 0.6 : 0.3))
    let end = start.withOffset(CGVector(dx: 0, dy: distance < 0 ? -length : length))
    let isFirst = attempt == 0
    let isQuick = isFirst && abs(distance) > longest
    start.press(
      forDuration: isFirst ? 0.05 : 0.2, thenDragTo: end,
      withVelocity: isQuick ? .default : .slow, thenHoldForDuration: isQuick ? 0.1 : 0.5)
  }

  /// Lets `seconds` pass.
  func wait(_ seconds: Double) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
  }

  /// Ends the test, with a note and a picture of what was there instead.
  func fail(_ problem: String, file: StaticString, line: UInt) {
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

  /// Presses the button that says `label` and expects `result` to come true.
  ///
  /// GitHub's simulators lose a press now and then, with the button in plain sight
  /// (seen 2026-12-24). The way through all screens has more than a thousand presses
  /// in one run, so it asks a second time, and the log says so. The journeys of a
  /// reader press once: there, a button that needs two is a fault of the app.
  func insist(
    on label: String, file: StaticString = #filePath, line: UInt = #line,
    until result: () -> Bool
  ) {
    press(label, file: file, line: line)
    if comesTrue(result) { return }
    print("LET PASS A press on \"\(label)\" did nothing, so another one follows")
    press(label, file: file, line: line)
    if !comesTrue(result) { fail("\"\(label)\" does nothing", file: file, line: line) }
  }

  /// Whether `result` becomes true within a few seconds.
  private func comesTrue(_ result: () -> Bool) -> Bool {
    let patience = Date(timeIntervalSinceNow: 10)
    while Date() < patience {
      if result() { return true }
      wait(0.2)
    }
    return false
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

  /// The close button at the bottom of an open sheet.
  private func sheetCloseButton() -> XCUIElement {
    let identified = app.buttons["sheetClose"].firstMatch
    return identified.exists ? identified : button(ChairsideCopy.sheetClose)
  }

  /// Closes the open sheet.
  func closeSheet(file: StaticString = #filePath, line: UInt = #line) {
    let done = sheetCloseButton()
    press(done, file: file, line: line)
    expectGone(done, file: file, line: line)
  }

  /// Turns to the next page and expects the reader's new place.
  func turn(
    to story: Int, of total: Int = 6, file: StaticString = #filePath, line: UInt = #line
  ) {
    press(ChairsideCopy.dockNext, file: file, line: line)
    expect(
      text(ChairsideCopy.storyPosition(current: story, total: total)), file: file, line: line)
  }

  /// Opens the sheet behind the button that says `label`, calls `use`, and closes
  /// the sheet again. It insists on both.
  func visitSheet(
    behind label: String, file: StaticString = #filePath, line: UInt = #line,
    use: () throws -> Void
  ) rethrows {
    let done = app.buttons["sheetClose"].firstMatch
    insist(on: label, file: file, line: line) { done.exists }
    let closeLabel = done.label
    try use()
    insist(on: closeLabel, file: file, line: line) { !done.exists }
  }

  /// Chooses the evening look, as a reader does.
  ///
  /// The device is no help here. A simulator can say that it is dark while every
  /// app on it stays light (seen on iOS 26.5). That the app follows the device is
  /// the business of `LookTests`.
  func chooseEvening(file: StaticString = #filePath, line: UInt = #line) {
    visitSheet(behind: ChairsideCopy.dockComfort, file: file, line: line) {
      insist(on: ChairsideCopy.lookEvening, file: file, line: line) { Self.isDark }
    }
    expectLook(.dark, file: file, line: line)
  }

  // MARK: Looking

  /// Expects the app to wear `look` within a few seconds. A test of the evening
  /// that sees the day would prove nothing.
  func expectLook(
    _ look: XCUIDevice.Appearance, file: StaticString = #filePath, line: UInt = #line
  ) {
    if comesTrue({ Self.isDark == (look == .dark) }) { return }
    fail("The app is not \(look == .light ? "light" : "dark")", file: file, line: line)
  }

  /// Whether the screen is as dark as in the evening.
  private static var isDark: Bool { brightness() <= 0.3 }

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

  /// A picture of the screen, and where everything is on it.
  func look(at name: String) throws -> AuditedScreen {
    let page = try currentPage()
    return AuditedScreen(name: name, picture: XCUIScreen.main.screenshot().image, page: page)
  }

  /// Where everything is at this moment.
  private func currentPage() throws -> CoveredPage {
    let all = try app.snapshot()
    let window = all.children.first { $0.elementType == .window }
    var page = CoveredPage(window: window?.frame ?? all.frame)
    var done: (frame: CGRect, label: String)?
    var sheetBar: (frame: CGRect, labels: Set<String>)?
    // The scroll bar of a page starts below whatever stays at the top.
    var top: CGFloat?
    func search(_ node: any XCUIElementSnapshot) {
      if Self.controls.contains(node.elementType) {
        page.controls.append(node.frame)
        if done == nil,
          node.identifier == "sheetClose" || node.label == ChairsideCopy.sheetClose
        {
          done = (node.frame, node.label)
        }
      }
      if sheetBar == nil, node.identifier == "sheetBottomBar", !node.frame.isEmpty {
        sheetBar = (node.frame, Self.labels(in: node))
      }
      if Self.covers.contains(node.identifier) {
        var frame = node.frame
        // The page fades out behind the dock and does not come back under it.
        if node.identifier == "dock" { frame.size.height = page.window.maxY - frame.minY }
        page.covers.append(CoveredPage.Cover(frame: frame, labels: Self.labels(in: node)))
      }
      if top == nil, node.elementType == .scrollView {
        top = node.children.first { $0.label.hasPrefix("Vertical scroll bar") }?.frame.minY
      }
      for child in node.children { search(child) }
    }
    search(all)
    if let top { page.coverClock(downTo: top) }
    if let done {
      // A sheet lies over the header and the dock as well. Its words fade out above
      // the pinned bottom bar, which holds any footer control above `Done`.
      let barTop = sheetBar?.frame.minY ?? (done.frame.minY - ChairsideLayoutTokens.Space.s)
      let top = barTop - ChairsideLayoutTokens.Space.xl
      let bar = CGRect(
        x: 0, y: top, width: page.window.maxX, height: page.window.maxY - top)
      var labels = sheetBar?.labels ?? []
      labels.insert(done.label)
      page.hasSheet = true
      page.covers = [CoveredPage.Cover(frame: bar, labels: labels)]
    }
    return page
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
