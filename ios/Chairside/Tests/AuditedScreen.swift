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

  /// Where everything is that can be pressed, in points.
  var controls: [CGRect] = []

  /// Why a complaint about the words in `frame` does not count, or nil when the
  /// picture proves it.
  func excuse(forPaleWords label: String, in frame: CGRect) -> String? {
    let open = partInTheOpen(of: frame, label: label)
    if open != frame, open.height < MeasuredContrast.side { return "hardly in sight" }
    let words = fillsAControl(frame) ? open.intersection(inside(frame)) : open
    guard let lowest = MeasuredContrast.range(in: words, of: picture)?.lowerBound else {
      return nil
    }
    return lowest >= Self.floor ? "measured \((lowest * 10).rounded() / 10) to 1" : nil
  }

  /// Why it does not count that the audit saw some words not grow, or nil when
  /// they do not.
  ///
  /// `standard` and `largest` are how high they are at these two text sizes, or
  /// nil when they are not there. The height of a button grows less than its
  /// words, because it has some room to spare.
  static func excuse(forWordsGrowingFrom standard: Double?, to largest: Double?) -> String? {
    guard let standard, let largest, largest >= standard * 1.25 else { return nil }
    let heights = [standard, largest].map { ($0 * 10).rounded() / 10 }
    return "\(heights[0]) points high at the standard text size, \(heights[1]) at the largest"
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

  /// Whether `frame` is that of a control.
  ///
  /// The audit often names the text in a button and not the button, and such a
  /// text has the frame of the whole button.
  private func fillsAControl(_ frame: CGRect) -> Bool {
    controls.contains { control in
      control.insetBy(dx: -1, dy: -1).contains(frame)
        && frame.insetBy(dx: -1, dy: -1).contains(control)
    }
  }

  /// The part of a `control` that holds only its words.
  ///
  /// Its border may be paler than they are, and its round ends show the page
  /// beside it.
  private func inside(_ control: CGRect) -> CGRect {
    control.insetBy(dx: min(control.height / 2, control.width / 4), dy: 4)
  }
}
