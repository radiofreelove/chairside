import SwiftUI
import UIKit

/// The room that a window or a sheet has.
struct Room: Equatable, Sendable {
  /// The full width, from edge to edge.
  let width: Double

  /// The full height, from edge to edge.
  let height: Double

  /// The height that the clock, the camera, or the buttons of a window cover.
  let top: Double

  /// The height that belongs to the home gesture.
  let bottom: Double

  /// The width at each side that the camera covers on a phone on its side.
  let sides: Double

  /// Whether a keyboard covers the bottom.
  let isTyping: Bool
}

extension Room {
  /// Works out the room from the `size` between the safe edges and the `insets`
  /// around it.
  ///
  /// `windowButtons` is the corner between the safe edges that belongs to the
  /// buttons of a window. The light of the header may shine behind them, but no
  /// words stand there.
  ///
  /// `openSize` is the size that there would be without a keyboard. Only
  /// `hasKeyboard` tells whether there is one. For a tall sheet on an iPad SwiftUI
  /// gives an `openSize` that is larger than the sheet (seen on iPadOS 26.5),
  /// although nothing covers it.
  init(
    size: CGSize, insets: EdgeInsets, windowButtons: CGSize = .zero, openSize: CGSize?,
    hasKeyboard: Bool
  ) {
    // A size from before the device was turned says nothing about a keyboard.
    var covered = 0.0
    if hasKeyboard, let openSize, openSize.width == size.width {
      covered = max(0, Double(openSize.height - size.height))
    }
    let width = Double(size.width + insets.leading + insets.trailing)
    let height = Double(size.height + insets.top + insets.bottom)
    let sides = Double(max(insets.leading, insets.trailing))
    let page = ChairsideTheme(width: width, height: height, safeSides: sides)
    let meetsButtons =
      page.columnInset + page.gutter < Double(insets.leading + windowButtons.width)
    self.init(
      width: width, height: height,
      top: Double(insets.top + (meetsButtons ? windowButtons.height : 0)),
      bottom: max(0, Double(insets.bottom) - covered),
      sides: sides, isTyping: covered > 1)
  }
}

/// Measures the room that its content has.
///
/// The first frame already knows its size, so nothing jumps into place. A
/// keyboard does not change the size. It only sets `isTyping`.
struct RoomReader<Content: View>: View {
  @ViewBuilder let content: (Room) -> Content

  /// The size between the safe edges, as if there were no keyboard.
  @State private var openSize: CGSize?

  /// Whether the system shows a keyboard, until it is completely gone.
  @State private var hasKeyboard = false

  var body: some View {
    GeometryReader { proxy in
      content(
        Room(
          size: proxy.size, insets: proxy.safeAreaInsets,
          windowButtons: windowButtons(in: proxy), openSize: openSize,
          hasKeyboard: hasKeyboard))
    }
    .background {
      Color.clear
        .onGeometryChange(for: CGSize.self) { $0.size } action: { openSize = $0 }
        .ignoresSafeArea(.keyboard)
    }
    .onReceive(Keyboard.arrives) { _ in hasKeyboard = true }
    .onReceive(Keyboard.isGone) { _ in hasKeyboard = false }
  }

  /// The corner that iPadOS 26 keeps for the buttons of a window. It is empty when
  /// the app fills the screen.
  private func windowButtons(in proxy: GeometryProxy) -> CGSize {
    guard #available(iOS 26.0, *) else { return .zero }
    return proxy.containerCornerInsets.topLeading
  }
}

extension ChairsideTheme {
  /// Creates a theme for `room`. The rest starts at its standard value.
  init(_ room: Room) {
    self.init(
      width: room.width, height: room.height, safeTop: room.top, safeBottom: room.bottom,
      safeSides: room.sides)
  }

  /// The same look in another `room`.
  func fitted(to room: Room) -> ChairsideTheme {
    var theme = ChairsideTheme(room)
    theme.palette = palette
    theme.scale = scale
    theme.thumbSide = thumbSide
    theme.reducesMotion = reducesMotion
    theme.reducesTransparency = reducesTransparency
    theme.isBold = isBold
    return theme
  }
}

/// The keyboard on the screen.
@MainActor
enum Keyboard {
  /// Says that a keyboard is about to appear.
  static let arrives = NotificationCenter.default.publisher(
    for: UIResponder.keyboardWillShowNotification)

  /// Says that the keyboard has left the screen.
  static let isGone = NotificationCenter.default.publisher(
    for: UIResponder.keyboardDidHideNotification)

  /// Puts the keyboard away and keeps what was typed.
  static func hide() {
    UIApplication.shared.sendAction(
      #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
  }
}
