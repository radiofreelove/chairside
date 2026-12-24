import XCTest

/// The app in a small window, as iPadOS 26 allows it.
extension AppUnderTest {
  /// The buttons that iPadOS draws on a small window.
  var windowButtons: CGRect {
    XCUIApplication(bundleIdentifier: "com.apple.springboard")
      .buttons["window-controls:com.readchairside.app"].frame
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

  /// Pushes a small window up until it touches the top of the screen.
  func pushWindowToTheTop(file: StaticString = #filePath, line: UInt = #line) {
    let window = app.windows.firstMatch
    let edge = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
      .withOffset(CGVector(dx: 0, dy: 8))
    edge.press(
      forDuration: 0.4, thenDragTo: edge.withOffset(CGVector(dx: 0, dy: -window.frame.minY)),
      withVelocity: .fast, thenHoldForDuration: 0)
    wait(2)
    if window.frame.minY > 0 {
      fail("The window stays \(window.frame.minY) points down", file: file, line: line)
    }
  }

  /// Gives the window its full size again, with two taps beside its buttons.
  func fillScreen(file: StaticString = #filePath, line: UInt = #line) {
    let window = app.windows.firstMatch
    let screen = XCUIScreen.main.screenshot().image.size
    for _ in 0..<3 where window.frame.size != screen {
      window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        .withOffset(CGVector(dx: 0, dy: windowButtons.midY - window.frame.minY))
        .doubleTap()
      wait(2)
    }
    if window.frame.size != screen {
      fail("The window stays at \(window.frame)", file: file, line: line)
    }
  }
}
