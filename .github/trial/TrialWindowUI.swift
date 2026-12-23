import UIKit
import XCTest

/// TRIAL: looks at every page and sheet in a small window on an iPad, and finds
/// out how a window gets back to its full size. This file leaves again.
@MainActor
final class TrialWindowTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  func testASmallWindow() throws {
    let reader = try AppUnderTest()
    print("TRIAL window at the start: \(reader.app.windows.firstMatch.frame)")
    reader.shrinkWindow()
    print("TRIAL window made small: \(reader.app.windows.firstMatch.frame)")
    take("1 first story")
    let sheets = [
      (ChairsideCopy.dockFilter, ChairsideCopy.filterTitle),
      (ChairsideCopy.dockComfort, ChairsideCopy.comfortTitle),
      (ChairsideCopy.dockVisitPrep, ChairsideCopy.visitTitle),
      (ChairsideCopy.dockAbout, ChairsideCopy.aboutTitle),
    ]
    for (button, title) in sheets {
      reader.press(button)
      reader.expect(reader.button(ChairsideCopy.sheetClose))
      reader.waitForRest()
      let labels = NSPredicate(format: "label == %@", title)
      let frames = reader.app.descendants(matching: .any).matching(labels)
        .allElementsBoundByIndex.map(\.frame)
      print("TRIAL sheet \(title): \(frames)")
      take("2 sheet \(title)")
      reader.closeSheet()
    }
    reader.reveal(reader.any(ChairsideCopy.layerTwoToggle))
    take("3 further down")
    for story in 2...6 { reader.turn(to: story) }
    take("4 last story")
    reader.press(ChairsideCopy.dockNext)
    reader.expect(reader.text(ChairsideCopy.endCardHeadline))
    take("5 the end")
    reader.app.terminate()

    let large = try AppUnderTest(textSize: .accessibilityExtraExtraExtraLarge)
    print("TRIAL window after a new start: \(large.app.windows.firstMatch.frame)")
    large.shrinkWindow()
    take("6 largest text")
    large.press(ChairsideCopy.dockNext)
    large.waitForRest()
    take("7 largest text, second story")
  }

  func testTheWayBackToTheFullScreen() throws {
    let reader = try AppUnderTest()
    let window = reader.app.windows.firstMatch
    print("TRIAL back: at the start \(window.frame)")
    let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    reader.shrinkWindow()
    print("TRIAL back: small \(window.frame)")
    for line in system.debugDescription.split(separator: "\n") where line.contains("abel: '") {
      print("TRIAL springboard \(line.trimmingCharacters(in: .whitespaces).prefix(220))")
    }

    let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
      .withOffset(CGVector(dx: 0, dy: 8))
    top.doubleTap()
    reader.wait(2)
    print("TRIAL back: after two taps on the top \(window.frame)")
    take("back two taps")

    reader.shrinkWindow()
    let handle = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
      .withOffset(CGVector(dx: 0, dy: 8))
    handle.press(
      forDuration: 0.4, thenDragTo: handle.withOffset(CGVector(dx: 0, dy: -window.frame.minY)),
      withVelocity: .fast, thenHoldForDuration: 0)
    reader.wait(2)
    print("TRIAL back: after a push to the top \(window.frame)")
    take("back pushed to the top")

    reader.shrinkWindow()
    let dots = window.coordinate(withNormalizedOffset: .zero)
      .withOffset(CGVector(dx: 41, dy: 29))
    dots.tap()
    reader.wait(1)
    take("back after a tap on the buttons")
    for line in system.debugDescription.split(separator: "\n") where line.contains("abel: '") {
      print("TRIAL springboard open \(line.trimmingCharacters(in: .whitespaces).prefix(220))")
    }
    print("TRIAL back: after a tap on the buttons \(window.frame)")
  }

  private func take(_ name: String) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
  }
}
