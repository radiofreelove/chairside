import '../design/design_tokens.dart';

/// What each palette color is for, printed into the generated code.
const paletteColorDocs = <PaletteColor, String>{
  PaletteColor.canvas: 'The background behind everything.',
  PaletteColor.card: 'The sheet that a story is printed on.',
  PaletteColor.inset: 'The shaded part of a sheet.',
  PaletteColor.dock: 'The floating dock.',
  PaletteColor.wash: 'Window light falling on the canvas.',
  PaletteColor.primaryText: 'Headlines and body text.',
  PaletteColor.secondaryText: 'Dates, captions, and supporting text.',
  PaletteColor.controlBorder:
      'The outline of anything that can be pressed or measured.',
  PaletteColor.crease: 'The fold between two parts of a sheet. Decorative.',
  PaletteColor.light: 'A lit window pane.',
  PaletteColor.accentPositive: 'Text about something settled or saved.',
  PaletteColor.accentAttention: 'Text about a harm, a limit, or a correction.',
  PaletteColor.accentInfo: 'Links and glossary words.',
  PaletteColor.primaryFill: 'The fill of the main button.',
  PaletteColor.primaryLabel: 'The label on the main button.',
};

/// What each look is, printed into the generated code.
const paletteDocs = <PaletteId, String>{
  PaletteId.daylight: 'The light look.',
  PaletteId.evening: 'The low-glare dark look.',
  PaletteId.daylightHighContrast: 'The light look with stronger contrast.',
  PaletteId.eveningHighContrast: 'The dark look with stronger contrast.',
};
