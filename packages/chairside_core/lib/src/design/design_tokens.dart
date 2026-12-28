import 'wcag_math.dart';

/// Color tokens for one adaptive Chairside palette.
final class ChairsidePalette {
  /// Creates a palette token set.
  const ChairsidePalette({
    required this.id,
    required this.label,
    required this.isDark,
    required this.isHighContrast,
    required this.canvas,
    required this.card,
    required this.inset,
    required this.dock,
    required this.sheet,
    required this.primaryText,
    required this.secondaryText,
    required this.controlBorder,
    required this.accentPrimary,
    required this.accentSecondary,
    required this.primaryCtaText,
    required this.statusOpen,
    required this.statusWaitlist,
    required this.statusPaused,
    required this.statusVerify,
  });

  /// Parses a palette from its `config/design_tokens.json` map entry.
  factory ChairsidePalette.fromJson(String id, Map<String, Object?> json) {
    final surfaces = json['surfaces']! as Map<String, Object?>;
    return ChairsidePalette(
      id: id,
      label: json['label']! as String,
      isDark: json['is_dark']! as bool,
      isHighContrast: json['is_high_contrast']! as bool,
      canvas: surfaces['canvas']! as String,
      card: surfaces['card']! as String,
      inset: surfaces['inset']! as String,
      dock: surfaces['dock']! as String,
      sheet: surfaces['sheet']! as String,
      primaryText: json['primary_text']! as String,
      secondaryText: json['secondary_text']! as String,
      controlBorder: json['control_border']! as String,
      accentPrimary: json['accent_primary']! as String,
      accentSecondary: json['accent_secondary']! as String,
      primaryCtaText: json['primary_cta_text']! as String,
      statusOpen: json['status_open']! as String,
      statusWaitlist: json['status_waitlist']! as String,
      statusPaused: json['status_paused']! as String,
      statusVerify: json['status_verify']! as String,
    );
  }

  /// Palette identifier (`daylight`, `evening`, etc.).
  final String id;

  /// Human-readable palette label.
  final String label;

  /// Whether this palette uses dark surfaces.
  final bool isDark;

  /// Whether this palette targets high-contrast accessibility mode.
  final bool isHighContrast;

  /// Page canvas background hex.
  final String canvas;

  /// Primary card surface hex.
  final String card;

  /// Inset callout surface hex.
  final String inset;

  /// Bottom dock surface hex.
  final String dock;

  /// Modal sheet surface hex.
  final String sheet;

  /// Primary ink hex.
  final String primaryText;

  /// Secondary ink hex.
  final String secondaryText;

  /// Non-text control border hex.
  final String controlBorder;

  /// Primary warm accent hex.
  final String accentPrimary;

  /// Secondary forest or sage accent hex.
  final String accentSecondary;

  /// Primary CTA text color drawn over [accentPrimary].
  final String primaryCtaText;

  /// Open lifeline status color hex.
  final String statusOpen;

  /// Waitlist or seasonal lifeline status color hex.
  final String statusWaitlist;

  /// Paused lifeline status color hex.
  final String statusPaused;

  /// Verify-on-site lifeline status color hex.
  final String statusVerify;

  /// Map of all named surface hex strings.
  Map<String, String> get surfaces => {
    'canvas': canvas,
    'card': card,
    'inset': inset,
    'dock': dock,
    'sheet': sheet,
  };

  /// Verifies all WCAG 2.2 contrast, pure-white/black, and blue-ceiling rules.
  PaletteAuditResult audit() {
    final violations = <String>[];
    final secondaryFloor = isHighContrast ? 7.0 : 6.0;
    for (final entry in surfaces.entries) {
      if (!isNotPureWhiteOrBlack(entry.value)) {
        violations.add('$id.${entry.key} must not be pure white or black.');
      }
      if (!obeysAntiHospitalBlue(entry.value)) {
        violations.add('$id.${entry.key} exceeds anti-hospital-blue ceiling.');
      }
      final pt = contrastRatio(primaryText, entry.value);
      if (pt < 7.0) {
        violations.add(
          '$id primary_text on ${entry.key} is ${pt.toStringAsFixed(2)} (< 7.0).',
        );
      }
      final st = contrastRatio(secondaryText, entry.value);
      if (st < secondaryFloor) {
        violations.add(
          '$id secondary_text on ${entry.key} is ${st.toStringAsFixed(2)} (< $secondaryFloor).',
        );
      }
      final cb = contrastRatio(controlBorder, entry.value);
      if (cb < 3.0) {
        violations.add(
          '$id control_border on ${entry.key} is ${cb.toStringAsFixed(2)} (< 3.0).',
        );
      }
      final accents = {
        'accent_primary': accentPrimary,
        'accent_secondary': accentSecondary,
        'status_open': statusOpen,
        'status_waitlist': statusWaitlist,
        'status_paused': statusPaused,
        'status_verify': statusVerify,
      };
      for (final accent in accents.entries) {
        final ratio = contrastRatio(accent.value, entry.value);
        if (ratio < 4.5) {
          violations.add(
            '$id ${accent.key} on ${entry.key} is ${ratio.toStringAsFixed(2)} (< 4.5).',
          );
        }
      }
    }
    final ctaRatio = contrastRatio(primaryCtaText, accentPrimary);
    if (ctaRatio < 7.0) {
      violations.add(
        '$id primary_cta_text on accent_primary is ${ctaRatio.toStringAsFixed(2)} (< 7.0).',
      );
    }
    return PaletteAuditResult(paletteId: id, violations: violations);
  }
}

/// Complete typed representation of `config/design_tokens.json`.
final class DesignTokens {
  /// Creates a design tokens bundle.
  const DesignTokens({
    required this.version,
    required this.displayFamily,
    required this.bodyFamily,
    required this.monoFamily,
    required this.displayTitleCapDp,
    required this.textScaleMin,
    required this.textScaleMax,
    required this.pillMinHeightDp,
    required this.dockTabMinDp,
    required this.utilityButtonMinDp,
    required this.controlGapMinDp,
    required this.readingColumnMaxDp,
    required this.ipadSplitBreakpointDp,
    required this.palettes,
  });

  /// Parses design tokens from decoded JSON.
  factory DesignTokens.fromJson(Map<String, Object?> json) {
    final type = json['typography']! as Map<String, Object?>;
    final layout = json['layout']! as Map<String, Object?>;
    final rawPalettes = json['palettes']! as Map<String, Object?>;
    final palettes = <String, ChairsidePalette>{};
    for (final entry in rawPalettes.entries) {
      palettes[entry.key] = ChairsidePalette.fromJson(
        entry.key,
        entry.value! as Map<String, Object?>,
      );
    }
    return DesignTokens(
      version: json['version']! as String,
      displayFamily: type['display_family']! as String,
      bodyFamily: type['body_family']! as String,
      monoFamily: type['mono_family']! as String,
      displayTitleCapDp: (type['display_title_cap_dp']! as num).toDouble(),
      textScaleMin: (type['text_scale_min']! as num).toDouble(),
      textScaleMax: (type['text_scale_max']! as num).toDouble(),
      pillMinHeightDp: (layout['pill_min_height_dp']! as num).toDouble(),
      dockTabMinDp: (layout['dock_tab_min_dp']! as num).toDouble(),
      utilityButtonMinDp: (layout['utility_button_min_dp']! as num).toDouble(),
      controlGapMinDp: (layout['control_gap_min_dp']! as num).toDouble(),
      readingColumnMaxDp: (layout['reading_column_max_dp']! as num).toDouble(),
      ipadSplitBreakpointDp: (layout['ipad_split_breakpoint_dp']! as num)
          .toDouble(),
      palettes: palettes,
    );
  }

  /// Schema version string.
  final String version;

  /// Display serif family name.
  final String displayFamily;

  /// Body sans-serif family name.
  final String bodyFamily;

  /// Tabular monospace family name.
  final String monoFamily;

  /// Maximum display title font size in dp.
  final double displayTitleCapDp;

  /// Minimum clamped text scale factor.
  final double textScaleMin;

  /// Maximum clamped text scale factor.
  final double textScaleMax;

  /// Minimum primary pill height in dp.
  final double pillMinHeightDp;

  /// Minimum bottom dock tab size in dp.
  final double dockTabMinDp;

  /// Minimum top utility icon/button size in dp.
  final double utilityButtonMinDp;

  /// Minimum gap between adjacent controls in dp.
  final double controlGapMinDp;

  /// Maximum reading column width in dp.
  final double readingColumnMaxDp;

  /// Width threshold in dp for iPad two-pane Split View.
  final double ipadSplitBreakpointDp;

  /// Named adaptive palettes keyed by ID.
  final Map<String, ChairsidePalette> palettes;

  /// Clamps a combined OS + comfort text scale factor into `[min, max]`.
  double clampTextScale(double systemScale, double comfortScale) {
    final combined = systemScale * comfortScale;
    if (combined < textScaleMin) return textScaleMin;
    if (combined > textScaleMax) return textScaleMax;
    return combined;
  }
}
