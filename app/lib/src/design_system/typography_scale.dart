import 'package:flutter/material.dart';

import 'companion_tokens.dart';

/// Bundled offline typography. Font files ship inside the app bundle and
/// the app never fetches fonts at runtime.
///
/// Uses a strict 2-font pairing: Source Serif 4 for editorial headlines and
/// Atkinson Hyperlegible Next (with tabular numerals for counts and edition
/// indices) for all body prose and UI controls.
class TypographyScale {
  const TypographyScale._();

  static const String serifFamily = 'SourceSerif4';
  static const String bodyFamily = 'AtkinsonHyperlegibleNext';

  static const List<FontFeature> tabularFigures = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static TextStyle headline(CompanionTokens t) => TextStyle(
        fontFamily: serifFamily,
        fontSize: 21,
        fontWeight: FontWeight.w600,
        height: 1.32,
        color: t.primaryText,
      );

  static TextStyle bodyLayerOne(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 18,
        height: 1.55,
        color: t.primaryText,
      );

  static TextStyle bodyLayerTwo(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 17,
        height: 1.60,
        color: t.primaryText,
      );

  static TextStyle secondary(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 17,
        height: 1.55,
        color: t.secondaryText,
      );

  static TextStyle uiLabel(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.4,
        color: t.primaryText,
        fontFeatures: tabularFigures,
      );

  /// Plain sage metadata line (credibility label, edition index, source line).
  static TextStyle badge(CompanionTokens t) => TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: t.sage,
        fontFeatures: tabularFigures,
      );

  /// Quiet Nod pill label using Atkinson Hyperlegible Next with tabular digits.
  static TextStyle nodLabel(CompanionTokens t, {required bool nodded}) =>
      TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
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
