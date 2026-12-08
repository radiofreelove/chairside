import 'package:material_ui/material_ui.dart';

import 'companion_tokens.dart';
import 'typography_scale.dart';

/// Builds the Material theme for one Chairside palette.
class CompanionTheme {
  const CompanionTheme._();

  static ThemeData build(
    CompanionTokens tokens, {
    TargetPlatform? platform,
  }) {
    final base = tokens.isPaper ? ThemeData.light() : ThemeData.dark();
    final effectivePlatform = platform ?? base.platform;
    final isCupertino = effectivePlatform == TargetPlatform.iOS ||
        effectivePlatform == TargetPlatform.macOS;

    return base.copyWith(
      platform: platform,
      scaffoldBackgroundColor: tokens.canvas,
      colorScheme: base.colorScheme.copyWith(
        surface: tokens.card,
        primary: tokens.sage,
        secondary: tokens.amber,
        onSurface: tokens.primaryText,
        outline: tokens.controlBorder,
        outlineVariant: tokens.border,
      ),
      textTheme: TypographyScale.textTheme(tokens),
      extensions: <ThemeExtension<dynamic>>[tokens],
      // iOS uses quiet opacity press states; Android gets a very soft sage
      // ripple so tap feedback feels native without harsh visual flash.
      splashFactory:
          isCupertino ? NoSplash.splashFactory : InkRipple.splashFactory,
      splashColor: isCupertino
          ? Colors.transparent
          : tokens.sage.withValues(alpha: 0.10),
      highlightColor: Colors.transparent,
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.card,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: tokens.secondaryText.withValues(alpha: 0.45),
        dragHandleSize: const Size(36, 4),
      ),
    );
  }
}
