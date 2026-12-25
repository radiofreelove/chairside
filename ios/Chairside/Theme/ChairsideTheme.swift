import SwiftUI
import UIKit

/// Everything about this reader and this window that changes how the app looks.
///
/// Views read sizes, colors, and durations from here and never decide them. It
/// is a plain value, so a view draws again only when something really changed.
/// The parts that measure text belong to the main actor, like the views that
/// ask for them.
struct ChairsideTheme: Equatable, Sendable {
  private typealias Layout = ChairsideLayoutTokens

  /// The colors of the chosen look.
  var palette = ChairsidePalette.of(dark: false, highContrast: false)

  /// How much larger than standard the text is.
  var scale: Double = 1

  /// The side of the main button.
  var thumbSide = ChairsideThumbSide.right

  /// Whether nothing may move.
  var reducesMotion = false

  /// Whether every surface must be solid.
  var reducesTransparency = false

  /// Whether the reader asked for heavier text.
  var isBold = false

  /// The width of the window or sheet.
  let width: Double

  /// The height of the window or sheet.
  let height: Double

  /// The height that the clock, the camera, or the buttons of a window cover.
  let safeTop: Double

  /// The height that belongs to the home gesture.
  let safeBottom: Double

  /// The width at each side that the camera covers on a phone on its side.
  let safeSides: Double

  /// The margin of a card inside the column, for the words on that card.
  var cardMargin: Double = 0

  /// Creates a theme for a window. The rest starts at its standard value.
  init(
    width: Double, height: Double, safeTop: Double = 0, safeBottom: Double = 0,
    safeSides: Double = 0
  ) {
    self.width = width
    self.height = height
    self.safeTop = safeTop
    self.safeBottom = safeBottom
    self.safeSides = safeSides
  }

  // MARK: The page

  /// The width of the sheet that stories are printed on.
  var columnWidth: Double {
    min(width - 2 * safeSides, Layout.Page.readingWidth + 2 * Layout.Space.xxxl)
  }

  /// The space between the sheet and the edge of the window.
  var columnInset: Double { (width - columnWidth) / 2 }

  /// The side margin of the sheet. Text never runs wider than 680 points.
  var gutter: Double {
    max(Layout.Page.gutter(for: width), (columnWidth - Layout.Page.readingWidth) / 2)
  }

  /// The width of the text itself.
  var textWidth: Double { columnWidth - 2 * (gutter + cardMargin) }

  /// Whether a row of actions becomes one column.
  var stacksRows: Bool { Layout.TextScale.stacksRows(scale: scale, width: width) }

  /// Whether text is so large that nothing but the main button may stay put.
  var isVeryLarge: Bool { scale > Layout.Dock.stackAbove }

  /// How much larger than standard the small drawings are.
  var drawingScale: Double { min(max(scale, 1), Layout.TextScale.stackRowsAbove) }

  /// The space under the dock: its margin, or the strip for the home gesture.
  var bottomMargin: Double { max(Layout.Dock.margin, safeBottom) }

  /// A calm ease of `seconds`, or nil when nothing may move.
  func animation(_ seconds: Double) -> Animation? {
    reducesMotion ? nil : .easeOut(duration: seconds)
  }

  /// The size of `style` in points, for text that may use the room it needs.
  func points(_ style: ChairsideTypeStyle) -> Double {
    Layout.TextScale.pointSize(style.size, scale: scale)
  }
}

@MainActor
extension ChairsideTheme {
  /// The font of `style` at the reader's size and weight.
  ///
  /// The size follows Dynamic Type through `scale`, which adds the reader's own
  /// comfort choice and stops at 3.1 times. That is why the font itself is
  /// fixed. `points` replaces the size, for text that has to fit.
  func font(_ style: ChairsideTypeStyle, points: Double? = nil) -> UIFont {
    // `NSCTFontVariationAttribute` sets the axes of a variable font. The number
    // is the four letters "wght", which name the axis for weight.
    let weightAxis = 0x7767_6874
    let weight = style.weight + (isBold ? 100 : 0)
    let descriptor = UIFontDescriptor(fontAttributes: [
      .name: style.fontName,
      UIFontDescriptor.AttributeName(rawValue: "NSCTFontVariationAttribute"): [
        weightAxis: weight
      ],
    ])
    return UIFont(descriptor: descriptor, size: points ?? self.points(style))
  }

  /// The height of one line of `style` for an already resolved font.
  func lineHeight(for letters: UIFont, in style: ChairsideTypeStyle) -> Double {
    max(letters.lineHeight, letters.pointSize * style.lineHeight)
  }

  /// The height of one line of `style`.
  func lineHeight(_ style: ChairsideTypeStyle, points: Double? = nil) -> Double {
    lineHeight(for: font(style, points: points), in: style)
  }

  /// The width of `text` on one line.
  func width(of text: String, in style: ChairsideTypeStyle, points: Double? = nil) -> Double {
    width(of: text, attributes: attributes(style, points: points))
  }

  /// Whether the numbers of `comparison` stand above their bars.
  func stacks(_ comparison: NumberComparison) -> Bool {
    let base = attributes(ChairsideType.figure, points: nil)
    let widths = [comparison.first, comparison.second].map {
      width(of: $0.value, attributes: base)
    }
    return Layout.TextScale.stacksComparison(
      scale: scale, width: width, value: widths.max() ?? 0, room: textWidth,
      gap: Layout.Space.m)
  }

  /// The height of `text` in a column that is `room` points wide.
  func height(
    of text: String, in style: ChairsideTypeStyle, points: Double? = nil, room: Double
  ) -> Double {
    let letters = font(style, points: points)
    let bounds = (text as NSString).boundingRect(
      with: CGSize(width: room, height: .greatestFiniteMagnitude),
      options: .usesLineFragmentOrigin, attributes: attributes(for: letters, in: style),
      context: nil)
    let lines = (bounds.height / letters.lineHeight).rounded()
    return max(1, lines) * lineHeight(for: letters, in: style)
  }

  /// The largest size that keeps the words of `text` whole in a column that is
  /// `room` points wide.
  ///
  /// With `onOneLine` it also tries to keep the whole text on one line.
  func pointsForWholeWords(
    _ text: String, in style: ChairsideTypeStyle, room: Double, onOneLine: Bool = false
  ) -> Double {
    let basePoints = points(style)
    guard scale > Layout.TextScale.fitFloor, room > 0, room.isFinite else {
      return basePoints
    }
    let baseAttributes = attributes(for: font(style, points: basePoints), in: style)
    func fitted(_ width: Double) -> Double {
      Layout.TextScale.fittedSize(style.size, scale: scale, word: width, room: room)
    }
    if onOneLine {
      let fullWidth = width(of: text, attributes: baseAttributes)
      let line = fitted(fullWidth)
      let lineWidth =
        line == basePoints ? fullWidth : width(of: text, in: style, points: line)
      if lineWidth <= room { return line }
    }
    let widths = Self.wholeParts(of: text).map { width(of: $0, attributes: baseAttributes) }
    return fitted(widths.max() ?? 0)
  }

  /// The parts of `text` that a line never breaks. A line can break at a space
  /// and after a hyphen, but not at a no-break space.
  private static func wholeParts(of text: String) -> [String] {
    var parts = [""]
    for character in text {
      if character.isWhitespace, character != "\u{A0}" {
        parts.append("")
      } else {
        parts[parts.count - 1].append(character)
        if character == "-" { parts.append("") }
      }
    }
    return parts
  }

  private func width(of text: String, attributes: [NSAttributedString.Key: Any]) -> Double {
    (text as NSString).size(withAttributes: attributes).width
  }

  private func attributes(
    for letters: UIFont, in style: ChairsideTypeStyle
  ) -> [NSAttributedString.Key: Any] {
    [.font: letters, .kern: letters.pointSize * style.tracking]
  }

  private func attributes(
    _ style: ChairsideTypeStyle, points: Double?
  ) -> [NSAttributedString.Key: Any] {
    attributes(for: font(style, points: points), in: style)
  }
}

extension ComfortPreferences {
  /// Whether to show the dark look, on a device that `isDarkDevice` describes.
  func isDark(onDarkDevice isDarkDevice: Bool) -> Bool {
    switch look {
    case .match: isDarkDevice
    case .daylight: false
    case .evening: true
    }
  }
}

extension Color {
  /// The color that the design tokens write as `0xRRGGBB`.
  init(token rgb: UInt32) {
    func part(_ shift: UInt32) -> Double { Double((rgb >> shift) & 0xFF) / 255 }
    self.init(.sRGB, red: part(16), green: part(8), blue: part(0))
  }
}

private struct ChairsideThemeKey: EnvironmentKey {
  static let defaultValue = ChairsideTheme(
    width: ChairsideLayoutTokens.Page.minWidth, height: ChairsideLayoutTokens.Page.minHeight)
}

extension EnvironmentValues {
  /// The theme of the window or sheet that a view stands in.
  var theme: ChairsideTheme {
    get { self[ChairsideThemeKey.self] }
    set { self[ChairsideThemeKey.self] = newValue }
  }
}
