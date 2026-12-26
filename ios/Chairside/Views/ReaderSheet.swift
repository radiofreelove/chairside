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

  /// Whether the content lays out lazily as the reader scrolls.
  var isLazy = false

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
    isLazy: Bool = false,
    @ViewBuilder footer: () -> Footer,
    @ViewBuilder content: () -> Content
  ) {
    self.title = title
    self.closeLabel = closeLabel
    self.isLazy = isLazy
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

  private var maxDetentHeight: Double {
    window.height - window.safeTop - Tokens.Space.xxxl
  }

  private var doneBarHeight: Double {
    let edge = Tokens.Dock.margin + Tokens.Dock.padding
    let textRoom = window.columnWidth - 2 * edge - 2 * Tokens.Space.l
    let points = window.pointsForWholeWords(
      closeLabel, in: ChairsideType.dockPrimary, room: textRoom)
    let button = max(
      Tokens.Target.dockPrimary,
      window.height(of: closeLabel, in: ChairsideType.dockPrimary, points: points, room: textRoom)
        + 2 * Tokens.Space.s)
    return Tokens.Space.s + button + edge
  }

  private var bottomBarHeight: Double {
    (footerHeight > 0 ? footerHeight + Tokens.Space.s : 0) + doneBarHeight
  }

  /// The content height at or above which the sheet uses the `.large` detent.
  private var largeWordsThreshold: Double {
    max(0, (maxDetentHeight - bottomBarHeight) / (1 + Tokens.Page.sheetSpareRoom))
  }

  /// The words with room for the next larger text size, or the whole window when
  /// that is not enough.
  private var height: PresentationDetent {
    guard wordsHeight < largeWordsThreshold else { return .large }
    let needed = wordsHeight * (1 + Tokens.Page.sheetSpareRoom) + bottomBarHeight
    return needed < maxDetentHeight ? .height(needed) : .large
  }

  private func sheet(isTyping: Bool) -> some View {
    let color = Color(token: window.palette.card)
    let edge = Tokens.Dock.margin + Tokens.Dock.padding
    let threshold = largeWordsThreshold
    return ScrollView {
      SheetWords(title: title, isLazy: isLazy) { content }
        .onGeometryChange(for: Double.self) { proxy in
          min(Double(proxy.size.height), threshold)
        } action: { clamped in
          if wordsHeight != clamped {
            wordsHeight = clamped
          }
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
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("sheetBottomBar")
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
    isLazy: Bool = false,
    @ViewBuilder content: () -> Content
  ) {
    self.init(
      title: title, closeLabel: closeLabel, isLazy: isLazy, footer: { EmptyView() },
      content: content)
  }
}

/// The title and the content of a sheet, inside its margins.
private struct SheetWords<Content: View>: View {
  private typealias Space = ChairsideLayoutTokens.Space

  let title: String
  let isLazy: Bool
  @ViewBuilder let content: Content

  @Environment(\.theme) private var theme

  var body: some View {
    Group {
      if isLazy {
        LazyVStack(alignment: .leading, spacing: Space.l) {
          header
          content
        }
      } else {
        VStack(alignment: .leading, spacing: Space.l) {
          header
          content
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, theme.gutter)
    .padding(.top, Space.xxl)
    .padding(.bottom, Space.xl)
  }

  private var header: some View {
    WholeWords(title, ChairsideType.sheetTitle, room: theme.textWidth)
      .accessibilityAddTraits(.isHeader)
      .accessibilityHeading(.h1)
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
