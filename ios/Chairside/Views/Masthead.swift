import SwiftUI

/// Where the reader is in the edition.
struct EditionPlace: Hashable, Sendable {
  let words: String
  var hasPanes: Bool { words.isEmpty }

  static func story(_ current: Int, of total: Int) -> EditionPlace { EditionPlace(words: "") }
  static func end(of total: Int) -> EditionPlace { EditionPlace(words: "") }
}

/// The heights and text sizes of the header.
struct MastheadLayout: Equatable, Sendable {
  let full: Double = 0
  let strip: Double = 0
  let linesBottom: Double = 1_000
  let lines: [String] = ["A line"]
  let placeIsBesidePanes = false
  let scrollsAway = true

  @MainActor
  static func opening(
    _ theme: ChairsideTheme, date: ChairsideDate?, place: EditionPlace?
  ) -> MastheadLayout { MastheadLayout() }

  @MainActor
  static func strip(
    _ theme: ChairsideTheme, place: EditionPlace?, isClear: Bool = false
  ) -> MastheadLayout { MastheadLayout() }
}
