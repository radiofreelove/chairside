import UIKit

/// Where everything is on one screen, as the app says, in points.
///
/// The header and the dock stay in their places while the page moves under them,
/// and so does the bar with `Done` on a sheet. Words behind them are out of sight.
struct CoveredPage {
  /// Something that lies over the page.
  struct Cover {
    /// Where it is.
    let frame: CGRect

    /// The words that stand on it.
    let labels: Set<String>
  }

  /// The least height that a finger needs.
  private static let finger = 44.0

  /// The window. The screen around a small window is black.
  let window: CGRect

  /// Whether a sheet lies over the page.
  var hasSheet = false

  /// The header and the dock, or the bar with `Done`.
  var covers: [Cover] = []

  /// Everything that can be pressed.
  var controls: [CGRect] = []

  /// Covers the strip behind the clock down to `end`, unless a header is there.
  ///
  /// With very large text the header leaves with the page, and this strip stays. It
  /// has no name in the app, and the clock and the battery on it are the system's.
  mutating func coverClock(downTo end: CGFloat) {
    if covers.contains(where: { abs($0.frame.minY - window.minY) < 0.5 }) { return }
    let strip = CGRect(
      x: window.minX, y: window.minY, width: window.width, height: max(0, end - window.minY))
    covers.append(Cover(frame: strip, labels: []))
  }

  /// The middle between the header and the dock, from the top of the screen.
  var middle: Double { partInTheOpen(of: window).midY }

  /// The part of `frame` that lies in the window and not under a cover.
  func partInTheOpen(of frame: CGRect, label: String = "") -> CGRect {
    var open = frame.intersection(window)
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

  /// Whether a finger can press the middle of `frame` and touches no cover.
  func isInReach(_ frame: CGRect, label: String) -> Bool {
    let open = partInTheOpen(of: frame, label: label).insetBy(dx: 0, dy: -0.5)
    let half = min(Double(frame.height), Self.finger) / 2
    let middle = Double(frame.midY)
    return Double(open.minY) <= middle - half && Double(open.maxY) >= middle + half
  }

  /// Whether `frame` is that of a control.
  ///
  /// The audit often names the text in a button and not the button, and such a
  /// text has the frame of the whole button.
  func isControl(_ frame: CGRect) -> Bool {
    controls.contains { control in
      control.insetBy(dx: -1, dy: -1).contains(frame)
        && frame.insetBy(dx: -1, dy: -1).contains(control)
    }
  }
}
