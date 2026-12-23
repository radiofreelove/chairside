import '../design/design_tokens.dart';
import '../design/pane_drawings.dart';
import 'number_text.dart';

/// The narrow end of the website's fluid type, in CSS pixels.
const _smallWindow = 360;

/// The wide end of the website's fluid type, in CSS pixels.
const _largeWindow = 1280;

/// Writes `tokens.g.css`, the custom properties behind the whole website.
///
/// The page follows the reader's device. The device in the studio has its own
/// look and text size, which plain radio buttons change through `:has()`.
String emitCss(DesignTokens tokens) {
  final css = StringBuffer('/* $generatedNotice */\n');

  for (final font in tokens.fonts.values) {
    css.write(
      '\n@font-face {\n'
      '  font-family: "${font.family}";\n'
      '  src: url("/fonts/${font.file.split('/').last}.woff2") '
      'format("woff2");\n'
      '  font-weight: 400 700;\n'
      '  font-style: normal;\n'
      '  font-display: swap;\n'
      '}\n',
    );
  }

  _block(css, ':root', {
    'color-scheme': 'light dark',
    for (final font in tokens.fonts.values)
      '--font-${font.id}': '"${font.family}", ${font.fallback}',
    ..._colors(tokens, PaletteId.daylight),
    for (final MapEntry(key: name, value: size) in tokens.space.entries)
      '--space-$name': _px(size),
    for (final MapEntry(key: name, value: size) in tokens.radius.entries)
      '--radius-$name': _px(size),
    '--target-primary-height': _px(tokens.target.primaryHeight),
    '--target-dock': _px(tokens.target.dock),
    '--target-dock-primary': _px(tokens.target.dockPrimary),
    '--target-compact': _px(tokens.target.compact),
    '--target-gap': _px(tokens.target.gap),
    '--reading-width': _px(tokens.layout.readingWidth),
    '--gutter': _px(tokens.layout.gutter),
    '--gutter-compact': _px(tokens.layout.gutterCompact),
    '--masthead-min-height': _px(tokens.layout.mastheadMinHeight),
    '--dock-margin': _px(tokens.dock.margin),
    '--dock-padding': _px(tokens.dock.padding),
    '--dock-radius': _px(tokens.dock.radius),
    '--dock-opacity': '${numberText(tokens.dock.opacity * 100)}%',
    '--dock-blur': _px(tokens.dock.blur),
    '--pane-gap': _px(tokens.panes.gap),
    '--pane-width': _px(tokens.panes.width),
    '--pane-height': _px(tokens.panes.height),
    '--pane-stroke': _px(tokens.panes.stroke),
    '--pane-lean': _px(tokens.panes.slant * tokens.panes.height),
    '--pane-word-shift': _px(RailDrawing(tokens.panes, total: 1).wordShift),
    ..._motion(tokens, reduceMotion: false),
    for (final style in tokens.webType.values) ...{
      '--web-${style.id}':
          'normal ${style.weight} ${_fluid(style.smallSize, style.largeSize)}'
          '/${numberText(style.lineHeight)} var(--font-${style.font.id})',
      '--web-${style.id}-tracking': '${numberText(style.tracking)}em',
    },
  });
  _block(
    css,
    ':root',
    _colors(tokens, PaletteId.evening),
    media: '(prefers-color-scheme: dark)',
  );
  _block(
    css,
    ':root',
    _colors(tokens, PaletteId.daylightHighContrast),
    media: '(prefers-contrast: more)',
  );
  _block(
    css,
    ':root',
    _colors(tokens, PaletteId.eveningHighContrast),
    media: '(prefers-contrast: more) and (prefers-color-scheme: dark)',
  );
  _block(
    css,
    ':root',
    _motion(tokens, reduceMotion: true),
    media: '(prefers-reduced-motion: reduce)',
  );

  // A size is worked out on the element that declares it, so the device can
  // change its own text scale without touching the page around it.
  _block(css, '.device', {
    '--text-scale': numberText(tokens.textScale.comfort[ComfortSize.standard]!),
    for (final style in tokens.type.values) ...{
      '--type-${_dashed(style.id)}':
          'normal ${style.weight} '
          'calc(${_rem(style.size)} * var(--text-scale))'
          '/${numberText(style.lineHeight)} var(--font-${style.font.id})',
      '--type-${_dashed(style.id)}-tracking': '${numberText(style.tracking)}em',
    },
  });
  for (final size in ComfortSize.values) {
    _block(css, '.studio:has(#studio-text-${size.wire}:checked) .device', {
      '--text-scale': numberText(tokens.textScale.comfort[size]!),
    });
  }
  for (final isHighContrast in [false, true]) {
    for (final (look, isDark) in [('daylight', false), ('evening', true)]) {
      _block(
        css,
        '.studio:has(#studio-look-$look:checked) .device',
        _colors(
          tokens,
          PaletteId.of(dark: isDark, highContrast: isHighContrast),
          isDevice: true,
        ),
        media: isHighContrast ? '(prefers-contrast: more)' : null,
      );
    }
  }
  return css.toString();
}

void _block(
  StringBuffer css,
  String selector,
  Map<String, String> properties, {
  String? media,
}) {
  final indent = media == null ? '' : '  ';
  css.write('\n');
  if (media != null) css.write('@media $media {\n');
  css.write('$indent$selector {\n');
  for (final MapEntry(key: name, :value) in properties.entries) {
    css.write('$indent  $name: $value;\n');
  }
  css.write('$indent}\n');
  if (media != null) css.write('}\n');
}

Map<String, String> _colors(
  DesignTokens tokens,
  PaletteId id, {
  bool isDevice = false,
}) => {
  if (isDevice) 'color-scheme': id.isDark ? 'dark' : 'light',
  for (final role in PaletteColor.values)
    '--${_dashed(role.wire)}': tokens.palettes[id]![role].hex,
  if (!isDevice)
    for (final surface in WebSurface.values)
      '--${_dashed(surface.wire)}': tokens.webPalettes[id]![surface].hex,
};

Map<String, String> _motion(
  DesignTokens tokens, {
  required bool reduceMotion,
}) => {
  for (final part in MotionToken.values)
    '--motion-${_dashed(part.wire)}':
        '${numberText(tokens.motion.seconds(part, reduceMotion: reduceMotion))}s',
};

String _fluid(double small, double large) {
  if (small == large) return _rem(small);
  final slope = (large - small) / (_largeWindow - _smallWindow);
  return 'clamp(${_rem(small)}, ${_rem(small - slope * _smallWindow)} + '
      '${numberText(slope * 100)}vw, ${_rem(large)})';
}

String _px(double value) => '${numberText(value)}px';

String _rem(double pixels) => '${numberText(pixels / 16)}rem';

String _dashed(String wire) => wire.replaceAll('_', '-');
