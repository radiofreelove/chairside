import SwiftUI
import UIKit

/// The window of the app.
///
/// It gathers everything that decides how a page looks: the room there is, the
/// reader's own choices, and what they asked of their device, such as larger
/// text, more contrast, or less motion. It also tells the model when the reader
/// arrives, leaves, and comes back.
struct ReaderWindow: View {
  /// The edition and the reader's choices.
  let model: ReaderModel

  /// The size at which the device draws body text. It is 17 points at the
  /// standard setting.
  @ScaledMetric(relativeTo: .body) private var bodySize = 17.0

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceMotion) private var reducesMotion
  @Environment(\.accessibilityReduceTransparency) private var reducesTransparency
  @Environment(\.legibilityWeight) private var legibilityWeight
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    RoomReader { room in
      EditionScreen(model: model, isTyping: room.isTyping)
        .environment(\.theme, theme(in: room))
    }
    .background(SystemLook(look: model.state.comfort.look))
    .task {
      await model.open()
      await model.refresh()
    }
    .onChange(of: scenePhase) { _, phase in
      switch phase {
      case .active: Task { await model.comeBack() }
      case .background: model.leave()
      default: break
      }
    }
  }

  private func theme(in room: Room) -> ChairsideTheme {
    let comfort = model.state.comfort
    var theme = ChairsideTheme(room)
    theme.palette = .of(
      dark: comfort.isDark(onDarkDevice: colorScheme == .dark),
      highContrast: contrast == .increased)
    theme.scale = ChairsideLayoutTokens.TextScale.effective(
      device: bodySize / ChairsideType.body.size, comfort: comfort.textSize)
    theme.thumbSide = comfort.thumbSide
    theme.reducesMotion = reducesMotion
    theme.reducesTransparency = reducesTransparency
    theme.isBold = legibilityWeight == .bold
    return theme
  }
}

/// Gives the parts that the system draws, such as the clock, the keyboard, and
/// the share sheet, the look that the reader chose.
private struct SystemLook: UIViewRepresentable {
  let look: ChairsideReaderLook

  func makeUIView(context: Context) -> LookView { LookView() }

  func updateUIView(_ view: LookView, context: Context) { view.look = look }

  final class LookView: UIView {
    var look = ChairsideReaderLook.match {
      didSet { apply() }
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      apply()
    }

    private func apply() {
      let style: UIUserInterfaceStyle =
        switch look {
        case .match: .unspecified
        case .daylight: .light
        case .evening: .dark
        }
      window?.overrideUserInterfaceStyle = style
    }
  }
}
