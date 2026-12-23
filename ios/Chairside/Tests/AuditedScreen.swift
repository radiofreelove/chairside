import UIKit

/// A picture of one screen, and what lies over the page on it.
///
/// It decides whether a complaint about some words is true.
struct AuditedScreen {
  /// Something that stays in its place while the page moves under it.
  struct Cover {
    /// Where it is, in points.
    let frame: CGRect

    /// The words that stand on it.
    let labels: Set<String>
  }

  /// The least contrast of words that WCAG 2.2 accepts at any size.
  static let floor = 4.5

  /// What the screen is called in the log.
  let name: String

  /// The screen as a reader sees it.
  let picture: UIImage

  /// Whether a sheet lies over the page.
  let hasSheet: Bool

  /// The header and the dock, or the bar with `Done`.
  let covers: [Cover]

  /// The headlines of the stories.
  var headlines: Set<String> = []

  /// The titles of the sheets.
  var sheetTitles: Set<String> = []

  /// Why a complaint about the words in `frame` does not count, or nil when the
  /// picture proves it.
  func excuse(forPaleWords label: String, in frame: CGRect, isControl: Bool) -> String? {
    let open = partInTheOpen(of: frame, label: label)
    if open != frame, open.height < MeasuredContrast.side { return "hardly in sight" }
    let words = isControl ? open.intersection(inside(frame)) : open
    guard let lowest = MeasuredContrast.range(in: words, of: picture)?.lowerBound else {
      return nil
    }
    return lowest >= Self.floor ? "measured \((lowest * 10).rounded() / 10) to 1" : nil
  }

  /// Why it does not count that the words `label` stop growing, or nil when they
  /// have to grow.
  ///
  /// Two titles say the same as a button in the dock, and the buttons have to
  /// grow. The dock is out of reach while a sheet is open.
  func excuse(forWordsThatStopGrowing label: String) -> String? {
    guard headlines.contains(label) || hasSheet && sheetTitles.contains(label) else {
      return nil
    }
    return "headlines stop growing at 56 points, so that their words stay whole"
  }

  /// The part of `frame` that lies on the screen and not under a cover.
  func partInTheOpen(of frame: CGRect, label: String) -> CGRect {
    var open = frame.intersection(CGRect(origin: .zero, size: picture.size))
    for cover in covers where cover.frame.intersects(open) {
      let isOnCover =
        cover.labels.contains(label)
        && cover.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
      if isOnCover { continue }
      let above = max(0, cover.frame.minY - open.minY)
      let below = max(0, open.maxY - cover.frame.maxY)
      if below > above { open.origin.y = cover.frame.maxY }
      open.size.height = max(above, below)
    }
    return open
  }

  /// The part of a `control` that holds only its words.
  ///
  /// Its border may be paler than they are, and its round ends show the page
  /// beside it.
  private func inside(_ control: CGRect) -> CGRect {
    control.insetBy(dx: min(control.height / 2, control.width / 4), dy: 4)
  }
}
