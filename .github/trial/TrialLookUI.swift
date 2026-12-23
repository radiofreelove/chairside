import UIKit
import XCTest

/// TRIAL: does the simulator take a new look at all? Apple's own Settings app is
/// asked too, because Chairside cannot be at fault there. This file leaves again.
@MainActor
final class TrialLookTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  func testSettingsAndChairside() throws {
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    let turns: [(String, XCUIDevice.Appearance)] = [
      ("dark", .dark), ("light", .light), ("dark", .dark),
    ]
    for (name, look) in turns {
      XCUIDevice.shared.appearance = look
      settings.launch()
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 3))
      print("TRIAL asked for \(name): Settings is \(brightness()) bright")
      settings.terminate()
      let reader = try AppUnderTest(look: look)
      print("TRIAL asked for \(name): Chairside starts \(brightness()) bright")
      let other = look == .dark ? XCUIDevice.Appearance.light : .dark
      XCUIDevice.shared.appearance = other
      reader.wait(4)
      print("TRIAL asked for the other look while it is open: \(brightness()) bright")
      reader.app.terminate()
    }
    XCUIDevice.shared.appearance = .light
  }

  /// How bright the whole screen is, from 0 to 1.
  private func brightness() -> String {
    guard let picture = XCUIScreen.main.screenshot().image.cgImage else { return "?" }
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
    let sum = dots.reduce(0) { $0 + Int($1) }
    return String(format: "%.2f", Double(sum) / Double(dots.count * 255))
  }
}
