import 'dart:math' as math;

import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

/// The measured values in docs/design-system.md, to two decimals:
/// lowest primary text contrast, secondary text on canvas, lowest control
/// border contrast.
const _measured = {
  PaletteId.warmDark: (11.61, 8.24, 3.47),
  PaletteId.warmPaper: (12.19, 6.68, 3.72),
  PaletteId.warmDarkHighContrast: (12.91, 11.13, 5.33),
  PaletteId.warmPaperHighContrast: (13.67, 9.33, 5.88),
};

double _lowest(ChairsideColor color, Iterable<ChairsideColor> surfaces) =>
    surfaces.map(color.contrastWith).reduce(math.min);

String _two(double value) => value.toStringAsFixed(2);

Palette _with(
  Palette p, {
  ChairsideColor? primaryText,
  ChairsideColor? presence,
  ChairsideColor? secondaryText,
  ChairsideColor? controlBorder,
  ChairsideColor? amber,
  ChairsideColor? border,
}) => Palette(
  id: p.id,
  canvas: p.canvas,
  card: p.card,
  well: p.well,
  border: border ?? p.border,
  controlBorder: controlBorder ?? p.controlBorder,
  primaryText: primaryText ?? p.primaryText,
  secondaryText: secondaryText ?? p.secondaryText,
  sage: p.sage,
  amber: amber ?? p.amber,
  presence: presence ?? p.presence,
);

void main() {
  group('every palette', () {
    for (final palette in Palette.all) {
      final name = palette.id.label;

      test('$name passes every palette rule', () {
        expect(PaletteRules.violations(palette), isEmpty);
      });

      test('$name matches the measured values in the design system', () {
        final (primary, secondary, control) = _measured[palette.id]!;
        final surfaces = palette.surfaces.values;
        expect(_two(_lowest(palette.primaryText, surfaces)), _two(primary));
        expect(
          _two(palette.secondaryText.contrastWith(palette.canvas)),
          _two(secondary),
        );
        expect(_two(_lowest(palette.controlBorder, surfaces)), _two(control));
      });

      test('$name has no color with blue above red and green', () {
        for (final color in palette.tokens.values) {
          expect(color.blueExcess, lessThanOrEqualTo(0), reason: color.hex);
        }
      });

      test('$name meets AAA contrast for card text on sage fill', () {
        expect(
          palette.card.contrastWith(palette.sage),
          greaterThanOrEqualTo(7.2),
        );
      });
    }

    test('the lowest accent contrast is presence on Warm Paper well', () {
      var lowest = double.infinity;
      String? where;
      for (final palette in Palette.all) {
        for (final (token, color) in [
          ('sage', palette.sage),
          ('amber', palette.amber),
          ('presence', palette.presence),
        ]) {
          for (final MapEntry(key: surface, value: background)
              in palette.surfaces.entries) {
            final ratio = color.contrastWith(background);
            if (ratio < lowest) {
              lowest = ratio;
              where = '${palette.id.label} $token on $surface';
            }
          }
        }
      }
      expect(_two(lowest), '4.58');
      expect(where, 'Warm Paper presence on well');
    });

    test('Palette.all lists each palette once, in PaletteId order', () {
      expect([for (final p in Palette.all) p.id], PaletteId.values);
      for (final id in PaletteId.values) {
        expect(id.palette.id, id);
      }
    });
  });

  group('the rules catch', () {
    const dark = Palette.warmDark;
    const paper = Palette.warmPaper;

    test('pure white', () {
      final palette = _with(dark, primaryText: const ChairsideColor(0xFFFFFF));
      expect(PaletteRules.violations(palette), ['primaryText is pure white']);
    });

    test('a color past the blue ceiling', () {
      // Blue is 0x40 (0.25) above green, far past 0.08.
      final palette = _with(dark, border: const ChairsideColor(0x202060));
      expect(PaletteRules.violations(palette), [
        'border #202060 is past the blue ceiling',
      ]);
    });

    test('blue exactly at the ceiling passes', () {
      // 0x14 is 20, and 20 / 255 is just under 0.08.
      const color = ChairsideColor(0x3A3A4E);
      expect(color.blueExcess, lessThanOrEqualTo(PaletteRules.blueCeiling));
      expect(PaletteRules.violations(_with(dark, border: color)), isEmpty);
    });

    test('low primary text contrast', () {
      final problems = PaletteRules.violations(
        _with(paper, primaryText: const ChairsideColor(0x6A625A)),
      );
      expect(problems, isNotEmpty);
      expect(problems, everyElement(startsWith('primaryText on ')));
    });

    test('low secondary text contrast on canvas', () {
      final problems = PaletteRules.violations(
        _with(paper, secondaryText: const ChairsideColor(0x6A625A)),
      );
      expect(problems, hasLength(1));
      expect(problems.single, startsWith('secondaryText on canvas'));
    });

    test('a control border below 3:1', () {
      final problems = PaletteRules.violations(
        _with(dark, controlBorder: dark.border),
      );
      expect(problems, isNotEmpty);
      expect(problems, everyElement(startsWith('controlBorder on ')));
    });

    test('an accent below 4.5:1', () {
      final problems = PaletteRules.violations(
        _with(paper, amber: const ChairsideColor(0xB07A3F)),
      );
      expect(problems, isNotEmpty);
      expect(problems, everyElement(startsWith('amber on ')));
    });

    test('a decorative border at low contrast is allowed', () {
      expect(dark.border.contrastWith(dark.card), lessThan(3));
      expect(PaletteRules.violations(dark), isEmpty);
    });
  });

  group('ChairsideColor', () {
    const black = ChairsideColor(0x000000);
    const white = ChairsideColor(0xFFFFFF);

    test('computes WCAG luminance and contrast', () {
      expect(black.relativeLuminance, 0);
      expect(white.relativeLuminance, closeTo(1, 1e-9));
      expect(black.contrastWith(white), closeTo(21, 1e-9));
      expect(white.contrastWith(black), closeTo(21, 1e-9));
      expect(white.contrastWith(white), 1);
    });

    test('reads and writes hex', () {
      expect(
        ChairsideColor.tryParse('#1a1715'),
        const ChairsideColor(0x1A1715),
      );
      expect(const ChairsideColor(0x1A1715).hex, '#1A1715');
      expect(const ChairsideColor(0x00000A).hex, '#00000A');
      expect(ChairsideColor.tryParse('1A1715'), isNull);
      expect(ChairsideColor.tryParse('#1A17'), isNull);
      expect(ChairsideColor.tryParse('#1A171G'), isNull);
    });

    test('gives channels and an opaque ARGB value', () {
      const color = ChairsideColor(0x8FB996);
      expect((color.red, color.green, color.blue), (0x8F, 0xB9, 0x96));
      expect(color.argb, 0xFF8FB996);
    });
  });

  group('PaletteId.resolve', () {
    test('follows the reader choice and iOS Increase Contrast', () {
      expect(
        PaletteId.resolve(PaletteBase.warmDark, increaseContrast: false),
        PaletteId.warmDark,
      );
      expect(
        PaletteId.resolve(PaletteBase.warmDark, increaseContrast: true),
        PaletteId.warmDarkHighContrast,
      );
      expect(
        PaletteId.resolve(PaletteBase.warmPaper, increaseContrast: false),
        PaletteId.warmPaper,
      );
      expect(
        PaletteId.resolve(PaletteBase.warmPaper, increaseContrast: true),
        PaletteId.warmPaperHighContrast,
      );
    });

    test('marks the dark palettes', () {
      expect(
        [for (final id in PaletteId.values) id.isDark],
        [true, false, true, false],
      );
    });

    test('base palettes have reader labels and storage values', () {
      expect(
        [for (final b in PaletteBase.values) b.label],
        ['Warm Dark', 'Warm Paper'],
      );
      for (final base in PaletteBase.values) {
        expect(PaletteBase.fromStorage(base.storageValue), base);
      }
      expect(PaletteBase.fromStorage('blue'), isNull);
    });
  });
}
