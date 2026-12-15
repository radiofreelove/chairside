/// The four app palettes and the rules every palette must meet.
///
/// See docs/design-system.md. Tests check every palette against
/// [PaletteRules], so a color change that breaks contrast or the blue
/// ceiling fails the build.
library;

import 'dart:math' as math;

/// An opaque sRGB color.
final class ChairsideColor {
  /// A color from `0xRRGGBB`.
  const ChairsideColor(this.rgb) : assert(rgb >= 0 && rgb <= 0xFFFFFF);

  /// Parses `#RRGGBB`. Returns null for anything else.
  static ChairsideColor? tryParse(String hex) {
    final match = RegExp(r'^#([0-9A-Fa-f]{6})$').firstMatch(hex);
    if (match == null) return null;
    return ChairsideColor(int.parse(match[1]!, radix: 16));
  }

  /// The color as `0xRRGGBB`.
  final int rgb;

  int get red => (rgb >> 16) & 0xFF;
  int get green => (rgb >> 8) & 0xFF;
  int get blue => rgb & 0xFF;

  /// The color as `0xFFRRGGBB`, the form Flutter's `Color` takes.
  int get argb => 0xFF000000 | rgb;

  /// How far the blue channel is above the larger of red and green, on a
  /// 0 to 1 scale. Negative when blue is the smaller channel.
  double get blueExcess => (blue - math.max(red, green)) / 255;

  /// WCAG 2.x relative luminance, 0 (black) to 1 (white).
  double get relativeLuminance =>
      0.2126 * _linear(red) + 0.7152 * _linear(green) + 0.0722 * _linear(blue);

  static double _linear(int channel) {
    final c = channel / 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  /// WCAG 2.x contrast ratio with [other], from 1 to 21.
  double contrastWith(ChairsideColor other) {
    final a = relativeLuminance;
    final b = other.relativeLuminance;
    return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
  }

  /// `#RRGGBB` in capitals.
  String get hex => '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';

  @override
  bool operator ==(Object other) => other is ChairsideColor && other.rgb == rgb;

  @override
  int get hashCode => rgb.hashCode;

  @override
  String toString() => hex;
}

/// The palette a reader picks in Comfort settings.
enum PaletteBase {
  warmDark('Warm Dark'),
  warmPaper('Warm Paper');

  const PaletteBase(this.label);

  /// The name shown in Comfort settings.
  final String label;

  /// The value stored on the device.
  String get storageValue => name;

  static PaletteBase? fromStorage(String value) {
    for (final base in values) {
      if (base.storageValue == value) return base;
    }
    return null;
  }
}

/// One of the four palettes.
enum PaletteId {
  warmDark('Warm Dark'),
  warmPaper('Warm Paper'),
  warmDarkHighContrast('Warm Dark High Contrast'),
  warmPaperHighContrast('Warm Paper High Contrast');

  const PaletteId(this.label);

  final String label;

  /// The palette for a reader's choice, switching to the high-contrast pair
  /// when iOS Increase Contrast is on.
  static PaletteId resolve(
    PaletteBase base, {
    required bool increaseContrast,
  }) => switch ((base, increaseContrast)) {
    (PaletteBase.warmDark, false) => warmDark,
    (PaletteBase.warmDark, true) => warmDarkHighContrast,
    (PaletteBase.warmPaper, false) => warmPaper,
    (PaletteBase.warmPaper, true) => warmPaperHighContrast,
  };

  Palette get palette => switch (this) {
    warmDark => Palette.warmDark,
    warmPaper => Palette.warmPaper,
    warmDarkHighContrast => Palette.warmDarkHighContrast,
    warmPaperHighContrast => Palette.warmPaperHighContrast,
  };

  /// Whether text is light on a dark canvas.
  bool get isDark => this == warmDark || this == warmDarkHighContrast;
}

/// The ten color tokens of one palette.
final class Palette {
  const Palette({
    required this.id,
    required this.canvas,
    required this.card,
    required this.well,
    required this.border,
    required this.controlBorder,
    required this.primaryText,
    required this.secondaryText,
    required this.sage,
    required this.amber,
    required this.presence,
  });

  final PaletteId id;

  /// Screen background.
  final ChairsideColor canvas;

  /// Story cards and sheets.
  final ChairsideColor card;

  /// Inset areas inside cards: study notes, the question field.
  final ChairsideColor well;

  /// Hairlines and card edges. Decorative only.
  final ChairsideColor border;

  /// Outlines of buttons, toggles and fields.
  final ChairsideColor controlBorder;

  /// Headlines and body text.
  final ChairsideColor primaryText;

  /// Dates, sources, captions.
  final ChairsideColor secondaryText;

  /// Positive and confirming accents: saved state, quiet nod.
  final ChairsideColor sage;

  /// Attention accents: safety notices, correction notes.
  final ChairsideColor amber;

  /// The masthead's quiet presence line and focus rings.
  final ChairsideColor presence;

  /// The three surfaces text and controls sit on.
  Map<String, ChairsideColor> get surfaces => {
    'canvas': canvas,
    'card': card,
    'well': well,
  };

  /// Every token by name, in the order of the design system table.
  Map<String, ChairsideColor> get tokens => {
    'canvas': canvas,
    'card': card,
    'well': well,
    'border': border,
    'controlBorder': controlBorder,
    'primaryText': primaryText,
    'secondaryText': secondaryText,
    'sage': sage,
    'amber': amber,
    'presence': presence,
  };

  static const Palette warmDark = Palette(
    id: PaletteId.warmDark,
    canvas: ChairsideColor(0x1A1715),
    card: ChairsideColor(0x24201D),
    well: ChairsideColor(0x2E2925),
    border: ChairsideColor(0x3A332E),
    controlBorder: ChairsideColor(0x857B71),
    primaryText: ChairsideColor(0xEDE6DC),
    secondaryText: ChairsideColor(0xB8AFA3),
    sage: ChairsideColor(0x8FB996),
    amber: ChairsideColor(0xDFA86A),
    presence: ChairsideColor(0xA3BFA8),
  );

  static const Palette warmPaper = Palette(
    id: PaletteId.warmPaper,
    canvas: ChairsideColor(0xEFE8DC),
    card: ChairsideColor(0xF8F3EB),
    well: ChairsideColor(0xE6DEC9),
    border: ChairsideColor(0xD5CBB8),
    controlBorder: ChairsideColor(0x786E62),
    primaryText: ChairsideColor(0x231F1C),
    secondaryText: ChairsideColor(0x574E46),
    sage: ChairsideColor(0x2D5A3C),
    amber: ChairsideColor(0x8A4F17),
    presence: ChairsideColor(0x3E6B4E),
  );

  static const Palette warmDarkHighContrast = Palette(
    id: PaletteId.warmDarkHighContrast,
    canvas: ChairsideColor(0x1A1715),
    card: ChairsideColor(0x24201D),
    well: ChairsideColor(0x2E2925),
    border: ChairsideColor(0x7D7369),
    controlBorder: ChairsideColor(0xA69C91),
    primaryText: ChairsideColor(0xF7F2EA),
    secondaryText: ChairsideColor(0xD4CBC0),
    sage: ChairsideColor(0xA6D4AD),
    amber: ChairsideColor(0xF0BD7E),
    presence: ChairsideColor(0xB5D4BA),
  );

  static const Palette warmPaperHighContrast = Palette(
    id: PaletteId.warmPaperHighContrast,
    canvas: ChairsideColor(0xEFE8DC),
    card: ChairsideColor(0xF8F3EB),
    well: ChairsideColor(0xE6DEC9),
    border: ChairsideColor(0x82776B),
    controlBorder: ChairsideColor(0x595046),
    primaryText: ChairsideColor(0x171412),
    secondaryText: ChairsideColor(0x403932),
    sage: ChairsideColor(0x1C472A),
    amber: ChairsideColor(0x66370A),
    presence: ChairsideColor(0x244C32),
  );

  /// All four, in [PaletteId] order.
  static const List<Palette> all = [
    warmDark,
    warmPaper,
    warmDarkHighContrast,
    warmPaperHighContrast,
  ];
}

/// The palette rules from docs/design-system.md.
abstract final class PaletteRules {
  /// Rule 2: blue may exceed the larger of red and green by at most this.
  static const double blueCeiling = 0.08;

  /// Rule 3: primary text on canvas, card and well.
  static const double primaryTextMinimum = 7;

  /// Rule 4: secondary text on canvas.
  static const double secondaryTextMinimum = 6.5;

  /// Rule 5: control borders on canvas, card and well (WCAG 2.2 SC 1.4.11).
  static const double controlBorderMinimum = 3;

  /// Rule 6: accent colors used for text, on canvas, card and well.
  static const double accentMinimum = 4.5;

  /// Every way [palette] breaks the rules, in plain words. Empty when it
  /// passes.
  static List<String> violations(Palette palette) {
    final problems = <String>[];
    void contrast(
      String token,
      ChairsideColor color,
      Map<String, ChairsideColor> on,
      double minimum,
    ) {
      for (final MapEntry(key: surface, value: background) in on.entries) {
        final ratio = color.contrastWith(background);
        if (ratio < minimum) {
          problems.add(
            '$token on $surface is ${ratio.toStringAsFixed(2)}:1, '
            'below $minimum:1',
          );
        }
      }
    }

    for (final MapEntry(key: token, value: color) in palette.tokens.entries) {
      if (color.rgb == 0xFFFFFF) problems.add('$token is pure white');
      if (color.blueExcess > blueCeiling) {
        problems.add('$token ${color.hex} is past the blue ceiling');
      }
    }
    contrast(
      'primaryText',
      palette.primaryText,
      palette.surfaces,
      primaryTextMinimum,
    );
    contrast('secondaryText', palette.secondaryText, {
      'canvas': palette.canvas,
    }, secondaryTextMinimum);
    contrast(
      'controlBorder',
      palette.controlBorder,
      palette.surfaces,
      controlBorderMinimum,
    );
    for (final (token, color) in [
      ('sage', palette.sage),
      ('amber', palette.amber),
      ('presence', palette.presence),
    ]) {
      contrast(token, color, palette.surfaces, accentMinimum);
    }
    return problems;
  }
}
