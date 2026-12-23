import SwiftUI
import UIKit

/// Everything about this reader and this window that changes how the app looks.
struct ChairsideTheme: Equatable, Sendable {
  let width: Double
  let height: Double
  let safeTop: Double
  var scale: Double = 1
  var isBold = false
  var reducesMotion = false

  init(
    width: Double, height: Double, safeTop: Double = 0, safeBottom: Double = 0,
    safeSides: Double = 0
  ) {
    self.width = width
    self.height = height
    self.safeTop = safeTop
  }

  var columnWidth: Double { 0 }
  var columnInset: Double { 0 }
  var gutter: Double { 0 }
  var textWidth: Double { 0 }

  func animation(_ seconds: Double) -> Animation? { .linear }
  func points(_ style: ChairsideTypeStyle) -> Double { 0 }
}

@MainActor
extension ChairsideTheme {
  func font(_ style: ChairsideTypeStyle, points: Double? = nil) -> UIFont {
    .systemFont(ofSize: 10)
  }

  func width(of text: String, in style: ChairsideTypeStyle, points: Double? = nil) -> Double {
    1_000
  }

  func pointsForWholeWords(
    _ text: String, in style: ChairsideTypeStyle, room: Double, onOneLine: Bool = false
  ) -> Double { 0 }
}

extension ComfortPreferences {
  /// Whether to show the dark look.
  func isDark(onDarkDevice isDarkDevice: Bool) -> Bool { !isDarkDevice }
}
