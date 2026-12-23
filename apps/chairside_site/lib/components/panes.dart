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

/// A pane that leans like the light: straight across, slanted on the sides.
Component _pane({
  required double left,
  required double top,
  required double width,
  required double height,
  required double lean,
  required String classes,
}) => Component.element(
  tag: 'path',
  classes: classes,
  attributes: {
    'd':
        'M${_short(left + lean)} ${_short(top)}'
        'H${_short(left + lean + width)}'
        'L${_short(left + width)} ${_short(top + height)}'
        'H${_short(left)}Z',
  },
);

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
    final lean = tokens.height * tokens.slant;
    final step = tokens.width + tokens.gap;
    final edge = tokens.stroke;
    return _drawing(
      classes: 'rail-panes',
      width: total * step - tokens.gap + lean + edge * 2,
      height: tokens.height + 8,
      children: [
        for (var index = 0; index < total; index++)
          _pane(
            left: edge + index * step,
            top: edge,
            width: tokens.width,
            height: tokens.height - edge,
            lean: lean,
            classes: index < current ? 'pane is-lit' : 'pane',
          ),
        Component.element(
          tag: 'path',
          classes: 'rail-mark',
          attributes: {
            'd':
                'M${_short(edge + (current - 1) * step)} '
                '${_short(tokens.height + 5)}h${_short(tokens.width)}',
          },
        ),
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

  static const _width = 9.0;
  static const _gap = 3.0;
  static const _height = 17.0;
  static const _rise = 3.0;

  @override
  Component build(BuildContext context) => _drawing(
    classes: 'steps',
    width:
        EvidenceCertainty.maxSteps * (_width + _gap) + _height * tokens.slant,
    height: _height + tokens.stroke,
    children: [
      for (var step = 0; step < EvidenceCertainty.maxSteps; step++)
        if (_height - (EvidenceCertainty.maxSteps - 1 - step) * _rise
            case final height)
          _pane(
            left: tokens.stroke + step * (_width + _gap),
            top: _height - height + tokens.stroke / 2,
            width: _width,
            height: height - tokens.stroke / 2,
            lean: height * tokens.slant,
            classes: step < certainty.steps ? 'step is-met' : 'step',
          ),
    ],
  );
}

/// Two numbers from one sentence, drawn as bars on the shaded side.
class ComparisonBars extends StatelessComponent {
  /// Draws [comparison].
  const ComparisonBars(this.comparison, {super.key});

  /// The two numbers with captions from the story's own sentence.
  final NumberComparison comparison;

  @override
  Component build(BuildContext context) => div(
    classes: 'figures',
    attributes: const {'aria-hidden': 'true'},
    [
      _bar(comparison.first, isFirst: true),
      _bar(comparison.second, isFirst: false),
    ],
  );

  static const _length = 200.0;
  static const _height = 13.0;
  static const _lean = 3.0;

  static Component _bar(ComparedNumber number, {required bool isFirst}) {
    const inside = _length - _lean - 2;
    final filled = inside * number.share;
    return div(classes: 'figure', [
      span(classes: 'figure-value', [.text(number.value)]),
      _drawing(
        classes: 'bar',
        width: _length,
        height: _height,
        stretches: true,
        children: [
          if (isFirst && filled > 0)
            _pane(
              left: 1,
              top: 1,
              width: filled,
              height: _height - 2,
              lean: _lean,
              classes: 'bar-light',
            )
          else if (filled > 0)
            Component.element(
              tag: 'path',
              classes: 'bar-lines',
              attributes: {
                'd': [
                  for (var x = 3.5; x <= filled; x += 3.5)
                    'M${_short(1 + x)} ${_short(_height - 1)}'
                        'l${_short(_lean)} ${_short(2 - _height)}',
                ].join(),
              },
            ),
          _pane(
            left: 1,
            top: 1,
            width: inside,
            height: _height - 2,
            lean: _lean,
            classes: 'bar-outline',
          ),
        ],
      ),
      span(classes: 'figure-caption', [.text(number.caption)]),
    ]);
  }
}

String _short(double value) {
  final text = value.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}
