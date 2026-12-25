import SwiftUI

/// A sheet that rises over the page and is a little taller than its words need.
///
/// Its words scroll. `Done` stays at the bottom, where the main button of the
/// dock was, so the same thumb closes it. While the keyboard is up, `Done`
/// stands right above it and first puts the keyboard away.
struct ReaderSheet<Content: View, Footer: View>: View {
  private typealias Tokens = ChairsideLayoutTokens

  /// What the sheet is about.
  let title: String

  /// What the close button says. Defaults to `Done`.
  var closeLabel: String = ChairsideCopy.sheetClose

  /// Optional view pinned directly above `DoneBar`.
  @ViewBuilder let footer: Footer

  /// The content, from top to bottom.
  @ViewBuilder let content: Content

  /// The height of all the words, whether they fit or not.
  @State private var wordsHeight: Double = 0

  /// The height of the pinned footer above `DoneBar`, or zero when empty.
  @State private var footerHeight: Double = 0

  @Environment(\.theme) private var window
  @Environment(\.dismiss) private var dismiss

  /// Creates a sheet with a pinned `footer` above `DoneBar`.
  init(
    title: String,
    closeLabel: String = ChairsideCopy.sheetClose,
    @ViewBuilder footer: () -> Footer,
    @ViewBuilder content: () -> Content
  ) {
    self.title = title
    self.closeLabel = closeLabel
    self.footer = footer()
    self.content = content()
  }

  var body: some View {
    RoomReader { room in
      sheet(isTyping: room.isTyping)
        .environment(\.theme, window.fitted(to: room))
    }
    .presentationDetents([height])
    .presentationDragIndicator(.hidden)
    .presentationCornerRadius(Tokens.Radius.sheet)
    .presentationBackground(Color(token: window.palette.card))
  }

  /// The words with room for the next larger text size, or the whole window when
  /// that is not enough.
  private var height: PresentationDetent {
    let edge = Tokens.Dock.margin + Tokens.Dock.padding
    let textRoom = window.columnWidth - 2 * edge - 2 * Tokens.Space.l
    let points = window.pointsForWholeWords(
      closeLabel, in: ChairsideType.dockPrimary, room: textRoom)
    let button = max(
      Tokens.Target.dockPrimary,
      window.height(of: closeLabel, in: ChairsideType.dockPrimary, points: points, room: textRoom)
        + 2 * Tokens.Space.s)
    let footerBar = footerHeight > 0 ? footerHeight + Tokens.Space.s : 0
    let bar = footerBar + Tokens.Space.s + button + edge
    let needed = wordsHeight * (1 + Tokens.Page.sheetSpareRoom) + bar
    return needed < window.height - window.safeTop - Tokens.Space.xxxl ? .height(needed) : .large
  }

  private func sheet(isTyping: Bool) -> some View {
    let color = Color(token: window.palette.card)
    let edge = Tokens.Dock.margin + Tokens.Dock.padding
    return ScrollView {
      SheetWords(title: title) { content }
        .onGeometryChange(for: Double.self) { Double($0.size.height) } action: {
          wordsHeight = $0
        }
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollDismissesKeyboard(.interactively)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      VStack(spacing: 0) {
        footer
          .frame(maxWidth: max(0, window.columnWidth - 2 * edge))
          .onGeometryChange(for: Double.self) { Double($0.size.height) } action: {
            footerHeight = $0
          }
          .padding(.horizontal, edge)
          .padding(.top, footerHeight > 0 ? Tokens.Space.s : 0)
          .frame(maxWidth: .infinity)
          .background(color)
        DoneBar(
          surface: window.palette.card, isTyping: isTyping, label: closeLabel, showsFade: false
        ) {
          if isTyping { Keyboard.hide() } else { dismiss() }
        }
      }
      .overlay(alignment: .top) {
        LinearGradient(colors: [color.opacity(0), color], startPoint: .top, endPoint: .bottom)
          .frame(height: Tokens.Space.xl)
          .offset(y: -Tokens.Space.xl)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
  }
}

extension ReaderSheet where Footer == EmptyView {
  /// Creates a sheet without a pinned footer above `DoneBar`.
  init(
    title: String,
    closeLabel: String = ChairsideCopy.sheetClose,
    @ViewBuilder content: () -> Content
  ) {
    self.init(title: title, closeLabel: closeLabel, footer: { EmptyView() }, content: content)
  }
}

/// The title and the content of a sheet, inside its margins.
private struct SheetWords<Content: View>: View {
  private typealias Space = ChairsideLayoutTokens.Space

  let title: String
  @ViewBuilder let content: Content

  @Environment(\.theme) private var theme

  var body: some View {
    VStack(alignment: .leading, spacing: Space.l) {
      WholeWords(title, ChairsideType.sheetTitle, room: theme.textWidth)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHeading(.h1)
      content
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, theme.gutter)
    .padding(.top, Space.xxl)
    .padding(.bottom, Space.xl)
  }
}

/// `Done`, on a solid bar at the bottom of a sheet or right above the keyboard.
/// Long words fade out above it.
struct DoneBar: View {
  private typealias Tokens = ChairsideLayoutTokens

  /// The color of the bar, as in the design tokens.
  let surface: UInt32

  /// Whether the bar stands on the keyboard.
  let isTyping: Bool

  /// What the button says. Defaults to `Done`.
  var label: String = ChairsideCopy.sheetClose

  /// Whether to draw the top fade gradient above the bar.
  var showsFade = true

  /// Closes what is open.
  let action: @MainActor () -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    let color = Color(token: surface)
    let edge = Tokens.Dock.margin + Tokens.Dock.padding
    let isOnHomeStrip = !isTyping && theme.safeBottom > 0
    MainButton(
      label: label, width: theme.columnWidth - 2 * edge, action: action
    )
    .accessibilityIdentifier("sheetClose")
    .frame(maxWidth: .infinity)
    .padding(.top, Tokens.Space.s)
    .padding(.bottom, isOnHomeStrip ? Tokens.Dock.padding : edge)
    .background(color.ignoresSafeArea(.container))
    .overlay(alignment: .top) {
      if showsFade {
        LinearGradient(colors: [color.opacity(0), color], startPoint: .top, endPoint: .bottom)
          .frame(height: Tokens.Space.xl)
          .offset(y: -Tokens.Space.xl)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
  }
}
