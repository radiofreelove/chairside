/// The Editor's look: Chairside's Warm Paper palette and bundled fonts.
///
/// Every font is bundled with the app, so the Editor never asks a font
/// service for anything.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:material_ui/material_ui.dart';

/// Font families from the chairside_fonts package (assets/fonts), named as
/// Flutter names a font that a dependency declares.
const bodyFont = 'packages/chairside_fonts/Atkinson Hyperlegible Next';
const monoFont = 'packages/chairside_fonts/Atkinson Hyperlegible Mono';
const serifFont = 'packages/chairside_fonts/Source Serif 4';

Color colorOf(ChairsideColor color) => Color(color.argb);

/// A warm red for findings and refusals. Not a palette color: the reader
/// app never shows an error state this strong.
const findingRed = Color(0xFF8E2B1F);

ThemeData editorTheme() {
  const palette = Palette.warmPaper;
  final scheme = ColorScheme(
    brightness: Brightness.light,
    primary: colorOf(palette.sage),
    onPrimary: colorOf(palette.card),
    secondary: colorOf(palette.amber),
    onSecondary: colorOf(palette.card),
    error: findingRed,
    onError: colorOf(palette.card),
    surface: colorOf(palette.card),
    onSurface: colorOf(palette.primaryText),
    onSurfaceVariant: colorOf(palette.secondaryText),
    surfaceContainerLowest: colorOf(palette.card),
    surfaceContainerLow: colorOf(palette.card),
    surfaceContainer: colorOf(palette.canvas),
    surfaceContainerHigh: colorOf(palette.well),
    surfaceContainerHighest: colorOf(palette.well),
    outline: colorOf(palette.controlBorder),
    outlineVariant: colorOf(palette.border),
  );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: bodyFont,
    // Atkinson Hyperlegible has no Greek letters or arrows; Source Serif 4
    // has every symbol sources commonly use. Without a fallback here the
    // web engine would fetch fallback fonts from a font service, which the
    // Editor's content security policy refuses.
    fontFamilyFallback: const [serifFont],
    scaffoldBackgroundColor: colorOf(palette.canvas),
    visualDensity: VisualDensity.standard,
  );
  return base.copyWith(
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
    ),
  );
}

/// Text in the serif headline face.
TextStyle headlineStyle(BuildContext context, {double size = 20}) =>
    Theme.of(context).textTheme.titleLarge!.copyWith(
      fontFamily: serifFont,
      fontSize: size,
      fontWeight: FontWeight.w600,
    );

/// Text in the mono face, for ids, dates and scores.
TextStyle monoStyle(BuildContext context, {double? size}) =>
    Theme.of(context).textTheme.bodySmall!
        .copyWith(fontFamily: monoFont, fontSize: size);
