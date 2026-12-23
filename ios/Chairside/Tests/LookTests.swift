import SwiftUI
import UIKit
import XCTest

@testable import Chairside

/// Whether the whole window wears the look of the device, or the one that the
/// reader chose.
///
/// The scene stands in for the device here. A simulator can say that it is dark
/// and leave every app in daylight.
@MainActor
final class LookTests: XCTestCase {
  private var window: UIWindow?
  private var scene: UIWindowScene?

  override func setUp() async throws {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    scene = try XCTUnwrap(scenes.first)
    turnDevice(.light)
  }

  override func tearDown() async throws {
    window?.isHidden = true
    window = nil
    scene?.traitOverrides.remove(UITraitUserInterfaceStyle.self)
    scene = nil
  }

  func testAnOpenPageFollowsTheDevice() async throws {
    try show(try await openEdition())
    try await expectWindow(.light)
    turnDevice(.dark)
    try await expectWindow(.dark)
    turnDevice(.light)
    try await expectWindow(.light)
  }

  func testTheReadersChoiceWinsInTheWholeWindow() async throws {
    let model = try await openEdition()
    try show(model)
    model.updateComfort(look: .evening)
    try await expectWindow(.dark)
    model.updateComfort(look: .daylight)
    turnDevice(.dark)
    try await expectWindow(.light)
    model.updateComfort(look: .match)
    try await expectWindow(.dark)
  }

  // MARK: Helpers

  private func turnDevice(_ style: UIUserInterfaceStyle) {
    scene?.traitOverrides.userInterfaceStyle = style
  }

  private func openEdition() async throws -> ReaderModel {
    let device = try TestDevice(for: self)
    await device.server.serve(try SampleEditions().first())
    return await device.launch()
  }

  private func show(_ model: ReaderModel) throws {
    let window = UIWindow(windowScene: try XCTUnwrap(scene))
    window.rootViewController = UIHostingController(rootView: ReaderWindow(model: model))
    window.makeKeyAndVisible()
    self.window = window
  }

  /// Expects our own colors and those of the system, such as the clock and the
  /// keyboard, to have the same look within a few seconds.
  private func expectWindow(
    _ style: UIUserInterfaceStyle, file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let window = try XCTUnwrap(window)
    let palette = ChairsidePalette.of(dark: style == .dark, highContrast: false)
    let expected = WcagColor(palette.canvas).channels
    var found: [Int] = []
    for _ in 0..<20 {
      try await Task.sleep(for: .seconds(0.25))
      found = try canvas(of: window)
      if zip(found, expected).allSatisfy({ abs($0 - $1) <= 3 }) { break }
    }
    XCTAssertTrue(
      zip(found, expected).allSatisfy { abs($0 - $1) <= 3 },
      "The page is \(found) and not \(expected)", file: file, line: line)
    XCTAssertEqual(window.traitCollection.userInterfaceStyle, style, file: file, line: line)
  }

  /// The color in the lower left corner, where nothing stands on the canvas.
  private func canvas(of window: UIWindow) throws -> [Int] {
    let corner = CGRect(x: 2, y: window.bounds.maxY - 3, width: 1, height: 1)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let picture = UIGraphicsImageRenderer(bounds: corner, format: format).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let image = try XCTUnwrap(picture.cgImage)
    var bytes = [UInt8](repeating: 0, count: 4)
    bytes.withUnsafeMutableBytes { memory in
      let context = CGContext(
        data: memory.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
      context?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    return bytes.prefix(3).map { Int($0) }
  }
}
