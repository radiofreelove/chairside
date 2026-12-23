import Foundation

/// A point of a drawing, across and down from its top left corner.
struct DrawingPoint: Hashable, Sendable {
  let x: Double
  let y: Double
}

/// A line from one point to another.
struct DrawingLine: Hashable, Sendable {
  let start: DrawingPoint
  let end: DrawingPoint
}

/// Four corners, clockwise from the top left. The top leans to the right.
struct Pane: Hashable, Sendable {
  let corners: [DrawingPoint]

  /// Creates a pane from the left end of its bottom edge.
  init(left: Double, top: Double, width: Double, bottom: Double, lean: Double) {
    corners = [
      DrawingPoint(x: left + lean, y: top),
      DrawingPoint(x: left + lean + width, y: top),
      DrawingPoint(x: left + width, y: bottom),
      DrawingPoint(x: left, y: bottom),
    ]
  }
}

/// One pane for each story of an edition, with a mark under the open one.
///
/// Every platform draws these corners, so the rail looks the same everywhere.
/// The words beside it say the same thing, and assistive technology reads only
/// the words.
struct RailDrawing: Hashable, Sendable {
  private typealias Panes = ChairsideLayoutTokens.Panes

  /// The width of the line under the open story.
  static let markStroke: Double = 2.5

  /// The height of the drawing, with the room under the panes for the mark.
  static let height = Panes.height + markRoom

  /// How far words beside the drawing move up from its middle, so that they
  /// stand level with the panes and not with the panes and the mark together.
  static let wordShift = (markRoom - Panes.stroke) / 2

  private static let markRoom: Double = 8
  private static let markDrop: Double = 5

  /// The width of the drawing.
  let width: Double

  /// The panes in reading order.
  let panes: [Pane]

  /// Creates a rail for `total` stories.
  init(total: Int) {
    let step = Panes.width + Panes.gap
    let lean = Panes.height * Panes.slant
    width = Double(total) * step - Panes.gap + lean + Panes.stroke * 2
    panes = (0..<total).map { index in
      Pane(
        left: Panes.stroke + Double(index) * step, top: Panes.stroke, width: Panes.width,
        bottom: Panes.height, lean: lean)
    }
  }

  /// The line under the pane of `story`, counted from 1.
  func mark(under story: Int) -> DrawingLine {
    let left = panes[story - 1].corners[3].x
    let y = Panes.height + Self.markDrop
    return DrawingLine(
      start: DrawingPoint(x: left, y: y), end: DrawingPoint(x: left + Panes.width, y: y))
  }
}

/// Four panes that rise like steps, for how settled the evidence is.
enum StepsDrawing {
  private typealias Panes = ChairsideLayoutTokens.Panes
  private static let count = ChairsideCertainty.maxSteps
  private static let paneWidth: Double = 9
  private static let gap: Double = 3
  private static let tallest: Double = 17
  private static let rise: Double = 3

  /// The width of the drawing.
  static let width = Double(count) * (paneWidth + gap) + tallest * Panes.slant

  /// The height of the drawing.
  static let height = tallest + Panes.stroke

  /// The steps from the lowest to the highest.
  static let panes: [Pane] = (0..<count).map { step in
    let height = tallest - Double(count - 1 - step) * rise
    return Pane(
      left: Panes.stroke + Double(step) * (paneWidth + gap),
      top: tallest - height + Panes.stroke / 2,
      width: paneWidth,
      bottom: tallest,
      lean: height * Panes.slant)
  }
}

/// One number of a comparison, drawn as the share of a leaning bar.
struct BarDrawing: Hashable, Sendable {
  /// The height of every bar.
  static let height: Double = 13

  /// The width of the outline.
  static let outlineStroke: Double = 1.5

  /// The width of one slanted line.
  static let lineStroke: Double = 1.25

  private static let edge: Double = 1
  private static let lean: Double = 3
  private static let between: Double = 3.5

  /// The whole bar.
  let outline: Pane

  /// The share, for the number that is filled with light.
  let fill: Pane

  /// The share, for the number that is drawn with slanted lines.
  let lines: [DrawingLine]

  /// Creates a bar of `length` points that is filled up to `share`.
  init(length: Double, share: Double) {
    let bottom = Self.height - Self.edge
    let inside = length - Self.lean - 2 * Self.edge
    let filled = inside * share
    func part(_ width: Double) -> Pane {
      Pane(left: Self.edge, top: Self.edge, width: width, bottom: bottom, lean: Self.lean)
    }
    outline = part(inside)
    fill = part(filled)
    lines = stride(from: Self.between, through: filled, by: Self.between).map { x in
      DrawingLine(
        start: DrawingPoint(x: Self.edge + x, y: bottom),
        end: DrawingPoint(x: Self.edge + x + Self.lean, y: Self.edge))
    }
  }
}
