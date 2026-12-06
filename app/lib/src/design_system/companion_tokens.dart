import 'package:flutter/material.dart';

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
    required this.primaryText,
    required this.secondaryText,
    required this.sage,
    required this.amber,
    required this.presence,
    required this.isPaper,
  });

  final Color canvas;
  final Color card;
  final Color well;
  final Color border;
  final Color primaryText;
  final Color secondaryText;
  final Color sage;
  final Color amber;
  final Color presence;
  final bool isPaper;

  static const CompanionTokens warmDark = CompanionTokens(
    canvas: Color(0xFF1A1715),
    card: Color(0xFF24201D),
    well: Color(0xFF2E2925),
    border: Color(0xFF3A332E),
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
    primaryText: Color(0xFF231F1C),
    secondaryText: Color(0xFF574E46),
    sage: Color(0xFF2D5A3C),
    amber: Color(0xFF8A4F17),
    presence: Color(0xFF3E6B4E),
    isPaper: true,
  );

  @override
  CompanionTokens copyWith({
    Color? canvas,
    Color? card,
    Color? well,
    Color? border,
    Color? primaryText,
    Color? secondaryText,
    Color? sage,
    Color? amber,
    Color? presence,
    bool? isPaper,
  }) {
    return CompanionTokens(
      canvas: canvas ?? this.canvas,
      card: card ?? this.card,
      well: well ?? this.well,
      border: border ?? this.border,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      sage: sage ?? this.sage,
      amber: amber ?? this.amber,
      presence: presence ?? this.presence,
      isPaper: isPaper ?? this.isPaper,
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
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      sage: Color.lerp(sage, other.sage, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      presence: Color.lerp(presence, other.presence, t)!,
      isPaper: t < 0.5 ? isPaper : other.isPaper,
    );
  }
}

extension CompanionContext on BuildContext {
  CompanionTokens get tokens =>
      Theme.of(this).extension<CompanionTokens>() ?? CompanionTokens.warmDark;
}
