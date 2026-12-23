import '../design/color.dart';
import '../design/design_tokens.dart';
import '../design/pane_drawings.dart';
import '../enums/evidence_labels.dart';
import '../enums/wire_enums.dart';
import 'number_text.dart';

/// Every palette color with its measured light, the contrast of every pair of
/// text and surface, how text grows, and the corners of the small drawings.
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
    'stacked_comparisons': [
      for (final (scale, width, value, room) in const [
        (1.0, 393.0, 179.0, 353.0),
        (1.0, 393.0, 180.0, 353.0),
        (1.4, 393.0, 114.0, 353.0),
        (1.4, 393.0, 115.0, 353.0),
        (0.85, 393.0, 203.0, 353.0),
        (1.4, 1024.0, 335.0, 680.0),
        (1.5, 1024.0, 10.0, 680.0),
        (1.6, 1024.0, 10.0, 680.0),
        (1.0, 320.0, 10.0, 288.0),
      ])
        {
          'scale': scale,
          'width': width,
          'value': value,
          'room': room,
          'gap': tokens.space['m'],
          'expected': tokens.textScale.stacksComparison(
            scale: scale,
            width: width,
            value: value,
            room: room,
            gap: tokens.space['m']!,
          ),
        },
    ],
    'fitted_text': [
      for (final (size, scale, word, room) in const [
        (24.0, 3.1, 200.0, 288.0),
        (24.0, 3.1, 288.0, 288.0),
        (24.0, 3.1, 320.0, 288.0),
        (24.0, 3.1, 900.0, 288.0),
        (24.0, 1.5, 900.0, 288.0),
        (24.0, 1.0, 900.0, 288.0),
        (16.0, 3.1, 235.0, 200.0),
        (34.0, 2.3, 400.0, 361.0),
      ])
        {
          'size': size,
          'scale': scale,
          'word': word,
          'room': room,
          'expected': tokens.textScale.fittedSize(
            size,
            scale: scale,
            word: word,
            room: room,
          ),
        },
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
    'drawings': _drawings(tokens.panes),
  };
}

Map<String, Object?> _drawings(PaneTokens panes) {
  final steps = StepsDrawing(panes);
  return {
    'rails': [
      for (final (total, current) in const [(1, 1), (3, 2), (6, 6)])
        if (RailDrawing(panes, total: total) case final rail)
          {
            'total': total,
            'current': current,
            'width': rail.width,
            'height': rail.height,
            'word_shift': rail.wordShift,
            'panes': _flat(rail.panes.expand((pane) => pane)),
            'mark': _flat([rail.mark(current).$1, rail.mark(current).$2]),
          },
    ],
    'steps': {
      'width': steps.width,
      'height': steps.height,
      'panes': _flat(steps.panes.expand((pane) => pane)),
    },
    'bars': [
      for (final share in const [0.0, 0.5, 0.803, 1.0])
        if (BarDrawing(length: 60, share: share) case final bar)
          {
            'length': 60,
            'share': share,
            'outline': _flat(bar.outline),
            'fill': _flat(bar.fill),
            'lines': _flat(bar.lines.expand((line) => [line.$1, line.$2])),
          },
    ],
  };
}

/// The points one after another as x, y, x, y.
List<double> _flat(Iterable<DrawingPoint> points) => [
  for (final (x, y) in points) ...[x, y],
];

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
    'sizes': {
      for (final MapEntry(key: name, value: style) in tokens.type.entries)
        name: tokens.textScale.pointSize(style.size, scale: scale),
    },
  };
}
