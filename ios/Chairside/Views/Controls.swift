import SwiftUI

/// The system symbols that stand beside or above words. No button shows a
/// symbol by itself, and assistive technology hears only the words.
enum Symbol: String, Sendable {
  case filter = "line.3.horizontal.decrease"
  case comfort = "textformat.size"
  case visitPrep = "list.clipboard"
  case about = "info.circle"
  case previous = "chevron.left"
  case next = "chevron.right"
  case top = "arrow.up"
  case chosen = "checkmark"
  case unfold = "chevron.down"

  /// The width and height that a symbol takes at a text scale of 1.
  static let size: Double = 24
}

/// A symbol in a square of 24 points, times `scale`.
struct SymbolView: View {
  let symbol: Symbol
  var ink = Ink.primary
  var scale: Double = 1

  @Environment(\.theme) private var theme

  var body: some View {
    Image(systemName: symbol.rawValue)
      .font(.system(size: 17 * scale, weight: theme.isBold ? .semibold : .medium))
      .foregroundStyle(ink.color(in: theme.palette))
      .frame(width: Symbol.size * scale, height: Symbol.size * scale)
      .accessibilityHidden(true)
  }
}

/// Answers a press by growing paler. Nothing jumps or bounces.
struct PressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    PressedLabel(label: configuration.label, isPressed: configuration.isPressed)
  }
}

private struct PressedLabel<Label: View>: View {
  let label: Label
  let isPressed: Bool

  @Environment(\.theme) private var theme

  var body: some View {
    label
      .contentShape(Rectangle())
      .opacity(isPressed ? 0.7 : 1)
      .animation(theme.animation(ChairsideLayoutTokens.Motion.press), value: isPressed)
  }
}

/// The look of a round control with an outline. A chosen one is lit and has a
/// check mark, so color alone never carries the meaning.
struct CapsuleFace: View {
  private typealias Space = ChairsideLayoutTokens.Space

  /// What it says.
  let label: String

  /// A symbol before the words.
  var symbol: Symbol?

  /// Whether it is chosen or on.
  var isLit = false

  /// Whether the capsule marks a careful action, such as confirming removal.
  var isAttention = false

  /// Whether a lit capsule shows a check mark.
  var hasCheckMark = true

  /// For a part of the page that folds: whether it is open. Nil for others.
  var isUnfolded: Bool?

  /// Whether the capsule accepts presses.
  var isEnabled = true

  @Environment(\.theme) private var theme

  var body: some View {
    let leading = isLit && hasCheckMark ? Symbol.chosen : symbol
    let fillsRow = isUnfolded != nil || theme.stacksRows
    let shape = RoundedRectangle(cornerRadius: ChairsideLayoutTokens.Radius.control)
    let ink: Ink = !isEnabled ? .secondary : (isAttention ? .attention : .primary)
    let borderToken =
      isAttention && isEnabled
      ? theme.palette.accentAttention
      : (isLit ? theme.palette.primaryText : theme.palette.controlBorder)
    HStack(spacing: Space.s) {
      if let leading { SymbolView(symbol: leading, ink: ink, scale: theme.drawingScale) }
      WholeWords(label, ChairsideType.control, ink, room: room(besideSymbol: leading != nil))
        .frame(maxWidth: isUnfolded == nil ? nil : .infinity, alignment: .leading)
      if let isUnfolded {
        SymbolView(symbol: .unfold, ink: ink, scale: theme.drawingScale)
          .rotationEffect(.degrees(isUnfolded ? 180 : 0))
      }
    }
    .padding(.horizontal, Space.xl)
    .padding(.vertical, Space.s)
    .frame(
      maxWidth: fillsRow ? .infinity : nil,
      minHeight: ChairsideLayoutTokens.Target.primaryHeight, alignment: .leading)
    .background(isLit ? Color(token: theme.palette.wash) : .clear, in: shape)
    .overlay {
      shape.strokeBorder(Color(token: borderToken), lineWidth: Outline.width)
    }
  }

  /// The width that is left for the words when the capsule fills its row.
  private func room(besideSymbol hasSymbol: Bool) -> Double {
    let symbols = (hasSymbol ? 1.0 : 0) + (isUnfolded == nil ? 0 : 1)
    return theme.textWidth - 2 * Space.xl
      - symbols * (Symbol.size * theme.drawingScale + Space.s)
  }
}

/// The line around anything that can be pressed or filled in.
enum Outline {
  static let width: Double = 1.25
}

/// A capsule that does something at once.
struct CapsuleButton: View {
  let label: String
  var symbol: Symbol?
  var isLit = false
  var isAttention = false
  var hasCheckMark = true

  /// What assistive technology calls the button when it needs more context than `label`.
  var accessibilityLabel: String?

  /// Whether the button accepts presses.
  var isEnabled = true

  /// What happens when it is pressed, if the words leave that open.
  var hint = ""
  let action: @MainActor () -> Void

  var body: some View {
    Button(action: action) {
      CapsuleFace(
        label: label, symbol: symbol, isLit: isLit, isAttention: isAttention,
        hasCheckMark: hasCheckMark, isEnabled: isEnabled)
    }
    .buttonStyle(PressStyle())
    .disabled(!isEnabled)
    .accessibilityLabel(accessibilityLabel ?? label)
    .accessibilityHint(hint)
  }
}

/// A capsule that is on or off by itself. Assistive technology meets a switch.
struct CapsuleToggle: View {
  let label: String
  var accessibilityLabel: String?
  @Binding var isOn: Bool

  var body: some View {
    CapsuleButton(label: label, isLit: isOn, accessibilityLabel: accessibilityLabel) {
      isOn.toggle()
    }
    .accessibilityRepresentation {
      Toggle(isOn: $isOn) { Text(verbatim: accessibilityLabel ?? label) }
    }
  }
}

/// A capsule that opens a page outside the app.
struct CapsuleLink: View {
  let label: String
  let address: String

  /// What assistive technology calls the link when it needs more context than `label`.
  var accessibilityLabel: String?
  var hint = ChairsideCopy.sourceLinkHint

  var body: some View {
    if let url = URL(string: address) {
      Link(destination: url) { CapsuleFace(label: label) }
        .buttonStyle(PressStyle())
        .accessibilityLabel(accessibilityLabel ?? label)
        .accessibilityHint(hint)
    }
  }
}

/// The filled button for the one thing that most readers want next.
struct MainButton: View {
  private typealias Space = ChairsideLayoutTokens.Space

  let label: String
  var symbol: Symbol?

  /// The width of the button.
  let width: Double

  /// The height of the button, or nil when its words decide.
  var height: Double?
  let action: @MainActor () -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    Button(action: action) {
      HStack(spacing: Space.s) {
        WholeWords(
          label, ChairsideType.dockPrimary, .onMainButton,
          room: width - 2 * Space.l - (symbol == nil ? 0 : Symbol.size + Space.s),
          onOneLine: height != nil
        )
        .multilineTextAlignment(.center)
        if let symbol { SymbolView(symbol: symbol, ink: .onMainButton) }
      }
      .padding(.horizontal, Space.l)
      .padding(.vertical, height == nil ? Space.s : 0)
      .frame(width: width, height: height.map { CGFloat($0) })
      .frame(minHeight: ChairsideLayoutTokens.Target.dockPrimary)
      .background(
        Color(token: theme.palette.primaryFill),
        in: RoundedRectangle(cornerRadius: ChairsideLayoutTokens.Radius.control))
    }
    .buttonStyle(PressStyle())
  }
}

/// Capsules in rows that wrap, or in one column when there is less room.
struct CapsuleGroup<Content: View>: View {
  @ViewBuilder let content: Content

  @Environment(\.theme) private var theme

  var body: some View {
    let gap = ChairsideLayoutTokens.Target.gap
    let layout =
      theme.stacksRows
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: gap))
      : AnyLayout(WrappingRows(spacing: gap, rowSpacing: gap))
    layout { content }
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// Puts views side by side and starts a new row when one is full.
struct WrappingRows: Layout {
  /// The space between two views of a row.
  let spacing: Double

  /// The space between two rows.
  let rowSpacing: Double

  private struct Item {
    let index: Int
    let width: Double
    let height: Double
  }

  private struct Row {
    var items: [Item] = []
    var width: Double = 0
    var height: Double = 0
  }

  func sizeThatFits(
    proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) -> CGSize {
    let rows = arrange(subviews, in: Double(proposal.width ?? .infinity))
    let gaps = rowSpacing * Double(rows.count - 1)
    return CGSize(
      width: rows.map(\.width).max() ?? 0, height: rows.map(\.height).reduce(gaps, +))
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    var top = Double(bounds.minY)
    for row in arrange(subviews, in: Double(bounds.width)) {
      var left = Double(bounds.minX)
      for item in row.items {
        let middle = top + (row.height - item.height) / 2
        subviews[item.index].place(
          at: CGPoint(x: left, y: middle),
          proposal: ProposedViewSize(width: item.width, height: item.height))
        left += item.width + spacing
      }
      top += row.height + rowSpacing
    }
  }

  private func arrange(_ subviews: Subviews, in width: Double) -> [Row] {
    var rows: [Row] = []
    var row = Row()
    for (index, subview) in subviews.enumerated() {
      let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
      let item = Item(index: index, width: Double(size.width), height: Double(size.height))
      if !row.items.isEmpty, row.width + spacing + item.width > width {
        rows.append(row)
        row = Row()
      }
      row.width += item.width + (row.items.isEmpty ? 0 : spacing)
      row.height = max(row.height, item.height)
      row.items.append(item)
    }
    return rows + [row]
  }
}
