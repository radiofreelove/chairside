import 'dart:math' as math;

/// Result of verifying a color palette against WCAG 2.2 and surface rules.
final class PaletteAuditResult {
  /// Creates a palette audit result.
  const PaletteAuditResult({required this.paletteId, required this.violations});

  /// Identifier of the checked palette.
  final String paletteId;

  /// List of human-readable contrast or surface violations.
  final List<String> violations;

  /// Whether the palette satisfied every invariant.
  bool get passed => violations.isEmpty;
}

/// Parses a `#RRGGBB` hex string into normalized `(r, g, b)` channels.
({double r, double g, double b}) parseHexRgb(String hex) {
  final clean = hex.startsWith('#') ? hex.substring(1) : hex;
  if (clean.length != 6) {
    throw FormatException('Expected 6-digit hex color, got "$hex".');
  }
  final r = int.parse(clean.substring(0, 2), radix: 16) / 255.0;
  final g = int.parse(clean.substring(2, 4), radix: 16) / 255.0;
  final b = int.parse(clean.substring(4, 6), radix: 16) / 255.0;
  return (r: r, g: g, b: b);
}

double _linearizeChannel(double c) {
  return c <= 0.04045
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// Computes WCAG 2.2 relative luminance for a `#RRGGBB` color string.
double relativeLuminance(String hex) {
  final rgb = parseHexRgb(hex);
  return 0.2126 * _linearizeChannel(rgb.r) +
      0.7152 * _linearizeChannel(rgb.g) +
      0.0722 * _linearizeChannel(rgb.b);
}

/// Computes WCAG 2.2 contrast ratio between two `#RRGGBB` color strings.
double contrastRatio(String foregroundHex, String backgroundHex) {
  final l1 = relativeLuminance(foregroundHex);
  final l2 = relativeLuminance(backgroundHex);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

/// Returns how far the blue channel exceeds `max(red, green)` in sRGB `[0..1]`.
double blueExcess(String hex) {
  final rgb = parseHexRgb(hex);
  return rgb.b - math.max(rgb.r, rgb.g);
}

/// Checks whether a surface color obeys the anti-hospital-blue ceiling.
bool obeysAntiHospitalBlue(String hex, {double maxExcess = 0.08}) {
  return blueExcess(hex) <= maxExcess + 1e-9;
}

/// Verifies that [hex] is neither pure `#FFFFFF` nor pure `#000000`.
bool isNotPureWhiteOrBlack(String hex) {
  final upper = hex.toUpperCase();
  return upper != '#FFFFFF' && upper != '#000000';
}
