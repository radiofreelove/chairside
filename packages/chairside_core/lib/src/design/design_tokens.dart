import 'dart:convert';
import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../model/edition_format_exception.dart';
import '../model/json_object.dart';
import 'color.dart';

/// The four adaptive looks.
enum PaletteId {
  /// The light look.
  daylight('daylight'),

  /// The low-glare dark look.
  evening('evening'),

  /// The light look with stronger contrast.
  daylightHighContrast('daylight_high_contrast'),

  /// The dark look with stronger contrast.
  eveningHighContrast('evening_high_contrast');

  const PaletteId(this.wire);

  /// Chooses the look for the reader's settings.
  factory PaletteId.of({required bool dark, required bool highContrast}) =>
      switch ((dark, highContrast)) {
        (false, false) => daylight,
        (true, false) => evening,
        (false, true) => daylightHighContrast,
        (true, true) => eveningHighContrast,
      };

  /// The key in the token file.
  final String wire;

  /// Whether this look is dark.
  bool get isDark => this == evening || this == eveningHighContrast;

  /// Whether this look has stronger contrast.
  bool get isHighContrast =>
      this == daylightHighContrast || this == eveningHighContrast;
}

/// The role of one color in a palette.
enum PaletteColor {
  /// The background behind everything.
  canvas('canvas'),

  /// The sheet that a story is printed on.
  card('card'),

  /// The shaded part of a sheet.
  inset('inset'),

  /// The floating dock.
  dock('dock'),

  /// Window light falling on the canvas.
  wash('wash'),

  /// Headlines and body text.
  primaryText('primary_text'),

  /// Dates, captions, and supporting text.
  secondaryText('secondary_text'),

  /// The outline of anything that can be pressed or measured.
  controlBorder('control_border'),

  /// The fold between two parts of a sheet. Decorative.
  crease('crease'),

  /// A lit window pane.
  light('light'),

  /// Text about something settled or saved.
  accentPositive('accent_positive'),

  /// Text about a harm, a limit, or a correction.
  accentAttention('accent_attention'),

  /// Links and glossary words.
  accentInfo('accent_info'),

  /// The fill of the main button.
  primaryFill('primary_fill'),

  /// The label on the main button.
  primaryLabel('primary_label');

  const PaletteColor(this.wire);

  /// The key in the token file.
  final String wire;
}

/// The surfaces of the folded broadsheet on the website.
enum WebSurface {
  /// The lit side of the fold.
  page('page'),

  /// The shaded side of the fold.
  fold('fold'),

  /// Window light on the lit side.
  lightOnPage('light_on_page'),

  /// Window light on the shaded side.
  lightOnFold('light_on_fold');

  const WebSurface(this.wire);

  /// The key in the token file.
  final String wire;
}

/// One complete app palette.
@immutable
final class Palette {
  /// Creates a palette with a color for every role.
  const Palette(this.id, this._colors);

  /// Which look this is.
  final PaletteId id;

  final Map<PaletteColor, RgbColor> _colors;

  /// The color for [role].
  RgbColor operator [](PaletteColor role) => _colors[role]!;
}

/// The website's surfaces for one look. Text uses the matching [Palette].
@immutable
final class WebPalette {
  /// Creates a web palette with a color for every surface.
  const WebPalette(this.id, this._colors);

  /// Which look this is.
  final PaletteId id;

  final Map<WebSurface, RgbColor> _colors;

  /// The color for [surface].
  RgbColor operator [](WebSurface surface) => _colors[surface]!;
}

/// One bundled font family.
@immutable
final class FontToken {
  /// Creates a font token.
  const FontToken({
    required this.id,
    required this.family,
    required this.postScriptName,
    required this.file,
    required this.fallback,
  });

  /// The short name that type styles use, such as `body`.
  final String id;

  /// The family name inside the font file.
  final String family;

  /// The PostScript name that iOS looks up.
  final String postScriptName;

  /// The path under `assets/fonts/`, without an extension.
  final String file;

  /// The CSS fallback list.
  final String fallback;
}

/// One text style.
@immutable
final class TypeStyle {
  /// Creates a text style.
  const TypeStyle({
    required this.id,
    required this.font,
    required this.size,
    required this.lineHeight,
    required this.weight,
    required this.tracking,
  });

  /// The key in the token file, such as `headline`.
  final String id;

  /// The font it uses.
  final FontToken font;

  /// The size in points at a text scale of 1.
  final double size;

  /// The line height as a multiple of the size.
  final double lineHeight;

  /// The weight, from 400 to 700.
  final int weight;

  /// The letter spacing as a multiple of the size.
  final double tracking;
}

/// One text style of the website, which grows with the window.
@immutable
final class WebTypeStyle {
  /// Creates a website text style.
  const WebTypeStyle({
    required this.id,
    required this.font,
    required this.smallSize,
    required this.largeSize,
    required this.lineHeight,
    required this.weight,
    required this.tracking,
  });

  /// The key in the token file, such as `hero`.
  final String id;

  /// The font it uses.
  final FontToken font;

  /// The size in CSS pixels on a phone.
  final double smallSize;

  /// The size in CSS pixels on a wide window.
  final double largeSize;

  /// The line height as a multiple of the size.
  final double lineHeight;

  /// The weight, from 400 to 700.
  final int weight;

  /// The letter spacing as a multiple of the size.
  final double tracking;
}

/// The versions of the app icon.
enum IconLook {
  /// The icon on the App Store, the website, and most Home Screens.
  standard('standard'),

  /// The icon on a dark Home Screen.
  dark('dark'),

  /// A gray version that iOS colors to match the wallpaper.
  tinted('tinted');

  const IconLook(this.wire);

  /// The key in the token file.
  final String wire;
}

/// The four flat colors of one icon.
@immutable
final class IconColors {
  /// Creates the colors of an icon.
  const IconColors({
    required this.left,
    required this.right,
    required this.leftLight,
    required this.rightLight,
  });

  /// The sheet to the left of the fold.
  final RgbColor left;

  /// The sheet to the right of the fold.
  final RgbColor right;

  /// Light on the left side.
  final RgbColor leftLight;

  /// Light on the right side.
  final RgbColor rightLight;
}

/// The app icon: a folded sheet with three panes of light on each side.
@immutable
final class IconTokens {
  /// Creates the icon geometry.
  const IconTokens({
    required this.size,
    required this.fold,
    required this.panes,
    required this.looks,
  });

  /// The width and height of the square that [panes] are drawn in.
  final double size;

  /// Where the fold is, from the left.
  final double fold;

  /// Three panes on the left, then three on the right.
  final List<List<PaneCorner>> panes;

  /// The colors of each version.
  final Map<IconLook, IconColors> looks;
}

/// The reader's text size choice in the comfort sheet.
enum ComfortSize {
  /// The device's own size.
  standard('standard'),

  /// One step larger.
  larger('larger'),

  /// Two steps larger.
  largest('largest');

  const ComfortSize(this.wire);

  /// The key in the token file and in saved preferences.
  final String wire;
}

/// How text grows, and when the layout changes to make room.
@immutable
final class TextScaleTokens {
  /// Creates the text scale rules.
  const TextScaleTokens({
    required this.min,
    required this.max,
    required this.stopGrowingAt,
    required this.fitFloor,
    required this.comfort,
    required this.stackRowsAbove,
    required this.stackRowsBelowWidth,
    required this.captionBesideNumber,
  });

  /// The smallest effective scale.
  final double min;

  /// The largest effective scale.
  final double max;

  /// The size in points at which large text stops growing.
  final double stopGrowingAt;

  /// How far large text may shrink again to keep its longest word whole, as a
  /// multiple of its size.
  final double fitFloor;

  /// The factor for each comfort choice.
  final Map<ComfortSize, double> comfort;

  /// Action rows become one column above this scale.
  final double stackRowsAbove;

  /// Action rows become one column when their container is narrower than this.
  final double stackRowsBelowWidth;

  /// The least width of a caption that stands beside its number, at a scale of
  /// 1.
  final double captionBesideNumber;

  /// The scale to draw with, from the device's own scale and the reader's
  /// choice.
  double effective(double deviceScale, ComfortSize choice) {
    final base = deviceScale.isNaN ? 1.0 : deviceScale;
    return math.min(math.max(base * comfort[choice]!, min), max);
  }

  /// The size of a text style that measures [size] points at a scale of 1.
  ///
  /// Paragraphs grow in full. A headline stops at [stopGrowingAt] points, and
  /// never before it has doubled, so its longest word still has room.
  double pointSize(double size, {required double scale}) =>
      math.min(size * scale, math.max(size * 2, stopGrowingAt));

  /// The size at which the longest word of a headline or a label stays whole.
  ///
  /// [word] is the width of that word at [pointSize], and [room] is the width
  /// of the column. Paragraphs do not use this: they keep the reader's size.
  double fittedSize(
    double size, {
    required double scale,
    required double word,
    required double room,
  }) {
    final full = pointSize(size, scale: scale);
    if (word <= room) return full;
    // Half a percent to spare, because a word is not always drawn exactly as
    // much narrower as its size is smaller.
    return math.max(
      full * room / word * 0.995,
      size * math.min(scale, fitFloor),
    );
  }

  /// Whether a row of actions should become one column.
  bool stacksRows({required double scale, required double width}) =>
      scale > stackRowsAbove || width < stackRowsBelowWidth;

  /// Whether two compared numbers stand above their bars and not beside them.
  ///
  /// [value] is the width of the longer number, [room] the width of the column,
  /// and [gap] the space between a number and its bar.
  bool stacksComparison({
    required double scale,
    required double width,
    required double value,
    required double room,
    required double gap,
  }) =>
      stacksRows(scale: scale, width: width) ||
      room - value - gap < captionBesideNumber * scale;
}

/// The size of things that can be pressed.
@immutable
final class TargetTokens {
  /// Creates the target sizes.
  const TargetTokens({
    required this.primaryHeight,
    required this.dock,
    required this.dockPrimary,
    required this.compact,
    required this.gap,
  });

  /// The least height of a main action on a card or a sheet.
  final double primaryHeight;

  /// The least width and height of a dock control.
  final double dock;

  /// The height of the main dock button.
  final double dockPrimary;

  /// The least size of a small icon button on a sheet.
  final double compact;

  /// The least space between two controls.
  final double gap;
}

/// The page geometry.
@immutable
final class LayoutTokens {
  /// Creates the page geometry.
  const LayoutTokens({
    required this.minWidth,
    required this.minHeight,
    required this.compactBelow,
    required this.readingWidth,
    required this.mastheadMinHeight,
    required this.sheetSpareRoom,
    required this.gutter,
    required this.gutterCompact,
  });

  /// The narrowest supported screen.
  final double minWidth;

  /// The shortest supported screen.
  final double minHeight;

  /// Screens narrower than this use the compact gutter.
  final double compactBelow;

  /// The widest column of text.
  final double readingWidth;

  /// The height of the masthead after it collapses.
  final double mastheadMinHeight;

  /// The room that a sheet keeps free under its words, as a share of their
  /// height. The next larger text size fits into it.
  final double sheetSpareRoom;

  /// The side margin of a sheet.
  final double gutter;

  /// The side margin on compact screens.
  final double gutterCompact;

  /// The side margin for a container of [width].
  double gutterFor(double width) =>
      width < compactBelow ? gutterCompact : gutter;
}

/// How the six dock buttons are arranged. None of them is ever hidden.
enum DockLayout {
  /// Four tools, Previous, and the main button side by side.
  oneRow,

  /// The tools above Previous and the main button.
  twoRows,

  /// The main button by itself. The others follow the story as full rows.
  stacked,
}

/// The shape of the floating dock: a level capsule.
@immutable
final class DockTokens {
  /// Creates the dock geometry.
  const DockTokens({
    required this.height,
    required this.margin,
    required this.padding,
    required this.radius,
    required this.opacity,
    required this.blur,
    required this.toolLabelWidth,
    required this.oneRowFrom,
    required this.stackAbove,
  });

  /// The height with one row of controls.
  final double height;

  /// The space around the dock.
  final double margin;

  /// The space inside the dock's edge.
  final double padding;

  /// The radius of all four corners.
  final double radius;

  /// How opaque the dock is unless transparency is reduced.
  final double opacity;

  /// The blur behind a translucent dock.
  final double blur;

  /// The width of the longest tool label at the standard text size.
  final double toolLabelWidth;

  /// The least width for one row at the standard text size.
  final double oneRowFrom;

  /// Text above this scale always stacks the buttons.
  final double stackAbove;

  /// The arrangement for a container of [width] with text at [scale].
  ///
  /// Two rows need room for four tools of at least [target] size, wide enough
  /// for their words, with a full gap between them.
  DockLayout layoutFor({
    required double width,
    required double scale,
    required TargetTokens target,
  }) {
    if (scale > stackAbove) return DockLayout.stacked;
    if (width >= oneRowFrom * math.max(1, scale)) return DockLayout.oneRow;
    final tool = math.max(target.dock, toolLabelWidth * scale);
    final needed = 4 * tool + 3 * target.gap + 2 * (margin + padding);
    return width >= needed ? DockLayout.twoRows : DockLayout.stacked;
  }
}

/// The shape of the small window panes in the rail and the evidence meter.
@immutable
final class PaneTokens {
  /// Creates the pane geometry.
  const PaneTokens({
    required this.slant,
    required this.gap,
    required this.width,
    required this.height,
    required this.stroke,
  });

  /// How far the top edge leans, as a multiple of the height.
  final double slant;

  /// The space between panes.
  final double gap;

  /// The width of one pane.
  final double width;

  /// The height of one pane.
  final double height;

  /// The outline width.
  final double stroke;
}

/// The four moments that move.
enum MotionToken {
  /// Window light arrives once, when an edition opens.
  lightArrives('light_arrives'),

  /// Study notes unfold.
  unfold('unfold'),

  /// The edition moves to another story.
  advance('advance'),

  /// A control answers a press.
  press('press');

  const MotionToken(this.wire);

  /// The key in the token file.
  final String wire;
}

/// How long each moment lasts.
@immutable
final class MotionTokens {
  /// Creates the motion durations.
  const MotionTokens({required this.durations, required this.reduced});

  /// The duration of each moment in seconds.
  final Map<MotionToken, double> durations;

  /// The duration of every moment when motion is reduced, always zero.
  final double reduced;

  /// How long [part] lasts for this reader.
  double seconds(MotionToken part, {required bool reduceMotion}) =>
      reduceMotion ? reduced : durations[part]!;
}

/// Where window light falls.
enum WindowLightPlace {
  /// Behind the masthead.
  masthead('masthead'),

  /// Behind the resting end card.
  endCard('end_card');

  const WindowLightPlace(this.wire);

  /// The key in the token file.
  final String wire;
}

/// One corner of a pane.
///
/// Window light uses fractions of the container's width and height. The icon
/// uses points in its own square.
typedef PaneCorner = ({double x, double y});

/// Everything visual, read from `config/design_tokens.json`.
///
/// The website, the Flutter design twin, and the iOS app all draw from this
/// one file through generated code.
@immutable
final class DesignTokens {
  const DesignTokens._({
    required this.name,
    required this.palettes,
    required this.webPalettes,
    required this.fonts,
    required this.type,
    required this.webType,
    required this.textScale,
    required this.space,
    required this.radius,
    required this.target,
    required this.layout,
    required this.dock,
    required this.panes,
    required this.motion,
    required this.windowLight,
    required this.icon,
    required this.copy,
  });

  /// Reads the token file.
  ///
  /// Throws an [EditionFormatException] that names the path of any missing,
  /// misspelled, or malformed value. It does not judge the values: that is
  /// `validateDesignTokens`.
  factory DesignTokens.parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw EditionFormatException('', 'not JSON: ${error.message}');
    }
    final json = JsonObject.of(decoded)
      ..constantText('format', 'chairside.design-tokens')
      ..constantInteger('version', 1);
    final fonts = _readFonts(json.object('fonts'));
    final scale = json.object('text_scale');
    final layout = json.object('layout');
    final target = json.object('target');
    final dock = json.object('dock');
    final panes = json.object('panes');
    final motion = json.object('motion');
    return DesignTokens._(
      name: json.text('name'),
      palettes: _readPalettes(
        json.object('palettes'),
        PaletteColor.values,
        (role) => role.wire,
        Palette.new,
      ),
      webPalettes: _readPalettes(
        json.object('web_palettes'),
        WebSurface.values,
        (surface) => surface.wire,
        WebPalette.new,
      ),
      fonts: fonts,
      type: _readType(json.object('type'), fonts),
      webType: _readWebType(json.object('web_type'), fonts),
      textScale: TextScaleTokens(
        min: scale.number('min'),
        max: scale.number('max'),
        stopGrowingAt: scale.number('stop_growing_at'),
        fitFloor: scale.number('fit_floor'),
        comfort: _byToken(
          scale.object('comfort'),
          ComfortSize.values,
          (size) => size.wire,
        ),
        stackRowsAbove: scale.number('stack_rows_above'),
        stackRowsBelowWidth: layout.number('stack_rows_below'),
        captionBesideNumber: layout.number('caption_beside_number'),
      ),
      space: _numbers(json.object('space')),
      radius: _numbers(json.object('radius')),
      target: TargetTokens(
        primaryHeight: target.number('primary_height'),
        dock: target.number('dock'),
        dockPrimary: target.number('dock_primary'),
        compact: target.number('compact'),
        gap: target.number('gap'),
      ),
      layout: LayoutTokens(
        minWidth: layout.number('min_width'),
        minHeight: layout.number('min_height'),
        compactBelow: layout.number('compact_below'),
        readingWidth: layout.number('reading_width'),
        mastheadMinHeight: layout.number('masthead_min_height'),
        sheetSpareRoom: layout.number('sheet_spare_room'),
        gutter: layout.number('gutter'),
        gutterCompact: layout.number('gutter_compact'),
      ),
      dock: DockTokens(
        height: dock.number('height'),
        margin: dock.number('margin'),
        padding: dock.number('padding'),
        radius: dock.number('radius'),
        opacity: dock.number('opacity'),
        blur: dock.number('blur'),
        toolLabelWidth: dock.number('tool_label_width'),
        oneRowFrom: dock.number('one_row_from'),
        stackAbove: dock.number('stack_above'),
      ),
      panes: PaneTokens(
        slant: panes.number('slant'),
        gap: panes.number('gap'),
        width: panes.number('width'),
        height: panes.number('height'),
        stroke: panes.number('stroke'),
      ),
      motion: MotionTokens(
        durations: {
          for (final part in MotionToken.values) part: motion.number(part.wire),
        },
        reduced: motion.number('reduced'),
      ),
      windowLight: {
        for (final place in WindowLightPlace.values)
          place: _readPanes(json.object('window_light'), place.wire),
      },
      icon: _readIcon(json.object('icon')),
      copy: {
        for (final slot in json.object('copy').raw.keys)
          slot: json.object('copy').text(slot),
      },
    );
  }

  /// The name of the visual idea.
  final String name;

  /// The app palettes, in the order of [PaletteId.values].
  final Map<PaletteId, Palette> palettes;

  /// The website surfaces, in the order of [PaletteId.values].
  final Map<PaletteId, WebPalette> webPalettes;

  /// The bundled fonts by short name.
  final Map<String, FontToken> fonts;

  /// The text styles by name.
  final Map<String, TypeStyle> type;

  /// The website's text styles by name.
  final Map<String, WebTypeStyle> webType;

  /// How text grows.
  final TextScaleTokens textScale;

  /// The spacing steps in points.
  final Map<String, double> space;

  /// The corner radii in points.
  final Map<String, double> radius;

  /// The size of things that can be pressed.
  final TargetTokens target;

  /// The page geometry.
  final LayoutTokens layout;

  /// The floating dock's shape.
  final DockTokens dock;

  /// The shape of small window panes.
  final PaneTokens panes;

  /// How long things move.
  final MotionTokens motion;

  /// The six panes of light in each place, in story order.
  final Map<WindowLightPlace, List<List<PaneCorner>>> windowLight;

  /// The app icon.
  final IconTokens icon;

  /// Which `AppCopy` string each slot of the interface shows.
  final Map<String, String> copy;
}

Map<PaletteId, P> _readPalettes<R, P>(
  JsonObject json,
  List<R> roles,
  String Function(R role) wireOf,
  P Function(PaletteId id, Map<R, RgbColor> colors) create,
) {
  _expectKeys(json, [for (final id in PaletteId.values) id.wire]);
  return {
    for (final id in PaletteId.values)
      id: create(id, _readColors(json.object(id.wire), roles, wireOf)),
  };
}

Map<R, RgbColor> _readColors<R>(
  JsonObject json,
  List<R> roles,
  String Function(R role) wireOf,
) {
  _expectKeys(json, [for (final role in roles) wireOf(role)]);
  return {for (final role in roles) role: _color(json, wireOf(role))};
}

RgbColor _color(JsonObject json, String key) {
  final hex = json.text(key);
  try {
    return RgbColor.parse(hex);
  } on FormatException {
    json.fail(key, 'expected a color such as #2F2131');
  }
}

Map<String, FontToken> _readFonts(JsonObject json) => {
  for (final id in json.raw.keys)
    id: FontToken(
      id: id,
      family: json.object(id).text('family'),
      postScriptName: json.object(id).text('post_script_name'),
      file: json.object(id).text('file'),
      fallback: json.object(id).text('fallback'),
    ),
};

Map<String, TypeStyle> _readType(
  JsonObject json,
  Map<String, FontToken> fonts,
) => {
  for (final id in json.raw.keys)
    id: TypeStyle(
      id: id,
      font: json.object(id).choice('font', (font) => fonts[font]),
      size: json.object(id).number('size'),
      lineHeight: json.object(id).number('line_height'),
      weight: json.object(id).count('weight'),
      tracking: json.object(id).number('tracking'),
    ),
};

Map<String, WebTypeStyle> _readWebType(
  JsonObject json,
  Map<String, FontToken> fonts,
) => {
  for (final id in json.raw.keys)
    id: WebTypeStyle(
      id: id,
      font: json.object(id).choice('font', (font) => fonts[font]),
      smallSize: json.object(id).number('small_size'),
      largeSize: json.object(id).number('large_size'),
      lineHeight: json.object(id).number('line_height'),
      weight: json.object(id).count('weight'),
      tracking: json.object(id).number('tracking'),
    ),
};

IconTokens _readIcon(JsonObject json) {
  final looks = json.object('looks');
  _expectKeys(looks, [for (final look in IconLook.values) look.wire]);
  return IconTokens(
    size: json.number('size'),
    fold: json.number('fold'),
    panes: _readPanes(json, 'panes'),
    looks: {
      for (final look in IconLook.values)
        look: IconColors(
          left: _color(looks.object(look.wire), 'left'),
          right: _color(looks.object(look.wire), 'right'),
          leftLight: _color(looks.object(look.wire), 'left_light'),
          rightLight: _color(looks.object(look.wire), 'right_light'),
        ),
    },
  );
}

List<List<PaneCorner>> _readPanes(JsonObject json, String key) => [
  for (final pane in json.numberLists(key))
    [for (final corner in pane) (x: corner[0], y: corner[1])],
];

Map<T, double> _byToken<T>(
  JsonObject json,
  List<T> values,
  String Function(T value) wireOf,
) {
  _expectKeys(json, [for (final value in values) wireOf(value)]);
  return {for (final value in values) value: json.number(wireOf(value))};
}

Map<String, double> _numbers(JsonObject json) => {
  for (final key in json.raw.keys) key: json.number(key),
};

void _expectKeys(JsonObject json, List<String> keys) {
  for (final key in json.raw.keys) {
    if (!keys.contains(key)) json.fail(key, 'unknown name');
  }
}
