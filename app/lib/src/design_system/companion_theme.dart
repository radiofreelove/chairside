import 'package:flutter/material.dart';

import 'companion_tokens.dart';
import 'typography_scale.dart';

/// Builds the Material theme for one Chairside palette.
class CompanionTheme {
  const CompanionTheme._();

  static ThemeData build(CompanionTokens tokens) {
    final base = tokens.isPaper ? ThemeData.light() : ThemeData.dark();
    return base.copyWith(
      scaffoldBackgroundColor: tokens.canvas,
      colorScheme: base.colorScheme.copyWith(
        surface: tokens.card,
        primary: tokens.sage,
        secondary: tokens.amber,
        onSurface: tokens.primaryText,
      ),
      textTheme: TypographyScale.textTheme(tokens),
      extensions: <ThemeExtension<dynamic>>[tokens],
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );
  }
}
