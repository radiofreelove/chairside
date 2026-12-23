import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// Window light on one half of the folded sheet.
///
/// Three panes fall on each half, and they change direction at the fold. On a
/// wide window the fold runs down the page. On a narrow one it runs across,
/// so each half has two drawings and the style sheet shows one of them.
/// Assistive technology skips both.
class FoldLight extends StatelessComponent {
  /// Light on the page that faces the window.
  const FoldLight.onPage({super.key})
    : _onFold = false,
      _wide = '0 0 640 860',
      _tall = '0 0 390 640';

  /// Light on the half that lies in shade.
  const FoldLight.onFold({super.key})
    : _onFold = true,
      _wide = '0 0 640 860',
      _tall = '0 0 390 640';

  final bool _onFold;
  final String _wide;
  final String _tall;

  @override
  Component build(BuildContext context) => .fragment([
    _drawing('light light-wide', _wide, [
      for (var row = 0; row < 3; row++)
        if (_onFold)
          _wideOnFold(40.0 + row * 262)
        else
          _wideOnPage(40.0 + row * 262),
    ]),
    _drawing('light light-tall', _tall, [
      for (var column = 0; column < 3; column++)
        if (_onFold)
          _tallOnFold(18.0 + column * 124)
        else
          _tallOnPage(18.0 + column * 124),
    ]),
  ]);

  static List<(double, double)> _wideOnPage(double y) => [
    (96, y + 10),
    (628, y + 74),
    (628, y + 300),
    (96, y + 236),
  ];

  static List<(double, double)> _wideOnFold(double y) => [
    (12, y + 70),
    (592, y - 78),
    (592, y + 148),
    (12, y + 296),
  ];

  static List<(double, double)> _tallOnPage(double x) => [
    (x + 96, 56 + x * 0.07),
    (x + 208, 64 + x * 0.07),
    (x + 112, 628),
    (x, 628),
  ];

  static List<(double, double)> _tallOnFold(double x) => [
    (x, 12),
    (x + 112, 12),
    (x + 172, 590 - x * 0.07),
    (x + 60, 598 - x * 0.07),
  ];
}

/// The six-pane window that the app draws, as a wash of light.
class WindowWash extends StatelessComponent {
  /// Draws the light for [place] with the shapes from the design tokens.
  const WindowWash(this.tokens, this.place, {super.key});

  /// The design tokens that hold the shapes.
  final DesignTokens tokens;

  /// Where the light falls.
  final WindowLightPlace place;

  @override
  Component build(BuildContext context) => _drawing('wash', '0 0 1000 1000', [
    for (final pane in tokens.windowLight[place]!)
      [for (final corner in pane) (corner.x * 1000, corner.y * 1000)],
  ]);
}

Component _drawing(
  String classes,
  String viewBox,
  List<List<(double, double)>> panes,
) => svg(
  classes: classes,
  viewBox: viewBox,
  attributes: const {
    'preserveAspectRatio': 'none',
    'aria-hidden': 'true',
    'focusable': 'false',
  },
  [
    for (final pane in panes)
      Component.element(
        tag: 'polygon',
        attributes: {
          'points': [for (final (x, y) in pane) '${_short(x)},${_short(y)}']
              .join(' '),
        },
      ),
  ],
);

String _short(double value) {
  final text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}
