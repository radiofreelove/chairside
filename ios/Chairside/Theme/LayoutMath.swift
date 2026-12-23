import Foundation

extension ChairsideLayoutTokens.TextScale {
  /// The scale to draw with, from the device's own scale and the reader's
  /// choice in the comfort sheet.
  static func effective(device: Double, comfort choice: ChairsideComfortSize) -> Double {
    let base = device.isNaN ? 1 : device
    return min(max(base * comfort(choice), least), most)
  }

  /// The size of a text style that measures `size` points at a scale of 1.
  ///
  /// Paragraphs grow in full. A headline stops at 56 points, and never before
  /// it has doubled, so its longest word still has room.
  static func pointSize(_ size: Double, scale: Double) -> Double {
    min(size * scale, max(size * 2, stopGrowingAt))
  }

  /// The size at which the longest word of a headline or a label stays whole.
  ///
  /// `word` is the width of that word at its full size, and `room` is the width
  /// of the column. Paragraphs do not use this: they keep the reader's size.
  static func fittedSize(_ size: Double, scale: Double, word: Double, room: Double) -> Double {
    let full = pointSize(size, scale: scale)
    if word <= room { return full }
    // Half a percent to spare, because a word is not always drawn exactly as
    // much narrower as its size is smaller.
    return max(full * room / word * 0.995, size * min(scale, fitFloor))
  }

  /// Whether a row of actions should become one column.
  static func stacksRows(scale: Double, width: Double) -> Bool {
    scale > stackRowsAbove || width < stackRowsBelowWidth
  }

  /// Whether two compared numbers stand above their bars and not beside them.
  ///
  /// `value` is the width of the longer number, `room` the width of the column,
  /// and `gap` the space between a number and its bar.
  static func stacksComparison(
    scale: Double, width: Double, value: Double, room: Double, gap: Double
  ) -> Bool {
    stacksRows(scale: scale, width: width)
      || room - value - gap < captionBesideNumber * scale
  }
}

extension ChairsideLayoutTokens.Page {
  /// The space at each side of a page that is `width` points wide.
  static func gutter(for width: Double) -> Double {
    width < compactBelow ? gutterCompact : gutter
  }
}

/// How the six buttons of the dock are arranged.
///
/// Every arrangement keeps all six buttons at 56 points or more with 8 points
/// between them.
enum DockLayout: String, Hashable, Sendable {
  /// Four tools above the two buttons that turn the page.
  case twoRows

  /// Everything side by side.
  case oneRow

  /// Only the main button floats. The others follow the story as full rows.
  case stacked

  /// The arrangement for a container of `width` with text at `scale`.
  ///
  /// Two rows need room for four tools that are wide enough for their words,
  /// with a full gap between them.
  static func fitting(width: Double, scale: Double) -> DockLayout {
    typealias Dock = ChairsideLayoutTokens.Dock
    typealias Target = ChairsideLayoutTokens.Target
    if scale > Dock.stackAbove { return .stacked }
    if width >= Dock.oneRowFrom * max(1, scale) { return .oneRow }
    let tool = max(Target.dock, Dock.toolLabelWidth * scale)
    let needed = 4 * tool + 3 * Target.gap + 2 * (Dock.margin + Dock.padding)
    return width >= needed ? .twoRows : .stacked
  }
}
