import 'dart:math' as math;

import 'package:meta/meta.dart';

/// How far blue may rise above the larger of red and green on a surface.
///
/// Surfaces bluer than this start to look like a hospital.
const blueCeilingAllowance = 0.08;

/// One opaque color with 8 bits per channel.
@immutable
final class RgbColor {
  /// Creates a color from channels between 0 and 255.
  const RgbColor(this.red, this.green, this.blue);

  /// Reads a color written as `#RRGGBB` with uppercase digits.
  ///
  /// Throws a [FormatException] for any other form, so that one color has one
  /// spelling in the token file and in everything generated from it.
  factory RgbColor.parse(String hex) {
    if (!_hexColor.hasMatch(hex)) {
      throw FormatException('Expected a color such as #2F2131', hex);
    }
    final value = int.parse(hex.substring(1), radix: 16);
    return RgbColor(value >> 16, (value >> 8) & 0xFF, value & 0xFF);
  }

  static final _hexColor = RegExp(r'^#[0-9A-F]{6}$');

  /// The red channel, from 0 to 255.
  final int red;

  /// The green channel, from 0 to 255.
  final int green;

  /// The blue channel, from 0 to 255.
  final int blue;

  /// The color as a 24-bit number, such as `0x2F2131`.
  int get value => red << 16 | green << 8 | blue;

  /// The color written as `#RRGGBB`.
  String get hex => '#${value.toRadixString(16).toUpperCase().padLeft(6, '0')}';

  @override
  bool operator ==(Object other) => other is RgbColor && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => hex;
}

/// The relative luminance that WCAG 2.2 defines, from 0 (black) to 1 (white).
double relativeLuminance(RgbColor color) =>
    0.2126 * _linear(color.red) +
    0.7152 * _linear(color.green) +
    0.0722 * _linear(color.blue);

double _linear(int channel) {
  final value = channel / 255;
  return value <= 0.04045
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
}

/// The WCAG 2.2 contrast ratio between two colors, from 1 to 21.
double contrastRatio(RgbColor first, RgbColor second) {
  final a = relativeLuminance(first);
  final b = relativeLuminance(second);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// Whether [surface] stays clear of hospital blue.
bool passesBlueCeiling(RgbColor surface) =>
    surface.blue / 255 <=
    math.max(surface.red, surface.green) / 255 + blueCeilingAllowance;

/// Whether [color] is pure black or pure white.
///
/// Both cause glare and halos for tired or migraine-prone eyes.
bool isPureExtreme(RgbColor color) =>
    color.value == 0x000000 || color.value == 0xFFFFFF;

/// The color seen when [over] covers [under] at [opacity] from 0 to 1.
RgbColor blendColors(RgbColor over, RgbColor under, double opacity) {
  int mix(int top, int bottom) =>
      (top * opacity + bottom * (1 - opacity)).round();
  return RgbColor(
    mix(over.red, under.red),
    mix(over.green, under.green),
    mix(over.blue, under.blue),
  );
}
