import UIKit

/// A picture of one screen, and what lies over the page on it.
///
/// It decides whether a complaint about the contrast of some words is true.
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

  /// Why a complaint about the words in `frame` does not count, or nil when the
  /// picture proves it.
  func excuse(forPaleWords label: String, in frame: CGRect, isControl: Bool) -> String? {
    let open = partInTheOpen(of: frame, label: label)
    if open != frame, open.height < MeasuredContrast.side { return "hardly in sight" }
    guard let found = MeasuredContrast.range(in: open, of: picture) else { return nil }
    // The border of a control may be paler than its words.
    let contrast = isControl ? found.upperBound : found.lowerBound
    return contrast >= Self.floor ? "measured \((contrast * 10).rounded() / 10) to 1" : nil
  }

  /// The part of `frame` that lies in the open and not under a cover.
  func partInTheOpen(of frame: CGRect, label: String) -> CGRect {
    var open = frame
    for cover in covers where cover.frame.intersects(open) {
      let isOnCover =
        cover.labels.contains(label)
        && cover.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
      if isOnCover { continue }
      let top = cover.frame.midY < open.midY ? cover.frame.maxY : open.minY
      let bottom = cover.frame.midY < open.midY ? open.maxY : cover.frame.minY
      open.origin.y = top
      open.size.height = max(0, bottom - top)
    }
    return open
  }
}
