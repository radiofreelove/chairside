import SwiftUI

extension Path {
  /// The outline of `pane`, `scale` times as large.
  fileprivate init(_ pane: Pane, scale: Double = 1) {
    self.init()
    addLines(pane.corners.map { CGPoint(x: $0.x * scale, y: $0.y * scale) })
    closeSubpath()
  }

  /// A line, `scale` times as large.
  fileprivate init(_ line: DrawingLine, scale: Double = 1) {
    self.init()
    move(to: CGPoint(x: line.start.x * scale, y: line.start.y * scale))
    addLine(to: CGPoint(x: line.end.x * scale, y: line.end.y * scale))
  }
}

/// One pane for each story of the edition, with a mark under the open one.
///
/// Without a current story the edition is over, and every pane is lit. The words
/// beside it say the same, so assistive technology skips the drawing.
struct ProgressRail: View {
  /// The open story, counted from 1, or nil at the end.
  let current: Int?

  /// The number of stories.
  let total: Int

  @Environment(\.theme) private var theme

  var body: some View {
    let rail = RailDrawing(total: total)
    let scale = theme.drawingScale
    Canvas { context, _ in
      let border = GraphicsContext.Shading.color(Color(token: theme.palette.controlBorder))
      for (index, pane) in rail.panes.enumerated() {
        let path = Path(pane, scale: scale)
        if index < current ?? total {
          context.fill(path, with: .color(Color(token: theme.palette.light)))
        }
        context.stroke(path, with: border, lineWidth: ChairsideLayoutTokens.Panes.stroke * scale)
      }
      if let current {
        context.stroke(
          Path(rail.mark(under: current), scale: scale),
          with: .color(Color(token: theme.palette.primaryText)),
          lineWidth: RailDrawing.markStroke * scale)
      }
    }
    .frame(width: rail.width * scale, height: RailDrawing.height * scale)
    .accessibilityHidden(true)
  }
}

/// Four panes that rise like steps. The filled ones show how settled a finding
/// is, and the words beside them say it.
struct EvidenceSteps: View {
  /// How settled the finding is.
  let certainty: ChairsideCertainty

  @Environment(\.theme) private var theme

  var body: some View {
    let scale = theme.drawingScale
    Canvas { context, _ in
      let border = GraphicsContext.Shading.color(Color(token: theme.palette.controlBorder))
      for (index, pane) in StepsDrawing.panes.enumerated() {
        let path = Path(pane, scale: scale)
        if index < certainty.steps { context.fill(path, with: border) }
        context.stroke(path, with: border, lineWidth: ChairsideLayoutTokens.Panes.stroke * scale)
      }
    }
    .frame(width: StepsDrawing.width * scale, height: StepsDrawing.height * scale)
    .accessibilityHidden(true)
  }
}

/// Two numbers from one sentence, drawn as bars on the shaded side of the fold.
///
/// Every caption is an exact piece of the story's own sentence, which stands
/// right above. Assistive technology skips the bars, so nobody hears it twice.
struct ComparisonBars: View {
  private typealias Space = ChairsideLayoutTokens.Space

  /// The two numbers with their captions.
  let comparison: NumberComparison

  @Environment(\.theme) private var theme

  var body: some View {
    Group {
      if theme.stacks(comparison) {
        VStack(alignment: .leading, spacing: Space.xl) {
          stacked(comparison.first)
          stacked(comparison.second)
        }
      } else {
        Grid(
          alignment: .leading, horizontalSpacing: Space.m, verticalSpacing: 0
        ) {
          rows(for: comparison.first)
          Color.clear.frame(height: Space.l).gridCellUnsizedAxes(.horizontal)
          rows(for: comparison.second)
        }
      }
    }
    .accessibilityHidden(true)
  }

  private func stacked(_ number: ComparedNumber) -> some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      WholeWords(number.value, ChairsideType.figure, room: theme.textWidth, onOneLine: true)
      bar(number)
      Words(number.caption, ChairsideType.caption, .secondary)
    }
  }

  @ViewBuilder
  private func rows(for number: ComparedNumber) -> some View {
    GridRow(alignment: .center) {
      Words(number.value, ChairsideType.figure).fixedSize()
      bar(number)
    }
    GridRow {
      Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
      Words(number.caption, ChairsideType.caption, .secondary)
        .padding(.top, Space.xs)
    }
  }

  private func bar(_ number: ComparedNumber) -> some View {
    ShareBar(share: number.share, isLit: number == comparison.first)
  }
}

/// One share of a whole. The first of two is filled with light, and the second
/// is drawn with slanted lines, so color alone never tells them apart.
private struct ShareBar: View {
  let share: Double
  let isLit: Bool

  @Environment(\.theme) private var theme

  var body: some View {
    Canvas { context, size in
      let bar = BarDrawing(length: size.width, share: share)
      let border = GraphicsContext.Shading.color(Color(token: theme.palette.controlBorder))
      if isLit {
        context.fill(Path(bar.fill), with: .color(Color(token: theme.palette.light)))
      } else {
        for line in bar.lines {
          context.stroke(Path(line), with: border, lineWidth: BarDrawing.lineStroke)
        }
      }
      context.stroke(Path(bar.outline), with: border, lineWidth: BarDrawing.outlineStroke)
    }
    .frame(height: BarDrawing.height)
    .frame(maxWidth: .infinity)
  }
}

/// Window light in six panes. It is a wash of color and never a picture.
struct WindowLight: View {
  /// The corners of each pane, as fractions of the width and height.
  let panes: [[ChairsideLayoutTokens.Corner]]

  /// The height that the fractions belong to, or nil when it is that of the view. A
  /// lower view shows the upper part of the light.
  var fullHeight: Double?

  @Environment(\.theme) private var theme

  var body: some View {
    Canvas { context, size in
      let width = Double(size.width)
      let height = fullHeight ?? Double(size.height)
      for pane in panes {
        var path = Path()
        path.addLines(pane.map { CGPoint(x: $0.x * width, y: $0.y * height) })
        path.closeSubpath()
        context.fill(path, with: .color(Color(token: theme.palette.wash)))
      }
    }
    .accessibilityHidden(true)
  }
}
