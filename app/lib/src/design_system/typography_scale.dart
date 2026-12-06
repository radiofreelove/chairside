import 'package:flutter/material.dart';

import 'companion_tokens.dart';

/// Bundled offline typography. Font files ship inside the app bundle and
/// the app never fetches fonts at runtime.
class TypographyScale {
  const TypographyScale._();

  static const String serifFamily = 'SourceSerif4';
  static const String bodyFamily = 'AtkinsonHyperlegibleNext';
  static const String monoFamily = 'AtkinsonHyperlegibleMono';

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
      );

  static TextStyle badge(CompanionTokens t) => TextStyle(
        fontFamily: monoFamily,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.35,
        color: t.sage,
      );

  static TextTheme textTheme(CompanionTokens t) => TextTheme(
        headlineSmall: headline(t),
        bodyLarge: bodyLayerOne(t),
        bodyMedium: bodyLayerTwo(t),
        labelLarge: uiLabel(t),
        labelSmall: badge(t),
      );
}
