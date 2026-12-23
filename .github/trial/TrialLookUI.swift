import UIKit
import XCTest

/// TRIAL: finds out when the app takes the evening look. This file leaves again.
@MainActor
final class TrialLookTests: XCTestCase {
  override func setUp() async throws { continueAfterFailure = true }

  func testNothingBefore() throws { try measure("nothing") { _ in } }

  func testAfterTheContrastAudit() throws { try measure("contrast", auditing: .contrast) }

  func testAfterTheTypeAudit() throws { try measure("dynamicType", auditing: .dynamicType) }

  func testAfterTheClippingAudit() throws { try measure("textClipped", auditing: .textClipped) }

  func testAfterTheRest() throws {
    try measure(
      "the rest", auditing: .all.subtracting([.contrast, .dynamicType, .textClipped]))
  }

  /// The way that Apple describes: the look is there before the app is.
  func testTheLookIsThereFirst() throws {
    XCUIDevice.shared.appearance = .dark
    let start = Date()
    let reader = try AppUnderTest()
    reader.expect(reader.button(ChairsideCopy.dockAbout))
    watch("dark before the launch", since: start, in: reader, for: 6)
  }

  private func measure(_ name: String, auditing part: XCUIAccessibilityAuditType) throws {
    try measure(name) { reader in
      do {
        try reader.app.performAccessibilityAudit(for: part) { _ in true }
      } catch {
        print("TRIAL \(name): the audit ended with \(error)")
      }
    }
  }

  private func measure(_ name: String, after prepare: (AppUnderTest) -> Void) throws {
    XCUIDevice.shared.appearance = .light
    let reader = try AppUnderTest()
    reader.expect(reader.button(ChairsideCopy.dockAbout))
    reader.wait(2)
    prepare(reader)
    let asked = Date()
    XCUIDevice.shared.appearance = .dark
    print("TRIAL \(name): asking took \(seconds(since: asked)), it says \(look)")
    watch(name, since: asked, in: reader, for: 20)

    // Does anything that the reader does bring the look?
    reader.press(ChairsideCopy.dockAbout)
    watch("\(name), with a sheet", since: asked, in: reader, for: 6)
    reader.closeSheet()
    watch("\(name), without the sheet again", since: asked, in: reader, for: 4)
    XCUIDevice.shared.press(.home)
    reader.wait(2)
    reader.app.activate()
    watch("\(name), back from the home screen", since: asked, in: reader, for: 6)
    let back = Date()
    XCUIDevice.shared.appearance = .light
    watch("\(name), daylight again", since: back, in: reader, for: 12)
  }

  private var look: String {
    switch XCUIDevice.shared.appearance {
    case .light: "light"
    case .dark: "dark"
    default: "something else"
    }
  }

  private func watch(_ name: String, since start: Date, in reader: AppUnderTest, for limit: Double) {
    let end = Date(timeIntervalSinceNow: limit)
    var last = -1.0
    while Date() < end {
      let now = brightness()
      if abs(now - last) > 0.01 {
        print("TRIAL \(name): \(String(format: "%.2f", now)) bright after \(seconds(since: start))")
      }
      last = now
      reader.wait(0.3)
    }
    print("TRIAL \(name): at last \(String(format: "%.2f", last)), it says \(look)")
    let picture = XCTAttachment(image: XCUIScreen.main.screenshot().image, quality: .low)
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
  }

  /// How bright the whole screen is, from 0 to 1.
  private func brightness() -> Double {
    guard let picture = XCUIScreen.main.screenshot().image.cgImage else { return 0 }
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

  private func seconds(since start: Date) -> String {
    String(format: "%.1f s", Date().timeIntervalSince(start))
  }
}
