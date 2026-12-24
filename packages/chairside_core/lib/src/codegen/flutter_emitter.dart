import '../design/color.dart';
import '../design/design_tokens.dart';
import 'color_docs.dart';
import 'number_text.dart';

/// Writes `design_tokens.g.dart` for the Flutter design twin.
///
/// The output is already in the style of `dart format`, so the formatter has
/// nothing to change.
String emitFlutterTokens(DesignTokens tokens) {
  final dart = StringBuffer()
    ..writeln('// $generatedNotice')
    ..writeln('// Source: config/design_tokens.json')
    ..writeln()
    ..writeln("import 'package:chairside_core/chairside_core.dart';")
    ..writeln("import 'package:flutter/painting.dart';")
    ..writeln();
  _writePalettes(dart, tokens);
  _writeTokens(dart, tokens);
  _writeType(dart, tokens);
  return dart.toString();
}

void _writePalettes(StringBuffer dart, DesignTokens tokens) {
  dart
    ..writeln('/// The colors of one look.')
    ..writeln('final class ChairsidePalette {')
    ..writeln('  const ChairsidePalette._({');
  for (final role in PaletteColor.values) {
    dart.writeln('    required this.${role.name},');
  }
  dart
    ..writeln('  });')
    ..writeln()
    ..writeln("  /// Chooses the look for the reader's settings.")
    ..writeln('  factory ChairsidePalette.of({')
    ..writeln('    required bool dark,')
    ..writeln('    required bool highContrast,')
    ..writeln(
      '  }) => switch (PaletteId.of(dark: dark, highContrast: highContrast)) {',
    );
  for (final id in PaletteId.values) {
    dart.writeln('    PaletteId.${id.name} => ${id.name},');
  }
  dart.writeln('  };');
  for (final palette in tokens.palettes.values) {
    dart
      ..writeln()
      ..writeln('  /// ${paletteDocs[palette.id]}')
      ..writeln(
        _call('  static const ${palette.id.name} = ChairsidePalette._', [
          for (final role in PaletteColor.values)
            '${role.name}: ${_color(palette[role])}',
        ]),
      );
  }
  for (final role in PaletteColor.values) {
    dart
      ..writeln()
      ..writeln('  /// ${paletteColorDocs[role]}')
      ..writeln('  final Color ${role.name};');
  }
  dart
    ..writeln('}')
    ..writeln();
}

void _writeTokens(StringBuffer dart, DesignTokens tokens) {
  void constant(String doc, String declaration, List<String> arguments) => dart
    ..writeln()
    ..writeln('  /// $doc')
    ..writeln(_call('  static const $declaration', arguments));

  dart
    ..writeln('/// Every size, distance, and duration.')
    ..write('abstract final class ChairsideTokens {');
  final scale = tokens.textScale;
  final comfort = {
    for (final size in ComfortSize.values)
      'ComfortSize.${size.name}': scale.comfort[size]!,
  };
  final durations = {
    for (final part in MotionToken.values)
      'MotionToken.${part.name}': tokens.motion.durations[part]!,
  };
  constant('How text grows.', 'textScale = TextScaleTokens', [
    'min: ${numberText(scale.min)}',
    'max: ${numberText(scale.max)}',
    'stopGrowingAt: ${numberText(scale.stopGrowingAt)}',
    'fitFloor: ${numberText(scale.fitFloor)}',
    'comfort: ${_map(comfort)}',
    'stackRowsAbove: ${numberText(scale.stackRowsAbove)}',
    'stackRowsBelowWidth: ${numberText(scale.stackRowsBelowWidth)}',
    'captionBesideNumber: ${numberText(scale.captionBesideNumber)}',
  ]);
  constant('The size of things that can be pressed.', 'target = TargetTokens', [
    'primaryHeight: ${numberText(tokens.target.primaryHeight)}',
    'dock: ${numberText(tokens.target.dock)}',
    'dockPrimary: ${numberText(tokens.target.dockPrimary)}',
    'compact: ${numberText(tokens.target.compact)}',
    'gap: ${numberText(tokens.target.gap)}',
  ]);
  constant('The page geometry.', 'layout = LayoutTokens', [
    'minWidth: ${numberText(tokens.layout.minWidth)}',
    'minHeight: ${numberText(tokens.layout.minHeight)}',
    'compactBelow: ${numberText(tokens.layout.compactBelow)}',
    'readingWidth: ${numberText(tokens.layout.readingWidth)}',
    'mastheadMinHeight: ${numberText(tokens.layout.mastheadMinHeight)}',
    'sheetSpareRoom: ${numberText(tokens.layout.sheetSpareRoom)}',
    'gutter: ${numberText(tokens.layout.gutter)}',
    'gutterCompact: ${numberText(tokens.layout.gutterCompact)}',
  ]);
  constant("The floating dock's shape.", 'dock = DockTokens', [
    'height: ${numberText(tokens.dock.height)}',
    'margin: ${numberText(tokens.dock.margin)}',
    'padding: ${numberText(tokens.dock.padding)}',
    'radius: ${numberText(tokens.dock.radius)}',
    'opacity: ${numberText(tokens.dock.opacity)}',
    'blur: ${numberText(tokens.dock.blur)}',
    'toolLabelWidth: ${numberText(tokens.dock.toolLabelWidth)}',
    'oneRowFrom: ${numberText(tokens.dock.oneRowFrom)}',
    'stackAbove: ${numberText(tokens.dock.stackAbove)}',
  ]);
  constant('The shape of small window panes.', 'panes = PaneTokens', [
    'slant: ${numberText(tokens.panes.slant)}',
    'gap: ${numberText(tokens.panes.gap)}',
    'width: ${numberText(tokens.panes.width)}',
    'height: ${numberText(tokens.panes.height)}',
    'stroke: ${numberText(tokens.panes.stroke)}',
  ]);
  constant('How long things move, in seconds.', 'motion = MotionTokens', [
    'durations: ${_map(durations)}',
    'reduced: ${numberText(tokens.motion.reduced)}',
  ]);
  for (final (prefix, noun, values) in [
    ('space', 'space', tokens.space),
    ('radius', 'corner radius', tokens.radius),
  ]) {
    for (final MapEntry(key: name, :value) in values.entries) {
      dart
        ..writeln()
        ..writeln('  /// The `$name` $noun.')
        ..writeln(
          '  static const double ${camelCase('${prefix}_$name')} = '
          '${numberText(value)};',
        );
    }
  }
  for (final (place, name, where) in [
    (WindowLightPlace.masthead, 'mastheadLight', 'the masthead'),
    (WindowLightPlace.endCard, 'endCardLight', 'the end card'),
  ]) {
    dart
      ..writeln()
      ..writeln(
        '  /// The six panes of light behind $where, as fractions of its size.',
      )
      ..writeln('  static const $name = <List<Offset>>[');
    for (final pane in tokens.windowLight[place]!) {
      dart.writeln('    [');
      for (final corner in pane) {
        dart.writeln(
          '      Offset(${numberText(corner.x)}, ${numberText(corner.y)}),',
        );
      }
      dart.writeln('    ],');
    }
    dart.writeln('  ];');
  }
  dart
    ..writeln('}')
    ..writeln();
}

void _writeType(StringBuffer dart, DesignTokens tokens) {
  dart
    ..writeln('/// Every text style, at a text scale of 1.')
    ..write('abstract final class ChairsideType {');
  for (final style in tokens.type.values) {
    dart
      ..writeln()
      ..writeln('  /// The `${style.id}` style.')
      ..writeln(
        _call('  static const ${camelCase(style.id)} = TextStyle', [
          "fontFamily: '${style.font.family}'",
          'fontSize: ${numberText(style.size)}',
          'height: ${numberText(style.lineHeight)}',
          'fontWeight: FontWeight(${style.weight})',
          'fontVariations: [FontVariation.weight(${style.weight})]',
          'letterSpacing: ${numberText(style.tracking * style.size)}',
          'leadingDistribution: TextLeadingDistribution.even',
        ]),
      );
  }
  dart.writeln('}');
}

String _color(RgbColor color) => 'Color(0xFF${color.hex.substring(1)})';

/// A map literal inside an argument list, one entry per line.
String _map(Map<String, double> entries) {
  final lines = [
    for (final MapEntry(:key, :value) in entries.entries)
      '      $key: ${numberText(value)},\n',
  ];
  return '{\n${lines.join()}    }';
}

/// A call on one line when it fits in 80 columns, or one argument per line.
String _call(String start, List<String> arguments) {
  final oneLine = '$start(${arguments.join(', ')});';
  if (oneLine.length <= 80 && !oneLine.contains('\n')) return oneLine;
  final lines = [for (final argument in arguments) '    $argument,\n'];
  return '$start(\n${lines.join()}  );';
}
