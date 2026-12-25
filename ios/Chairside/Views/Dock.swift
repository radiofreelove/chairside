import SwiftUI

/// One button of the dock.
struct DockAction {
  /// What it says.
  let label: String

  /// The symbol beside or above the words.
  let symbol: Symbol

  /// Whether this button reflects an active mode.
  var isActive = false

  /// Whether this button marks an item that needs attention.
  var isAttention = false

  /// What assistive technology calls the button when it needs more context than `label`.
  var accessibilityLabel: String? = nil

  /// What it does.
  let perform: @MainActor () -> Void
}

/// The buttons of one page.
struct DockActions {
  /// The four sheets.
  let tools: [DockAction]

  /// The way back. The first page has none.
  var previous: DockAction?

  /// The way on. An edition without a story has none.
  var main: DockAction?
}

/// How the dock is arranged at this width and text size, and how large it is.
@MainActor
struct DockShape {
  private typealias Tokens = ChairsideLayoutTokens

  /// The space between a symbol and the word under it.
  static let symbolGap: Double = 5

  /// The arrangement.
  let layout: DockLayout

  /// The height of a tool.
  let toolHeight: Double

  /// The height of `Previous` and the main button.
  let turnHeight: Double

  /// The height of the whole dock, or zero when nothing is left in it.
  let height: Double

  /// The space between the dock and the left edge of the window.
  let left: Double

  /// The width of the whole dock.
  let width: Double

  /// The width that the four tools share.
  let toolsWidth: Double

  /// The width that `Previous` and the main button share.
  let turnsWidth: Double

  /// Measures the dock. `hasTurns` says whether there is a page to turn.
  init(_ theme: ChairsideTheme, hasTurns: Bool) {
    let margin = max(Tokens.Dock.margin, theme.safeSides)
    width = min(theme.width - 2 * margin, theme.columnWidth)
    left = (theme.width - width) / 2
    layout = DockLayout.fitting(width: width + 2 * Tokens.Dock.margin, scale: theme.scale)

    let tool = max(
      Tokens.Target.dock,
      Symbol.size + Self.symbolGap + theme.lineHeight(ChairsideType.dockLabel) + Tokens.Space.s)
    let turn = max(
      Tokens.Target.dockPrimary,
      theme.lineHeight(ChairsideType.dockPrimary) + Tokens.Space.l)
    let isOneRow = layout == .oneRow
    toolHeight = isOneRow ? max(tool, turn) : tool
    turnHeight = isOneRow ? max(tool, turn) : turn

    let inside: Double
    switch layout {
    case .oneRow: inside = toolHeight
    case .twoRows: inside = toolHeight + (hasTurns ? Tokens.Target.gap + turnHeight : 0)
    case .stacked: inside = hasTurns ? turnHeight : 0
    }
    height = inside == 0 ? 0 : inside + 2 * Tokens.Dock.padding

    // Side by side, the two buttons that turn a page get a little more.
    let room = width - 2 * Tokens.Dock.padding
    let isShared = isOneRow && hasTurns
    toolsWidth = isShared ? (room - Tokens.Target.gap) * 9 / 19 : room
    turnsWidth = isShared ? (room - Tokens.Target.gap) * 10 / 19 : room
  }

  /// The widths of `Previous` and the main button.
  struct Turns {
    let previousWidth: Double
    let mainWidth: Double

    /// Whether both have room for their symbols.
    let hasSymbols: Bool
  }

  /// Divides the room between `Previous` and the main button, which takes most
  /// of it.
  func turns(previous: String, main: String, in theme: ChairsideTheme) -> Turns {
    let room = turnsWidth - Tokens.Target.gap
    let previousWords = theme.width(of: previous, in: ChairsideType.control) + 2 * Tokens.Space.l
    let mainWords = theme.width(of: main, in: ChairsideType.dockPrimary) + 2 * Tokens.Space.l
    let symbol = Symbol.size + Tokens.Space.s
    let hasSymbols = previousWords + mainWords + 2 * symbol <= room
    let needed = previousWords + (hasSymbols ? symbol : 0)
    let spare = max(0, room - needed - mainWords - (hasSymbols ? symbol : 0))
    let previousWidth = needed + spare / 5
    return Turns(
      previousWidth: previousWidth, mainWidth: room - previousWidth, hasSymbols: hasSymbols)
  }
}

/// The floating dock: level, with the same corner on every side.
///
/// Every button is in sight, and no tool moves from one page to the next, so
/// the tools can be found without looking. The main button stands on the side
/// of the reader's thumb. Assistive technology meets the tools, `Previous`, and
/// the main button in that order, whichever hand holds the device.
struct Dock: View {
  private typealias Tokens = ChairsideLayoutTokens

  /// The arrangement.
  let shape: DockShape

  /// The buttons.
  let actions: DockActions

  @Environment(\.theme) private var theme

  var body: some View {
    let outline = RoundedRectangle(cornerRadius: Tokens.Dock.radius)
    let fill = Color(token: theme.palette.dock)
    buttons
      .padding(Tokens.Dock.padding)
      .frame(width: shape.width, height: shape.height)
      .background {
        if theme.reducesTransparency {
          outline.fill(fill)
        } else {
          outline.fill(.ultraThinMaterial)
          outline.fill(fill.opacity(Tokens.Dock.opacity))
        }
      }
      .overlay {
        outline
          .strokeBorder(Color(token: theme.palette.controlBorder), lineWidth: Outline.width)
          .allowsHitTesting(false)
      }
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("dock")
  }

  @ViewBuilder
  private var buttons: some View {
    switch shape.layout {
    case .oneRow:
      ThumbRow(spacing: Tokens.Target.gap, mirrored: theme.thumbSide == .left) {
        tools
        turns
      }
    case .twoRows:
      VStack(spacing: Tokens.Target.gap) {
        tools
        turns
      }
    case .stacked:
      if let main = actions.main { mainButton(main, width: shape.turnsWidth, hasSymbol: false) }
    }
  }

  private var tools: some View {
    let buttonShape = RoundedRectangle(cornerRadius: Tokens.Radius.control)
    return HStack(spacing: Tokens.Target.gap) {
      ForEach(Array(actions.tools.enumerated()), id: \.offset) { index, action in
        let isHighlighted = action.isActive || action.isAttention
        let ink: Ink = action.isAttention ? .attention : .primary
        let borderToken =
          action.isAttention ? theme.palette.accentAttention : theme.palette.controlBorder
        Button(action: action.perform) {
          VStack(spacing: DockShape.symbolGap) {
            SymbolView(symbol: action.symbol, ink: ink)
            Words(action.label, ChairsideType.dockLabel, ink)
              .lineLimit(1)
              .fixedSize()
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(isHighlighted ? Color(token: theme.palette.wash) : .clear, in: buttonShape)
          .overlay {
            if isHighlighted {
              buttonShape.strokeBorder(Color(token: borderToken), lineWidth: Outline.width)
            }
          }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(action.accessibilityLabel ?? action.label)
        .accessibilitySortPriority(order(index))
      }
    }
    .frame(width: shape.toolsWidth, height: shape.toolHeight)
  }

  @ViewBuilder
  private var turns: some View {
    if let main = actions.main {
      if let previous = actions.previous {
        let widths = shape.turns(previous: previous.label, main: main.label, in: theme)
        ThumbRow(spacing: Tokens.Target.gap, mirrored: theme.thumbSide == .left) {
          previousButton(previous, width: widths.previousWidth, hasSymbol: widths.hasSymbols)
          mainButton(main, width: widths.mainWidth, hasSymbol: widths.hasSymbols)
        }
      } else {
        mainButton(main, width: shape.turnsWidth, hasSymbol: true)
      }
    }
  }

  /// The outlined way back.
  private func previousButton(
    _ action: DockAction, width: Double, hasSymbol: Bool
  ) -> some View {
    Button(action: action.perform) {
      HStack(spacing: Tokens.Space.s) {
        if hasSymbol { SymbolView(symbol: action.symbol) }
        Words(action.label, ChairsideType.control)
          .lineLimit(1)
          .fixedSize()
      }
      .frame(width: width, height: shape.turnHeight)
      .overlay {
        RoundedRectangle(cornerRadius: Tokens.Radius.control)
          .strokeBorder(Color(token: theme.palette.controlBorder), lineWidth: Outline.width)
      }
    }
    .buttonStyle(PressStyle())
    .accessibilitySortPriority(order(actions.tools.count))
  }

  private func mainButton(_ action: DockAction, width: Double, hasSymbol: Bool) -> some View {
    MainButton(
      label: action.label, symbol: hasSymbol ? action.symbol : nil, width: width,
      height: shape.turnHeight, action: action.perform
    )
    .accessibilitySortPriority(order(actions.tools.count + 1))
  }

  /// A higher number is heard earlier.
  private func order(_ index: Int) -> Double { Double(actions.tools.count + 2 - index) }
}

/// Places views in one row in fixed logical order, mirroring horizontal
/// positions when `mirrored` is true so keyboard and assistive traversal never
/// reverses for left-hand thumb placement.
struct ThumbRow: Layout {
  /// The horizontal space between two views.
  let spacing: Double

  /// Whether views are placed from right to left.
  let mirrored: Bool

  func sizeThatFits(
    proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) -> CGSize {
    guard !subviews.isEmpty else { return .zero }
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let gaps = spacing * Double(subviews.count - 1)
    let width = sizes.reduce(gaps) { $0 + Double($1.width) }
    let height = sizes.map { Double($0.height) }.max() ?? 0
    return CGSize(width: width, height: height)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    guard !subviews.isEmpty else { return }
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let visual = mirrored ? Array(subviews.indices.reversed()) : Array(subviews.indices)
    var left = Double(bounds.minX)
    for index in visual {
      let size = sizes[index]
      let top = Double(bounds.minY) + (Double(bounds.height) - Double(size.height)) / 2
      subviews[index].place(
        at: CGPoint(x: left, y: top),
        proposal: ProposedViewSize(width: size.width, height: size.height))
      left += Double(size.width) + spacing
    }
  }
}

/// The buttons that leave the dock when text is very large.
///
/// They follow the page as rows, with the way back first.
struct DockRows: View {
  let actions: DockActions

  var body: some View {
    VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Target.gap) {
      if let previous = actions.previous { row(previous) }
      ForEach(Array(actions.tools.enumerated()), id: \.offset) { _, action in row(action) }
    }
  }

  private func row(_ action: DockAction) -> some View {
    CapsuleButton(
      label: action.label, symbol: action.symbol, isLit: action.isActive || action.isAttention,
      isAttention: action.isAttention, hasCheckMark: false,
      accessibilityLabel: action.accessibilityLabel, action: action.perform)
  }
}
