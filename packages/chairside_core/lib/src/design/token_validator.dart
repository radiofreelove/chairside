import 'package:meta/meta.dart';

import 'app_copy.dart';
import 'color.dart';
import 'design_tokens.dart';

/// The design rules that every token file must satisfy.
enum TokenRule {
  /// No pure black or pure white.
  pureExtreme,

  /// No color from the retired looks.
  retiredColor,

  /// No surface in hospital blue.
  blueSurface,

  /// Primary text reaches 7.0 to 1 on every app surface.
  primaryTextContrast,

  /// Secondary text reaches 6.0 to 1, or 7.0 to 1 in high contrast.
  secondaryTextContrast,

  /// Control outlines reach 3.0 to 1.
  controlBorderContrast,

  /// Lit panes and filled bars reach 3.0 to 1, or 6.0 to 1 in high contrast.
  lightContrast,

  /// Accent text reaches 4.5 to 1.
  accentContrast,

  /// The main button's label reaches 7.0 to 1.
  primaryLabelContrast,

  /// Text on the website's surfaces meets the same floors.
  webTextContrast,

  /// Things that can be pressed are large and well apart.
  touchTarget,

  /// Text grows as far as the accessibility targets promise.
  textScale,

  /// The layout reaches the smallest screen and keeps the reading width.
  layoutFloor,

  /// Motion is short, and stops completely when it is reduced.
  motion,

  /// Text is large enough to read and uses the bundled weights.
  typeStyle,

  /// Window light and the icon have one pane per possible story.
  windowLight,

  /// Every slot of the interface names a real string.
  copyBinding,
}

/// One way a token file breaks a [TokenRule].
@immutable
final class TokenFinding {
  /// Creates a finding.
  const TokenFinding(this.rule, this.message);

  /// The broken rule.
  final TokenRule rule;

  /// The value at fault and what it measured.
  final String message;

  @override
  String toString() => '${rule.name}: $message';
}

const _retiredColors = {'#1A1715', '#EFE8DC', '#FAF7F2', '#172B21', '#D48B32'};

const _appSurfaces = [
  PaletteColor.canvas,
  PaletteColor.card,
  PaletteColor.inset,
  PaletteColor.dock,
];

const _accents = [
  PaletteColor.accentPositive,
  PaletteColor.accentAttention,
  PaletteColor.accentInfo,
];

/// Checks [tokens] against every [TokenRule].
List<TokenFinding> validateDesignTokens(DesignTokens tokens) => [
  for (final palette in tokens.palettes.values) ..._checkPalette(palette),
  for (final web in tokens.webPalettes.values)
    ..._checkWebPalette(web, tokens.palettes[web.id]!),
  ..._checkSizes(tokens),
  ..._checkType(tokens),
  ..._checkTextScale(tokens),
  ..._checkMotion(tokens.motion),
  ..._checkIconColors(tokens.icon),
  for (final (name, panes) in [
    for (final place in WindowLightPlace.values)
      (place.wire, tokens.windowLight[place]!),
    ('icon', tokens.icon.panes),
  ])
    if (panes.length != 6 || panes.any((pane) => pane.length != 4))
      TokenFinding(
        TokenRule.windowLight,
        '$name needs six panes with four corners each.',
      ),
  for (final MapEntry(key: slot, value: key) in tokens.copy.entries)
    if (!AppCopy.all.containsKey(key))
      TokenFinding(TokenRule.copyBinding, '$slot names no string: $key.'),
];

Iterable<TokenFinding> _checkPalette(Palette palette) sync* {
  final id = palette.id;
  for (final role in PaletteColor.values) {
    yield* _checkColor('${id.wire} ${role.wire}', palette[role]);
  }
  for (final surface in [..._appSurfaces, PaletteColor.wash]) {
    yield* _checkBlue('${id.wire} ${surface.wire}', palette[surface]);
  }

  Iterable<TokenFinding> floor(
    TokenRule rule,
    double least,
    PaletteColor front,
    Iterable<PaletteColor> surfaces,
  ) sync* {
    for (final surface in surfaces) {
      yield* _checkContrast(
        rule,
        least,
        '${id.wire} ${front.wire} on ${surface.wire}',
        palette[front],
        palette[surface],
      );
    }
  }

  yield* floor(TokenRule.primaryTextContrast, 7, PaletteColor.primaryText, [
    ..._appSurfaces,
    PaletteColor.wash,
  ]);
  yield* floor(
    TokenRule.secondaryTextContrast,
    _secondaryFloor(id),
    PaletteColor.secondaryText,
    [..._appSurfaces, PaletteColor.wash],
  );
  yield* floor(
    TokenRule.controlBorderContrast,
    3,
    PaletteColor.controlBorder,
    _appSurfaces,
  );
  yield* floor(
    TokenRule.lightContrast,
    _lightFloor(id),
    PaletteColor.light,
    const [PaletteColor.canvas, PaletteColor.inset],
  );
  for (final accent in _accents) {
    yield* floor(TokenRule.accentContrast, 4.5, accent, _appSurfaces);
  }
  yield* floor(TokenRule.primaryLabelContrast, 7, PaletteColor.primaryLabel, [
    PaletteColor.primaryFill,
  ]);
}

Iterable<TokenFinding> _checkWebPalette(WebPalette web, Palette text) sync* {
  for (final surface in WebSurface.values) {
    final name = '${web.id.wire} web ${surface.wire}';
    yield* _checkColor(name, web[surface]);
    yield* _checkBlue(name, web[surface]);
    for (final (role, least) in [
      (PaletteColor.primaryText, 7.0),
      (PaletteColor.secondaryText, _secondaryFloor(web.id)),
    ]) {
      yield* _checkContrast(
        TokenRule.webTextContrast,
        least,
        '${role.wire} on $name',
        text[role],
        web[surface],
      );
    }
  }
}

double _secondaryFloor(PaletteId id) => id.isHighContrast ? 7 : 6;

double _lightFloor(PaletteId id) => id.isHighContrast ? 6 : 3;

Iterable<TokenFinding> _checkColor(String name, RgbColor color) sync* {
  if (isPureExtreme(color)) {
    yield TokenFinding(TokenRule.pureExtreme, '$name is ${color.hex}.');
  }
  if (_retiredColors.contains(color.hex)) {
    yield TokenFinding(
      TokenRule.retiredColor,
      '$name reuses the retired color ${color.hex}.',
    );
  }
}

Iterable<TokenFinding> _checkIconColors(IconTokens icon) sync* {
  for (final MapEntry(key: look, value: colors) in icon.looks.entries) {
    for (final (part, color) in [
      ('left', colors.left),
      ('right', colors.right),
      ('left_light', colors.leftLight),
      ('right_light', colors.rightLight),
    ]) {
      yield* _checkColor('${look.wire} icon $part', color);
    }
  }
}

Iterable<TokenFinding> _checkBlue(String name, RgbColor color) sync* {
  if (!passesBlueCeiling(color)) {
    yield TokenFinding(
      TokenRule.blueSurface,
      '$name (${color.hex}) is bluer than the ceiling allows.',
    );
  }
}

Iterable<TokenFinding> _checkContrast(
  TokenRule rule,
  double least,
  String name,
  RgbColor front,
  RgbColor back,
) sync* {
  final ratio = contrastRatio(front, back);
  if (ratio < least) {
    yield TokenFinding(
      rule,
      '$name is ${ratio.toStringAsFixed(2)} to 1, below $least.',
    );
  }
}

Iterable<TokenFinding> _checkSizes(DesignTokens tokens) sync* {
  final DesignTokens(:target, :layout, :dock) = tokens;
  final sizes = <(TokenRule, String, bool)>[
    (TokenRule.touchTarget, 'primary_height', target.primaryHeight >= 52),
    (TokenRule.touchTarget, 'dock', target.dock >= 56),
    (TokenRule.touchTarget, 'dock_primary', target.dockPrimary >= 56),
    (TokenRule.touchTarget, 'compact', target.compact >= 48),
    (TokenRule.touchTarget, 'gap', target.gap >= 8),
    (TokenRule.layoutFloor, 'min_width', layout.minWidth == 320),
    (TokenRule.layoutFloor, 'min_height', layout.minHeight == 568),
    (TokenRule.layoutFloor, 'reading_width', layout.readingWidth == 680),
    (
      TokenRule.layoutFloor,
      'masthead_min_height',
      layout.mastheadMinHeight >= 72,
    ),
    // One step above the standard size, text of 17 points has 19.
    (TokenRule.layoutFloor, 'sheet_spare_room', layout.sheetSpareRoom >= 0.12),
    (
      TokenRule.layoutFloor,
      'dock height',
      dock.height >= target.dockPrimary + 2 * dock.padding,
    ),
    (
      TokenRule.layoutFloor,
      'dock opacity',
      dock.opacity >= 0.9 && dock.opacity <= 1,
    ),
  ];
  for (final (rule, name, isFine) in sizes) {
    if (!isFine) yield TokenFinding(rule, '$name breaks its limit.');
  }
}

Iterable<TokenFinding> _checkType(DesignTokens tokens) sync* {
  for (final style in tokens.type.values) {
    yield* _checkStyle(
      style.id,
      size: style.size,
      least: style.id.startsWith('body') || style.id == 'lead' ? 17 : 12,
      weight: style.weight,
      lineHeight: style.lineHeight,
    );
  }
  for (final style in tokens.webType.values) {
    yield* _checkStyle(
      'web ${style.id}',
      size: style.smallSize,
      least: style.id == 'body' || style.id == 'lead' ? 17 : 15,
      weight: style.weight,
      lineHeight: style.lineHeight,
    );
    if (style.largeSize < style.smallSize) {
      yield TokenFinding(
        TokenRule.typeStyle,
        'web ${style.id} shrinks on a wide window.',
      );
    }
  }
}

Iterable<TokenFinding> _checkStyle(
  String name, {
  required double size,
  required double least,
  required int weight,
  required double lineHeight,
}) sync* {
  if (size < least) {
    yield TokenFinding(
      TokenRule.typeStyle,
      '$name has a size of $size, below $least.',
    );
  }
  if (weight < 400 || weight > 700 || lineHeight < 1.05) {
    yield TokenFinding(
      TokenRule.typeStyle,
      '$name has a weight or line height outside the bundled range.',
    );
  }
}

Iterable<TokenFinding> _checkTextScale(DesignTokens tokens) sync* {
  final DesignTokens(textScale: scale, :dock) = tokens;
  for (final name in const ['lead', 'body', 'body_strong']) {
    final size = tokens.type[name]!.size;
    if (scale.pointSize(size, scale: scale.max) < size * scale.max) {
      yield TokenFinding(
        TokenRule.textScale,
        'The $name style must grow to ${scale.max} times its size.',
      );
    }
  }
  final isAsPromised =
      scale.min == 0.85 &&
      scale.max == 3.1 &&
      scale.comfort[ComfortSize.standard] == 1.0 &&
      scale.comfort[ComfortSize.larger] == 1.2 &&
      scale.comfort[ComfortSize.largest] == 1.4 &&
      scale.fitFloor >= 1.75 &&
      scale.stackRowsAbove == 1.5 &&
      scale.stackRowsBelowWidth == 340 &&
      scale.captionBesideNumber >= 12 * tokens.type['caption']!.size &&
      dock.stackAbove == 2.0;
  if (!isAsPromised) {
    yield const TokenFinding(
      TokenRule.textScale,
      'Text must scale from 0.85 to 3.1 with comfort steps of 1.0, 1.2, and '
      '1.4, never shrink a headline below 1.75, stack rows above 1.5 or '
      'under 340 points, give a caption 12 times its size, and wrap the dock '
      'above 2.0.',
    );
  }
}

Iterable<TokenFinding> _checkMotion(MotionTokens motion) sync* {
  if (motion.reduced != 0) {
    yield const TokenFinding(
      TokenRule.motion,
      'Reduced motion must take 0.0 seconds.',
    );
  }
  for (final MapEntry(key: part, value: seconds) in motion.durations.entries) {
    if (seconds <= 0 || seconds > 1) {
      yield TokenFinding(
        TokenRule.motion,
        '${part.wire} must last more than 0 and at most 1 second.',
      );
    }
  }
}
