import '../design/color.dart';
import '../design/design_tokens.dart';
import '../enums/evidence_labels.dart';
import '../enums/wire_enums.dart';
import 'number_text.dart';

/// Every palette color with its measured light, the contrast of every pair of
/// text and surface, and how text grows.
Map<String, Object?> designVectors(DesignTokens tokens) {
  final colors = {
    for (final palette in tokens.palettes.values)
      for (final role in PaletteColor.values) palette[role].hex,
    // Blue surfaces, which the ceiling refuses, and the ends of the scale.
    '#D6E4F5',
    '#0B1F3A',
    '#010101',
    '#FEFEFE',
  };
  return {
    'about': generatedNotice,
    'palettes': {
      for (final palette in tokens.palettes.values)
        palette.id.wire: {
          for (final role in PaletteColor.values) role.name: palette[role].hex,
        },
    },
    'luminance': [
      for (final color in colors.map(RgbColor.parse))
        {
          'color': color.hex,
          'luminance': relativeLuminance(color),
          'passes_blue_ceiling': passesBlueCeiling(color),
        },
    ],
    'contrast': [
      for (final palette in tokens.palettes.values)
        for (final (over, under, least) in _pairs(palette.id))
          {
            'palette': palette.id.wire,
            'over_role': over.name,
            'under_role': under.name,
            'over': palette[over].hex,
            'under': palette[under].hex,
            'ratio': contrastRatio(palette[over], palette[under]),
            'least': least,
          },
    ],
    'text_scale': [
      for (final device in const [0.8, 1.0, 1.3, 1.6, 2.3, 3.2])
        for (final comfort in ComfortSize.values)
          for (final width in const [320.0, 393.0])
            _textScale(tokens, device, comfort, width),
    ],
    'certainty': [
      for (final stage in EvidenceStage.values)
        for (final pathway in ApprovalPathway.values)
          if (evidenceCertainty(stage, pathway: pathway) case final certainty)
            {
              'stage': stage.wire,
              'pathway': pathway.wire,
              'steps': certainty.steps,
              'label': certainty.label,
            },
    ],
  };
}

/// The pairs of the accessibility contract, with the least ratio for each.
List<(PaletteColor, PaletteColor, num)> _pairs(PaletteId id) => [
  for (final surface in const [
    PaletteColor.canvas,
    PaletteColor.card,
    PaletteColor.inset,
  ]) ...[
    (PaletteColor.primaryText, surface, 7),
    (PaletteColor.controlBorder, surface, 3),
  ],
  for (final surface in const [PaletteColor.canvas, PaletteColor.card])
    (PaletteColor.secondaryText, surface, id.isHighContrast ? 7 : 6),
  for (final surface in const [PaletteColor.card, PaletteColor.inset])
    for (final accent in const [
      PaletteColor.accentPositive,
      PaletteColor.accentAttention,
      PaletteColor.accentInfo,
    ])
      (accent, surface, 4.5),
  (PaletteColor.primaryLabel, PaletteColor.primaryFill, 7),
];

Map<String, Object?> _textScale(
  DesignTokens tokens,
  double device,
  ComfortSize comfort,
  double width,
) {
  final scale = tokens.textScale.effective(device, comfort);
  return {
    'device': device,
    'comfort': comfort.wire,
    'width': width,
    'expected': scale,
    'stacks_rows': tokens.textScale.stacksRows(scale: scale, width: width),
    'dock': tokens.dock
        .layoutFor(width: width, scale: scale, target: tokens.target)
        .name,
    'gutter': tokens.layout.gutterFor(width),
  };
}
