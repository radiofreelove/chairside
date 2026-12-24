import UIKit
import XCTest

/// TRIAL: a window at the top of an iPad's screen, the ways back to its full
/// size, and the corners of an iPhone. This file leaves again.
@MainActor
final class TrialTopTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  func testAWindowAtTheTop() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("Only an iPad") }
    let reader = try AppUnderTest()
    print("TRIAL top: at the start \(reader.app.windows.firstMatch.frame)")
    reader.shrinkWindow()
    report("in the middle", reader)
    take("1 middle")
    reader.pushWindowToTheTop()
    report("at the top", reader)
    take("2 top")
    reader.press(ChairsideCopy.dockAbout)
    reader.waitForRest()
    print("TRIAL top: title of a sheet \(reader.text(ChairsideCopy.aboutTitle).frame)")
    take("3 top, a sheet")
    reader.closeSheet()
    reader.reveal(reader.button(ChairsideCopy.layerTwoToggle))
    report("at the top, strip", reader)
    take("4 top, strip")
    reader.app.terminate()
    let large = try AppUnderTest(textSize: .accessibilityExtraExtraExtraLarge)
    report("at the top, largest text", large)
    take("5 top, largest text")
  }

  func testTheWaysBack() throws {
    guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("Only an iPad") }
    let reader = try AppUnderTest()
    let window = reader.app.windows.firstMatch
    func back(_ way: String, atTheTop: Bool, _ act: () -> Void) {
      reader.shrinkWindow()
      if atTheTop { reader.pushWindowToTheTop() }
      let before = window.frame
      act()
      reader.wait(2)
      print("TRIAL back: \(way) from \(before) to \(window.frame)")
      take("back \(way)")
    }
    func twoTaps(_ height: Double) {
      window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        .withOffset(CGVector(dx: 0, dy: height)).doubleTap()
    }
    for atTheTop in [false, true] {
      let place = atTheTop ? "top" : "middle"
      back("8 points, \(place)", atTheTop: atTheTop) { twoTaps(8) }
      back("beside the buttons, \(place)", atTheTop: atTheTop) {
        twoTaps(reader.windowButtons.midY - window.frame.minY)
      }
      back("fillScreen, \(place)", atTheTop: atTheTop) { reader.fillScreen() }
    }
    back("the buttons themselves", atTheTop: false) {
      let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      system.buttons["window-controls:com.readchairside.app"].tap()
      reader.wait(1)
      for line in system.debugDescription.split(separator: "\n") where line.contains("abel: '") {
        print("TRIAL springboard \(line.trimmingCharacters(in: .whitespaces).prefix(220))")
      }
    }
    reader.fillScreen()
  }

  func testCornersOfAPhone() throws {
    guard UIDevice.current.userInterfaceIdiom == .phone else { throw XCTSkip("A phone") }
    let reader = try AppUnderTest()
    for sheet in [ChairsideCopy.dockFilter, ChairsideCopy.dockAbout] {
      reader.press(sheet)
      reader.waitForRest()
      reader.closeSheet()
    }
    XCUIDevice.shared.orientation = .landscapeLeft
    reader.wait(2)
    print("TRIAL phone on its side: \(reader.text(ChairsideCopy.mastheadTitle).frame)")
    take("phone on its side")
    reader.press(ChairsideCopy.dockAbout)
    reader.waitForRest()
    take("phone on its side, a sheet")
    XCUIDevice.shared.orientation = .portrait
    reader.wait(2)
  }

  private func report(_ place: String, _ reader: AppUnderTest) {
    print(
      "TRIAL top: \(place): window \(reader.app.windows.firstMatch.frame), buttons "
        + "\(reader.windowButtons), name \(reader.text(ChairsideCopy.mastheadTitle).frame)")
  }

  private func take(_ name: String) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
  }
}
