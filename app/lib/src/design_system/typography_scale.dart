import 'package:material_ui/material_ui.dart';

import 'companion_tokens.dart';

/// Bundled offline typography. Font files ship inside the app bundle and
/// the app never fetches fonts at runtime.
///
/// Uses a 3-font pairing: Source Serif 4 for editorial headlines,
/// Atkinson Hyperlegible Next for body prose and UI controls, and
/// Atkinson Hyperlegible Mono for story date/metadata badges and indices.
class TypographyScale {
  const TypographyScale._();

  static const String serifFamily = 'SourceSerif4';
  static const String bodyFamily = 'AtkinsonHyperlegibleNext';
  static const String monoFamily = 'AtkinsonHyperlegibleMono';

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static List<FontVariation> weightVariation(FontWeight weight) =>
      <FontVariation>[FontVariation('wght', weight.value.toDouble())];

  static TextStyle headline(CompanionTokens t) => TextStyle(
        fontFamily: serifFamily,
        fontSize: 21,
        fontWeight: FontWeight.w600,
        fontVariations: weightVariation(FontWeight.w600),
        height: 1.32,
        color: t.primaryText,
      );

  static TextStyle bodyLayerOne(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 18,
        fontWeight: FontWeight.w400,
        fontVariations: weightVariation(FontWeight.w400),
        height: 1.55,
        color: t.primaryText,
      );

  static TextStyle bodyLayerTwo(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 17,
        fontWeight: FontWeight.w400,
        fontVariations: weightVariation(FontWeight.w400),
        height: 1.60,
        color: t.primaryText,
      );

  static TextStyle secondary(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 17,
        fontWeight: FontWeight.w400,
        fontVariations: weightVariation(FontWeight.w400),
        height: 1.55,
        color: t.secondaryText,
      );

  static TextStyle uiLabel(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        fontVariations: weightVariation(FontWeight.w600),
        height: 1.4,
        color: t.primaryText,
        fontFeatures: tabularFigures,
      );

  /// Monospace sage metadata line (credibility label, jurisdiction, date, index).
  static TextStyle badge(CompanionTokens t) => TextStyle(
        fontFamily: monoFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        fontVariations: weightVariation(FontWeight.w500),
        height: 1.35,
        color: t.sage,
        fontFeatures: tabularFigures,
      );

  /// Quiet Nod / Save pill label using Atkinson Hyperlegible Next.
  static TextStyle nodLabel(CompanionTokens t, {required bool nodded}) =>
      TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        fontVariations: weightVariation(FontWeight.w600),
        height: 1.35,
        color: nodded ? t.amber : t.sage,
        fontFeatures: tabularFigures,
      );

  static TextTheme textTheme(CompanionTokens t) => TextTheme(
        headlineSmall: headline(t),
        bodyLarge: bodyLayerOne(t),
        bodyMedium: bodyLayerTwo(t),
        labelLarge: uiLabel(t),
        labelSmall: badge(t),
      );
}
