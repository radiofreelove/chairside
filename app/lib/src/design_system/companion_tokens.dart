import 'package:material_ui/material_ui.dart';

/// Chairside color tokens as a ThemeExtension.
///
/// Warm Dark is the default. Warm Paper is the light alternative.
/// Pure white and sterile hospital blue never appear in either palette.
@immutable
class CompanionTokens extends ThemeExtension<CompanionTokens> {
  const CompanionTokens({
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
    required this.isPaper,
    this.isHighContrast = false,
  });

  final Color canvas;
  final Color card;
  final Color well;
  final Color border;

  /// Interactive control outline achieving >= 3.0:1 contrast against canvas,
  /// card, and well surfaces (WCAG 1.4.11 Non-text Contrast).
  final Color controlBorder;
  final Color primaryText;
  final Color secondaryText;
  final Color sage;
  final Color amber;
  final Color presence;
  final bool isPaper;
  final bool isHighContrast;

  static const CompanionTokens warmDark = CompanionTokens(
    canvas: Color(0xFF1A1715),
    card: Color(0xFF24201D),
    well: Color(0xFF2E2925),
    border: Color(0xFF3A332E),
    controlBorder: Color(0xFF857B71),
    primaryText: Color(0xFFEDE6DC),
    secondaryText: Color(0xFFB8AFA3),
    sage: Color(0xFF8FB996),
    amber: Color(0xFFDFA86A),
    presence: Color(0xFFA3BFA8),
    isPaper: false,
  );

  static const CompanionTokens warmPaper = CompanionTokens(
    canvas: Color(0xFFEFE8DC),
    card: Color(0xFFF8F3EB),
    well: Color(0xFFE6DEC9),
    border: Color(0xFFD5CBB8),
    controlBorder: Color(0xFF786E62),
    primaryText: Color(0xFF231F1C),
    secondaryText: Color(0xFF574E46),
    sage: Color(0xFF2D5A3C),
    amber: Color(0xFF8A4F17),
    presence: Color(0xFF3E6B4E),
    isPaper: true,
  );

  static const CompanionTokens warmDarkHighContrast = CompanionTokens(
    canvas: Color(0xFF1A1715),
    card: Color(0xFF24201D),
    well: Color(0xFF2E2925),
    border: Color(0xFF7D7369),
    controlBorder: Color(0xFFA69C91),
    primaryText: Color(0xFFF7F2EA),
    secondaryText: Color(0xFFD4CBC0),
    sage: Color(0xFFA6D4AD),
    amber: Color(0xFFF0BD7E),
    presence: Color(0xFFB5D4BA),
    isPaper: false,
    isHighContrast: true,
  );

  static const CompanionTokens warmPaperHighContrast = CompanionTokens(
    canvas: Color(0xFFEFE8DC),
    card: Color(0xFFF8F3EB),
    well: Color(0xFFE6DEC9),
    border: Color(0xFF82776B),
    controlBorder: Color(0xFF595046),
    primaryText: Color(0xFF171412),
    secondaryText: Color(0xFF403932),
    sage: Color(0xFF1C472A),
    amber: Color(0xFF66370A),
    presence: Color(0xFF244C32),
    isPaper: true,
    isHighContrast: true,
  );

  static CompanionTokens resolve({
    required bool paperMode,
    bool highContrast = false,
  }) {
    if (paperMode) {
      return highContrast ? warmPaperHighContrast : warmPaper;
    }
    return highContrast ? warmDarkHighContrast : warmDark;
  }

  @override
  CompanionTokens copyWith({
    Color? canvas,
    Color? card,
    Color? well,
    Color? border,
    Color? controlBorder,
    Color? primaryText,
    Color? secondaryText,
    Color? sage,
    Color? amber,
    Color? presence,
    bool? isPaper,
    bool? isHighContrast,
  }) {
    return CompanionTokens(
      canvas: canvas ?? this.canvas,
      card: card ?? this.card,
      well: well ?? this.well,
      border: border ?? this.border,
      controlBorder: controlBorder ?? this.controlBorder,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      sage: sage ?? this.sage,
      amber: amber ?? this.amber,
      presence: presence ?? this.presence,
      isPaper: isPaper ?? this.isPaper,
      isHighContrast: isHighContrast ?? this.isHighContrast,
    );
  }

  @override
  CompanionTokens lerp(CompanionTokens? other, double t) {
    if (other == null) return this;
    return CompanionTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      well: Color.lerp(well, other.well, t)!,
      border: Color.lerp(border, other.border, t)!,
      controlBorder: Color.lerp(controlBorder, other.controlBorder, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      sage: Color.lerp(sage, other.sage, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      presence: Color.lerp(presence, other.presence, t)!,
      isPaper: t < 0.5 ? isPaper : other.isPaper,
      isHighContrast: t < 0.5 ? isHighContrast : other.isHighContrast,
    );
  }
}

extension CompanionContext on BuildContext {
  CompanionTokens get tokens =>
      Theme.of(this).extension<CompanionTokens>() ??
      CompanionTokens.resolve(
        paperMode: false,
        highContrast: MediaQuery.maybeHighContrastOf(this) ?? false,
      );
}
