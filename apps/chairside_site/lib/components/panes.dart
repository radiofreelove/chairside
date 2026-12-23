import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// A small drawing that repeats what the words beside it say.
///
/// It is hidden from assistive technology for that reason.
Component _drawing({
  required String classes,
  required double width,
  required double height,
  required List<Component> children,
  bool stretches = false,
}) => svg(
  classes: classes,
  viewBox: '0 0 ${_short(width)} ${_short(height)}',
  attributes: {
    'width': _short(width),
    'height': _short(height),
    'aria-hidden': 'true',
    'focusable': 'false',
    if (stretches) 'preserveAspectRatio': 'none',
  },
  children,
);

Component _path(String classes, String data) =>
    Component.element(tag: 'path', classes: classes, attributes: {'d': data});

Component _pane(Pane corners, String classes) => _path(
  classes,
  'M${[for (final corner in corners) _at(corner)].join('L')}Z',
);

String _line(DrawingLine line) => 'M${_at(line.$1)}L${_at(line.$2)}';

String _at(DrawingPoint point) => '${_short(point.$1)} ${_short(point.$2)}';

String _short(double value) {
  final text = value.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// One pane for each story in the edition, with a bar under the current one.
class ProgressRail extends StatelessComponent {
  /// Shows story [current] of [total], counted from 1.
  const ProgressRail({
    required this.tokens,
    required this.current,
    required this.total,
    super.key,
  });

  /// The size and slant of a pane.
  final PaneTokens tokens;

  /// The story that is open.
  final int current;

  /// The number of stories.
  final int total;

  @override
  Component build(BuildContext context) {
    final rail = RailDrawing(tokens, total: total);
    return _drawing(
      classes: 'rail-panes',
      width: rail.width,
      height: rail.height,
      children: [
        for (final (index, pane) in rail.panes.indexed)
          _pane(pane, index < current ? 'pane is-lit' : 'pane'),
        _path('rail-mark', _line(rail.mark(current))),
      ],
    );
  }
}

/// Four panes that rise like steps. The filled ones show how settled a
/// finding is.
class EvidenceSteps extends StatelessComponent {
  /// Shows [certainty] with panes that lean like the rail.
  const EvidenceSteps(this.tokens, this.certainty, {super.key});

  /// The slant and the outline of a pane.
  final PaneTokens tokens;

  /// How settled the finding is.
  final EvidenceCertainty certainty;

  @override
  Component build(BuildContext context) {
    final steps = StepsDrawing(tokens);
    return _drawing(
      classes: 'steps',
      width: steps.width,
      height: steps.height,
      children: [
        for (final (index, pane) in steps.panes.indexed)
          _pane(pane, index < certainty.steps ? 'step is-met' : 'step'),
      ],
    );
  }
}

/// Two numbers from one sentence, drawn as bars on the shaded side.
class ComparisonBars extends StatelessComponent {
  /// Draws [comparison].
  const ComparisonBars(this.comparison, {super.key});

  /// The two numbers with captions from the story's own sentence.
  final NumberComparison comparison;

  /// The page stretches the drawing to the width that it has.
  static const _length = 200.0;

  @override
  Component build(BuildContext context) => div(
    classes: 'figures',
    attributes: const {'aria-hidden': 'true'},
    [
      _figure(comparison.first, isFirst: true),
      _figure(comparison.second, isFirst: false),
    ],
  );

  static Component _figure(ComparedNumber number, {required bool isFirst}) {
    final bar = BarDrawing(length: _length, share: number.share);
    return div(classes: 'figure', [
      span(classes: 'figure-value', [.text(number.value)]),
      _drawing(
        classes: 'bar',
        width: _length,
        height: BarDrawing.height,
        stretches: true,
        children: [
          if (isFirst)
            _pane(bar.fill, 'bar-light')
          else if (bar.lines.isNotEmpty)
            _path('bar-lines', bar.lines.map(_line).join()),
          _pane(bar.outline, 'bar-outline'),
        ],
      ),
      span(classes: 'figure-caption', [.text(number.caption)]),
    ]);
  }
}
