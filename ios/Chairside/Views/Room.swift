import SwiftUI
import UIKit

/// The room that a window or a sheet has.
struct Room: Equatable, Sendable {
  /// The full width, from edge to edge.
  let width: Double

  /// The full height, from edge to edge.
  let height: Double

  /// The height that the clock or the camera covers.
  let top: Double

  /// The height that belongs to the home gesture.
  let bottom: Double

  /// The width at each side that the camera covers on a phone on its side.
  let sides: Double

  /// Whether a keyboard covers the bottom.
  let isTyping: Bool
}

/// Measures the room that its content has.
///
/// The first frame already knows its size, so nothing jumps into place. A
/// keyboard does not change the size. It only sets `isTyping`.
struct RoomReader<Content: View>: View {
  @ViewBuilder let content: (Room) -> Content

  /// The size between the safe edges, as if there were no keyboard.
  @State private var openSize: CGSize?

  var body: some View {
    GeometryReader { proxy in
      content(room(in: proxy))
    }
    .background {
      Color.clear
        .onGeometryChange(for: CGSize.self) { $0.size } action: { openSize = $0 }
        .ignoresSafeArea(.keyboard)
    }
  }

  private func room(in proxy: GeometryProxy) -> Room {
    let insets = proxy.safeAreaInsets
    // A size from before the device was turned says nothing about a keyboard.
    var keyboard = 0.0
    if let openSize, openSize.width == proxy.size.width {
      keyboard = max(0, Double(openSize.height - proxy.size.height))
    }
    return Room(
      width: Double(proxy.size.width + insets.leading + insets.trailing),
      height: Double(proxy.size.height + insets.top + insets.bottom),
      top: Double(insets.top),
      bottom: max(0, Double(insets.bottom) - keyboard),
      sides: Double(max(insets.leading, insets.trailing)),
      isTyping: keyboard > 1)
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
  /// Puts the keyboard away and keeps what was typed.
  static func hide() {
    UIApplication.shared.sendAction(
      #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
  }
}
