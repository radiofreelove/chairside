import SwiftUI

/// How the dock is arranged at this width and text size.
@MainActor
struct DockShape {
  let layout = DockLayout.stacked
  let toolHeight: Double = 0
  let turnHeight: Double = 0
  let height: Double = 1
  let left: Double = 0
  let width: Double = 0
  let toolsWidth: Double = 0
  let turnsWidth: Double = 0

  init(_ theme: ChairsideTheme, hasTurns: Bool) {}

  func turns(
    previous: String, main: String, in theme: ChairsideTheme
  ) -> (previousWidth: Double, mainWidth: Double) { (0, 0) }
}
