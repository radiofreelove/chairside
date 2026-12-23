import UIKit
import XCTest

/// TRIAL: puts the app into a small window on an iPad and looks at its upper
/// left corner, where iPadOS 26 draws the buttons of a window. On a phone it
/// only turns the device. This file leaves again.
@MainActor
final class TrialWindowTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  func testTheCornerOfASmallWindow() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { return try turnThePhone() }
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    settings.launch()
    wait(3)
    take("settings", of: settings)
    for words in ["Multitasking", "Windowed Apps"] {
      let row = settings.descendants(matching: .any)
        .matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
      for _ in 0..<6 where !row.exists || !row.isHittable { settings.swipeUp() }
      print("TRIAL \(words): exists \(row.exists)")
      if row.exists { row.tap() }
      wait(2)
      take(words, of: settings)
    }
    settings.terminate()

    let reader = try AppUnderTest()
    wait(2)
    take("first look", of: reader.app)
    for distance in [260.0, 200, 160, 160] {
      let window = reader.app.windows.firstMatch
      let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
        .withOffset(CGVector(dx: -5, dy: -5))
      corner.press(
        forDuration: 0.4, thenDragTo: corner.withOffset(CGVector(dx: -distance, dy: -distance)),
        withVelocity: .slow, thenHoldForDuration: 0.4)
      wait(2)
      print("TRIAL window after a drag of \(distance): \(window.frame)")
      take("after \(distance)", of: reader.app)
    }
  }

  private func turnThePhone() throws {
    let reader = try AppUnderTest()
    wait(1)
    take("upright", of: reader.app)
    XCUIDevice.shared.orientation = .landscapeLeft
    wait(2)
    take("on its side", of: reader.app)
    XCUIDevice.shared.orientation = .portrait
    wait(1)
  }

  private func wait(_ seconds: Double) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
  }

  private func take(_ name: String, of app: XCUIApplication) {
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
    for line in app.debugDescription.split(separator: "\n").prefix(60) {
      print("TRIAL \(name) \(line.prefix(200))")
    }
  }
}
