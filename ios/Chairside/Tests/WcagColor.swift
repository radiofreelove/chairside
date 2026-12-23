import Foundation
import XCTest

/// A color with the light and contrast that WCAG 2.2 defines.
struct WcagColor {
  /// The red, green, and blue channels, from 0 to 255.
  let channels: [Int]

  /// Reads a color written as `#RRGGBB`.
  init(hex: String) throws {
    XCTAssertTrue(hex.hasPrefix("#") && hex.count == 7, "\(hex) is not a color")
    let value = try XCTUnwrap(UInt32(hex.dropFirst(), radix: 16), "\(hex) is not a color")
    self.init(value)
  }

  /// Splits a 24-bit color into its channels.
  init(_ value: UInt32) {
    channels = [16, 8, 0].map { Int(value >> $0 & 0xFF) }
  }

  /// The relative luminance, from 0 for black to 1 for white.
  var luminance: Double {
    zip([0.2126, 0.7152, 0.0722], channels).reduce(0) { sum, part in
      let value = Double(part.1) / 255
      let linear = value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
      return sum + part.0 * linear
    }
  }

  /// The contrast ratio with another color, from 1 to 21.
  func contrast(with other: WcagColor) -> Double {
    let lighter = max(luminance, other.luminance)
    let darker = min(luminance, other.luminance)
    return (lighter + 0.05) / (darker + 0.05)
  }

  /// Whether the color stays clear of hospital blue.
  var passesBlueCeiling: Bool {
    Double(channels[2]) / 255 <= Double(max(channels[0], channels[1])) / 255 + 0.08
  }
}
