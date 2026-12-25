import SwiftUI

/// What a piece of text is about, which decides its color.
///
/// Each one keeps the contrast that the design tokens promise, on every surface
/// where it appears.
enum Ink: Sendable {
  /// Headlines and body text.
  case primary

  /// Dates, captions, and supporting text.
  case secondary

  /// A correction, a harm, or a limit.
  case attention

  /// The label of the main button.
  case onMainButton

  /// The color in `palette`.
  func color(in palette: ChairsidePalette) -> Color {
    switch self {
    case .primary: Color(token: palette.primaryText)
    case .secondary: Color(token: palette.secondaryText)
    case .attention: Color(token: palette.accentAttention)
    case .onMainButton: Color(token: palette.primaryLabel)
    }
  }
}

/// Text in one of the type styles, at the reader's own size.
///
/// It is never cut off. Headlines and labels use `WholeWords`.
struct Words: View {
  private let text: Text
  private let style: ChairsideTypeStyle
  private let ink: Ink
  private let points: Double?

  @Environment(\.theme) private var theme

  /// Creates text. `points` replaces its size, for words that have to fit.
  init(
    _ words: String, _ style: ChairsideTypeStyle, _ ink: Ink = .primary, points: Double? = nil
  ) {
    self.init(Text(verbatim: words), style, ink, points: points)
  }

  /// Creates text that has its own colors or weights inside.
  init(
    _ text: Text, _ style: ChairsideTypeStyle, _ ink: Ink = .primary, points: Double? = nil
  ) {
    self.text = text
    self.style = style
    self.ink = ink
    self.points = points
  }

  var body: some View {
    let letters = theme.font(style, points: points)
    // SwiftUI adds space between lines only, so the rest of a line's height
    // goes above the first and below the last.
    let extra = theme.lineHeight(for: letters, in: style) - letters.lineHeight
    text
      .font(Font(letters))
      .tracking(letters.pointSize * style.tracking)
      .lineSpacing(extra)
      .foregroundStyle(ink.color(in: theme.palette))
      .fixedSize(horizontal: false, vertical: true)
      .padding(.vertical, extra / 2)
  }
}

/// A headline or a label. Its words stay whole at every text size.
///
/// Paragraphs use `Words`, because they always grow in full.
struct WholeWords: View {
  private let words: String
  private let style: ChairsideTypeStyle
  private let ink: Ink
  private let room: Double
  private let onOneLine: Bool

  @Environment(\.theme) private var theme

  /// Creates text for a column that is `room` points wide.
  ///
  /// With `onOneLine` it shrinks a little further to stay on one line.
  init(
    _ words: String, _ style: ChairsideTypeStyle, _ ink: Ink = .primary, room: Double,
    onOneLine: Bool = false
  ) {
    self.words = words
    self.style = style
    self.ink = ink
    self.room = room
    self.onOneLine = onOneLine
  }

  var body: some View {
    Words(
      words, style, ink,
      points: theme.pointsForWholeWords(words, in: style, room: room, onOneLine: onOneLine))
  }
}

/// A paragraph that starts with strong words.
struct LabeledParagraph: View {
  /// The strong words.
  let label: String

  /// The words after them.
  let words: String

  /// The color of the strong words.
  var labelInk = Ink.primary

  @Environment(\.theme) private var theme

  var body: some View {
    Words(Text(paragraph), ChairsideType.body)
  }

  private var paragraph: AttributedString {
    var strong = AttributedString(label)
    strong.swiftUI.font = Font(theme.font(ChairsideType.bodyStrong))
    strong.swiftUI.foregroundColor = labelInk.color(in: theme.palette)
    return strong + AttributedString(" " + words)
  }
}
