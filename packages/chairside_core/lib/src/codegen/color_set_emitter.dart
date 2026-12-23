import 'dart:convert';

import '../design/color.dart';
import '../design/design_tokens.dart';

/// Writes the Xcode color set that the launch screen shows.
///
/// It holds the canvas color of all four looks, so the first page appears on
/// the color that was already there.
String emitLaunchBackground(DesignTokens tokens) {
  final contents = {
    'info': {'author': 'chairside_engine codegen', 'version': 1},
    'colors': [
      for (final palette in PaletteId.values)
        {
          'idiom': 'universal',
          if (palette != PaletteId.daylight)
            'appearances': [
              if (palette.isDark) {'appearance': 'luminosity', 'value': 'dark'},
              if (palette.isHighContrast)
                {'appearance': 'contrast', 'value': 'high'},
            ],
          'color': _color(tokens.palettes[palette]![PaletteColor.canvas]),
        },
    ],
  };
  return '${const JsonEncoder.withIndent('  ').convert(contents)}\n';
}

Map<String, Object> _color(RgbColor color) => {
  'color-space': 'srgb',
  'components': {
    'red': _channel(color.red),
    'green': _channel(color.green),
    'blue': _channel(color.blue),
    'alpha': '1.000',
  },
};

String _channel(int value) =>
    '0x${value.toRadixString(16).padLeft(2, '0').toUpperCase()}';
