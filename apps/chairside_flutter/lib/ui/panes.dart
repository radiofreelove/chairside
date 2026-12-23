import 'dart:math' as math;

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';

Path _pane(Pane corners) =>
    Path()..addPolygon([for (final (x, y) in corners) Offset(x, y)], true);

Paint _line(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width;

Paint _fill(Color color) => Paint()..color = color;

typedef _Draw = void Function(Canvas canvas, Size size);

/// A drawing that repeats what the words beside it say.
class _Drawing extends StatelessWidget {
  const _Drawing({required this.size, required this.looks, required this.draw});

  final Size size;
  final Object looks;
  final _Draw draw;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: size, painter: _Painter(looks, draw)),
  );
}

class _Painter extends CustomPainter {
  const _Painter(this.looks, this.draw);

  /// Everything the drawing depends on.
  final Object looks;
  final _Draw draw;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  @override
  bool shouldRepaint(_Painter old) => old.looks != looks;
}

/// One pane for each story in the edition, with a bar under the open one.
class ProgressRail extends StatelessWidget {
  /// Shows story [current] of [total], counted from 1.
  ///
  /// Without a [current] story the edition is over, and every pane is lit.
  const ProgressRail({required this.current, required this.total, super.key});

  /// The open story, or null at the end.
  final int? current;

  /// The number of stories.
  final int total;

  /// The shape of a rail for [total] stories at a text scale of 1.
  static RailDrawing shapeFor(int total) =>
      RailDrawing(ChairsideTokens.panes, total: total);

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    final rail = shapeFor(total);
    return _Drawing(
      size: Size(rail.width, rail.height) * theme.drawingScale,
      looks: (current, total, palette, theme.drawingScale),
      draw: (canvas, size) {
        canvas.scale(theme.drawingScale);
        final outline = _line(
          palette.controlBorder,
          ChairsideTokens.panes.stroke,
        );
        for (final (index, corners) in rail.panes.indexed) {
          final pane = _pane(corners);
          if (index < (current ?? total)) {
            canvas.drawPath(pane, _fill(palette.light));
          }
          canvas.drawPath(pane, outline);
        }
        if (current case final current?) {
          final (from, to) = rail.mark(current);
          canvas.drawLine(
            Offset(from.$1, from.$2),
            Offset(to.$1, to.$2),
            _line(palette.primaryText, RailDrawing.markStroke),
          );
        }
      },
    );
  }
}

/// Four panes that rise like steps. The filled ones show how settled a finding
/// is.
class EvidenceSteps extends StatelessWidget {
  /// Shows [certainty].
  const EvidenceSteps(this.certainty, {super.key});

  /// How settled the finding is.
  final EvidenceCertainty certainty;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final color = theme.palette.controlBorder;
    final steps = StepsDrawing(ChairsideTokens.panes);
    return _Drawing(
      size: Size(steps.width, steps.height) * theme.drawingScale,
      looks: (certainty.steps, color, theme.drawingScale),
      draw: (canvas, size) {
        canvas.scale(theme.drawingScale);
        for (final (index, corners) in steps.panes.indexed) {
          final pane = _pane(corners);
          if (index < certainty.steps) canvas.drawPath(pane, _fill(color));
          canvas.drawPath(pane, _line(color, ChairsideTokens.panes.stroke));
        }
      },
    );
  }
}

/// Two numbers from one sentence, drawn as bars on the shaded side.
///
/// Assistive technology skips them, because the sentence already says it.
class ComparisonBars extends StatelessWidget {
  /// Draws [comparison].
  const ComparisonBars(this.comparison, {super.key});

  /// The two numbers with captions from the story's own sentence.
  final NumberComparison comparison;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final numbers = [comparison.first, comparison.second];
    Widget value(ComparedNumber number) => Text(
      number.value,
      style: theme.wholeWords(
        number.value,
        ChairsideType.figure,
        room: theme.textWidth,
        onOneLine: true,
      ),
    );
    Widget caption(ComparedNumber number) => Text(
      number.caption,
      style: theme.text(
        ChairsideType.caption,
        color: theme.palette.secondaryText,
      ),
    );
    Widget bar(ComparedNumber number) => SizedBox(
      width: double.infinity,
      child: _Bar(number.share, isFirst: number == comparison.first),
    );
    final figure = theme.text(ChairsideType.figure);
    return ExcludeSemantics(
      child:
          ChairsideTokens.textScale.stacksComparison(
            scale: theme.scale,
            width: theme.screen.width,
            value: [
              for (final number in numbers)
                measureText(number.value, figure).width,
            ].reduce(math.max),
            room: theme.textWidth,
            gap: ChairsideTokens.spaceM,
          )
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ChairsideTokens.spaceXl,
              children: [
                for (final number in numbers)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: ChairsideTokens.spaceXs,
                    children: [value(number), bar(number), caption(number)],
                  ),
              ],
            )
          : Table(
              columnWidths: const {
                0: IntrinsicColumnWidth(),
                1: FixedColumnWidth(ChairsideTokens.spaceM),
                2: FlexColumnWidth(),
              },
              children: [
                for (final number in numbers) ...[
                  TableRow(
                    children: [
                      _middle(value(number)),
                      const SizedBox(),
                      _middle(bar(number)),
                    ],
                  ),
                  TableRow(
                    children: [
                      const SizedBox(),
                      const SizedBox(),
                      Padding(
                        padding: EdgeInsets.only(
                          top: ChairsideTokens.spaceXs,
                          bottom: number == comparison.first
                              ? ChairsideTokens.spaceL
                              : 0,
                        ),
                        child: caption(number),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }

  static Widget _middle(Widget child) => TableCell(
    verticalAlignment: TableCellVerticalAlignment.middle,
    child: child,
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.share, {required this.isFirst});

  final double share;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    final palette = ReaderTheme.of(context).palette;
    return _Drawing(
      size: const Size(double.infinity, BarDrawing.height),
      looks: (share, isFirst, palette),
      draw: (canvas, size) {
        final bar = BarDrawing(length: size.width, share: share);
        if (isFirst) {
          canvas.drawPath(_pane(bar.fill), _fill(palette.light));
        } else {
          final line = _line(palette.controlBorder, BarDrawing.lineStroke);
          for (final (from, to) in bar.lines) {
            canvas.drawLine(
              Offset(from.$1, from.$2),
              Offset(to.$1, to.$2),
              line,
            );
          }
        }
        canvas.drawPath(
          _pane(bar.outline),
          _line(palette.controlBorder, BarDrawing.outlineStroke),
        );
      },
    );
  }
}

/// Window light in six panes. It is a wash of color and never a picture.
class WindowLight extends StatelessWidget {
  /// Draws [panes], given as fractions of the width and height.
  const WindowLight(this.panes, {super.key});

  /// The corners of each pane.
  final List<List<Offset>> panes;

  @override
  Widget build(BuildContext context) {
    final color = ReaderTheme.of(context).palette.wash;
    return _Drawing(
      size: Size.infinite,
      looks: (color, panes),
      draw: (canvas, size) {
        canvas.clipRect(Offset.zero & size);
        for (final pane in panes) {
          canvas.drawPath(
            Path()..addPolygon([
              for (final corner in pane) corner.scale(size.width, size.height),
            ], true),
            _fill(color),
          );
        }
      },
    );
  }
}
