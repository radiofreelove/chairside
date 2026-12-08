import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoThemeData;
import 'package:material_ui/material_ui.dart';

import 'companion_tokens.dart';
import 'typography_scale.dart';

/// Builds the Material theme for one Chairside palette.
class CompanionTheme {
  const CompanionTheme._();

  static ThemeData forContext(
    BuildContext context, {
    required bool paperMode,
    TargetPlatform? platform,
  }) {
    final tokens = CompanionTokens.resolve(
      paperMode: paperMode,
      highContrast: MediaQuery.highContrastOf(context),
    );
    return build(tokens, platform: platform);
  }

  /// Focus-visible border resolver (`2.5dp` warm amber when focused, `restingColor`
  /// otherwise) providing >= 3.0:1 keyboard/switch focus visibility.
  static WidgetStateProperty<BorderSide> focusAwareSide(
    CompanionTokens tokens,
    Color restingColor, {
    double restingWidth = 1.0,
  }) {
    return WidgetStateProperty.resolveWith<BorderSide>(
      (Set<WidgetState> states) {
        if (states.contains(WidgetState.focused)) {
          return BorderSide(color: tokens.amber, width: 2.5);
        }
        return BorderSide(color: restingColor, width: restingWidth);
      },
    );
  }

  static WidgetStateProperty<Color?> _buttonOverlay(CompanionTokens tokens) {
    return WidgetStateProperty.resolveWith<Color?>(
      (Set<WidgetState> states) {
        if (states.contains(WidgetState.focused)) {
          return tokens.amber.withValues(alpha: 0.22);
        }
        if (states.contains(WidgetState.hovered)) {
          return tokens.sage.withValues(alpha: 0.08);
        }
        if (states.contains(WidgetState.pressed)) {
          return tokens.sage.withValues(alpha: 0.12);
        }
        return null;
      },
    );
  }

  static ThemeData build(
    CompanionTokens tokens, {
    TargetPlatform? platform,
  }) {
    final base = tokens.isPaper ? ThemeData.light() : ThemeData.dark();
    final effectivePlatform = platform ?? base.platform;
    final isCupertino = effectivePlatform == TargetPlatform.iOS ||
        effectivePlatform == TargetPlatform.macOS;
    final overlayColor = _buttonOverlay(tokens);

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
      focusColor: tokens.amber.withValues(alpha: 0.22),
      hoverColor: tokens.sage.withValues(alpha: 0.08),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tokens.amber,
        selectionColor: tokens.amber.withValues(alpha: 0.25),
        selectionHandleColor: tokens.amber,
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: tokens.isPaper ? Brightness.light : Brightness.dark,
        primaryColor: tokens.sage,
        primaryContrastingColor: tokens.card,
        scaffoldBackgroundColor: tokens.canvas,
        barBackgroundColor: tokens.card,
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayColor,
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (Set<WidgetState> states) => states.contains(WidgetState.focused)
                ? BorderSide(color: tokens.amber, width: 2.5)
                : BorderSide.none,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayColor,
          side: focusAwareSide(tokens, tokens.controlBorder),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayColor,
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (Set<WidgetState> states) => states.contains(WidgetState.focused)
                ? BorderSide(color: tokens.amber, width: 2.5)
                : BorderSide.none,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          overlayColor: overlayColor,
          side: WidgetStateProperty.resolveWith<BorderSide>(
            (Set<WidgetState> states) => states.contains(WidgetState.focused)
                ? BorderSide(color: tokens.amber, width: 2.5)
                : BorderSide.none,
          ),
        ),
      ),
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
        dragHandleColor: tokens.controlBorder,
        dragHandleSize: const Size(36, 4),
      ),
    );
  }
}
