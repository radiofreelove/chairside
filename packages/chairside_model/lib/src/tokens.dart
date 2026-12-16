/// Type, layout and comfort tokens from docs/design-system.md.
library;

import 'dart:math' as math;

/// The three bundled font families. No font is fetched at runtime.
enum FontFamily {
  sourceSerif4('Source Serif 4'),
  atkinsonHyperlegibleNext('Atkinson Hyperlegible Next'),
  atkinsonHyperlegibleMono('Atkinson Hyperlegible Mono');

  const FontFamily(this.familyName);

  /// The workspace package that bundles the font files.
  static const String packageName = 'chairside_fonts';

  /// The family name the font files declare.
  final String familyName;

  /// The family name used when resolving fonts bundled in [packageName].
  String get packageFamilyName => 'packages/$packageName/$familyName';
}

/// Line height for body text, as a multiple of the font size.
const double bodyLineHeight = 1.45;

/// Line height for the masthead and headlines.
const double headlineLineHeight = 1.25;

/// The six text roles, with sizes at a text scale of 1.0.
enum TypeRole {
  masthead(FontFamily.sourceSerif4, 24, 600, headlineLineHeight),
  headline(FontFamily.sourceSerif4, 21, 600, headlineLineHeight),
  layerOne(FontFamily.atkinsonHyperlegibleNext, 18, 400, bodyLineHeight),
  layerTwo(FontFamily.atkinsonHyperlegibleNext, 17, 400, bodyLineHeight),
  label(FontFamily.atkinsonHyperlegibleNext, 15, 600, bodyLineHeight),
  badge(FontFamily.atkinsonHyperlegibleMono, 13.5, 400, bodyLineHeight);

  const TypeRole(this.family, this.size, this.weight, this.lineHeight);

  final FontFamily family;

  /// Size in points at a text scale of 1.0.
  final double size;

  /// CSS-style weight: 400 regular, 600 semibold.
  final int weight;

  /// Line height as a multiple of [size].
  final double lineHeight;

  /// The size in points at [textScale].
  double scaledSize(double textScale) => size * textScale;
}

/// The in-app text comfort scale.
enum ComfortScale {
  standard(1, 'Standard'),
  larger(1.2, 'Larger'),
  largest(1.4, 'Largest');

  const ComfortScale(this.factor, this.label);

  /// Multiplies iOS Dynamic Type.
  final double factor;

  /// The name shown in Comfort settings.
  final String label;

  static ComfortScale? fromStorage(String value) {
    for (final scale in values) {
      if (scale.name == value) return scale;
    }
    return null;
  }
}

/// Which side of the screen the thumb bar favors.
enum ThumbHand {
  right('Right hand'),
  left('Left hand');

  const ThumbHand(this.label);

  final String label;

  static ThumbHand? fromStorage(String value) {
    for (final hand in values) {
      if (hand.name == value) return hand;
    }
    return null;
  }
}

/// Text scaling rules.
abstract final class TextScaling {
  /// The smallest effective text scale.
  static const double minimum = 0.85;

  /// The largest effective text scale. Every screen is tested at this.
  static const double maximum = 3.1;

  /// Above this scale, every row of buttons stacks vertically.
  static const double stackButtonsAbove = 1.5;

  /// iOS Dynamic Type times the comfort scale, clamped to the allowed range.
  static double effective(double dynamicType, ComfortScale comfort) {
    final scale = dynamicType * comfort.factor;
    if (scale.isNaN) return 1;
    return math.min(maximum, math.max(minimum, scale));
  }

  /// Whether rows of buttons stack at [scale].
  static bool stacksButtons(double scale) => scale > stackButtonsAbove;
}

/// Layout and ergonomic tokens, in points.
abstract final class Layout {
  /// Content column width on iPad and in landscape.
  static const double contentMaxWidth = 680;

  /// The top share of the screen that holds the masthead and nothing
  /// tappable.
  static const double quietZoneFraction = 0.25;

  /// Story card actions.
  static const double actionPillMinHeight = 52;

  static const double thumbBarHeight = 72;

  /// Width and height of each thumb bar target.
  static const double thumbTargetMinSize = 56;

  /// Minimum space between adjacent tappable controls.
  static const double minTargetGap = 8;

  /// Maximum height share of a bottom sheet, leaving the top quiet zone clear.
  static const double maxSheetHeightFraction = 0.75;

  /// The smallest screen every layout must fit at [TextScaling.maximum].
  static const double minScreenWidth = 320;
  static const double minScreenHeight = 568;

  /// The spacing scale. Use these values only.
  static const List<double> spacing = [4, 8, 12, 16, 24, 32];

  static const double pillRadius = 12;
  static const double fieldRadius = 12;
  static const double cardRadius = 18;
  static const double sheetRadius = 24;
}
