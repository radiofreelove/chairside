import 'dart:math' as math;

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import 'whole_words.dart';

/// Everything about this reader and this window that changes how the app looks.
///
/// Widgets read sizes, colors, and durations from here and never decide them.
@immutable
final class ReaderThemeData {
  /// Creates a theme.
  const ReaderThemeData({
    required this.palette,
    required this.scale,
    required this.screen,
    required this.safeArea,
    required this.thumbSide,
    required this.reduceMotion,
    required this.reduceTransparency,
    required this.boldText,
  });

  /// Reads the device's settings and adds the reader's own [comfort] choices.
  ///
  /// Flutter does not report Reduce Transparency, so the caller passes it.
  factory ReaderThemeData.from(
    MediaQueryData device, {
    required ComfortPreferences comfort,
    required bool reduceTransparency,
  }) => ReaderThemeData(
    palette: ChairsidePalette.of(
      dark: comfort.isDark(
        deviceIsDark: device.platformBrightness == Brightness.dark,
      ),
      highContrast: device.highContrast,
    ),
    scale: ChairsideTokens.textScale.effective(
      device.textScaler.scale(_bodySize) / _bodySize,
      comfort.textSize,
    ),
    screen: device.size,
    safeArea: device.viewPadding,
    thumbSide: comfort.thumbSide,
    reduceMotion: device.reduceMotion || device.disableAnimations,
    reduceTransparency: reduceTransparency,
    boldText: device.boldText,
  );

  static const double _bodySize = 17;

  /// The colors of the chosen look.
  final ChairsidePalette palette;

  /// How much larger than standard the text is.
  final double scale;

  /// The size of the window.
  final Size screen;

  /// The parts of the window that the hardware covers.
  final EdgeInsets safeArea;

  /// The side of the main button.
  final ThumbSide thumbSide;

  /// Whether nothing may move.
  final bool reduceMotion;

  /// Whether every surface must be solid.
  final bool reduceTransparency;

  /// Whether the reader asked for heavier text.
  final bool boldText;

  /// The width of the sheet that stories are printed on.
  double get columnWidth => math.min(
    screen.width,
    ChairsideTokens.layout.readingWidth + 2 * ChairsideTokens.spaceXxxl,
  );

  /// The side margin of the sheet. Text never runs wider than 680 points.
  double get gutter => math.max(
    ChairsideTokens.layout.gutterFor(screen.width),
    (columnWidth - ChairsideTokens.layout.readingWidth) / 2,
  );

  /// The width of the text itself.
  double get textWidth => columnWidth - 2 * gutter;

  /// The space between the column and the edge of the window.
  double get columnInset => (screen.width - columnWidth) / 2;

  /// Whether a row of actions becomes one column.
  bool get stacksRows =>
      ChairsideTokens.textScale.stacksRows(scale: scale, width: screen.width);

  /// Whether text is so large that nothing but the main button may stay put.
  bool get isVeryLarge => scale > ChairsideTokens.dock.stackAbove;

  /// How much larger than standard the small drawings are.
  double get drawingScale =>
      scale.clamp(1, ChairsideTokens.textScale.stackRowsAbove);

  /// The space under the dock: its margin, or the strip for the home gesture.
  double get bottomMargin =>
      math.max(ChairsideTokens.dock.margin, safeArea.bottom);

  /// How long [moment] lasts for this reader.
  Duration duration(MotionToken moment) => Duration(
    milliseconds:
        (ChairsideTokens.motion.seconds(moment, reduceMotion: reduceMotion) *
                1000)
            .round(),
  );

  /// The [style] at the reader's size and weight.
  ///
  /// [size] replaces the size in points, for text that has to fit.
  TextStyle text(TextStyle style, {Color? color, double? size}) {
    final base = style.fontSize!;
    final points =
        size ?? ChairsideTokens.textScale.pointSize(base, scale: scale);
    final weight = style.fontWeight!.value + (boldText ? 100 : 0);
    return style.copyWith(
      color: color ?? palette.primaryText,
      fontSize: points,
      letterSpacing: style.letterSpacing! * points / base,
      fontWeight: FontWeight(weight),
      fontVariations: [FontVariation.weight(weight.toDouble())],
    );
  }

  /// The [style] at the largest size that keeps the words of [text] whole in a
  /// column of [room] points.
  ///
  /// With [onOneLine] it also tries to keep the whole text on one line.
  TextStyle wholeWords(
    String text,
    TextStyle style, {
    required double room,
    Color? color,
    bool onOneLine = false,
  }) {
    final full = this.text(style, color: color);
    if (scale <= ChairsideTokens.textScale.fitFloor || !room.isFinite) {
      return full;
    }
    double fitted(double widest) => ChairsideTokens.textScale.fittedSize(
      style.fontSize!,
      scale: scale,
      word: widest,
      room: room,
    );
    if (onOneLine) {
      final line = this.text(
        style,
        color: color,
        size: fitted(measureText(text, full).width),
      );
      if (measureText(text, line).width <= room) return line;
    }
    return this.text(style, color: color, size: fitted(widestWord(text, full)));
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReaderThemeData &&
          palette == other.palette &&
          scale == other.scale &&
          screen == other.screen &&
          safeArea == other.safeArea &&
          thumbSide == other.thumbSide &&
          reduceMotion == other.reduceMotion &&
          reduceTransparency == other.reduceTransparency &&
          boldText == other.boldText;

  @override
  int get hashCode => Object.hash(
    palette,
    scale,
    screen,
    safeArea,
    thumbSide,
    reduceMotion,
    reduceTransparency,
    boldText,
  );
}

/// Gives a [ReaderThemeData] to everything below it.
class ReaderTheme extends InheritedWidget {
  /// Creates the theme for [child].
  const ReaderTheme({required this.data, required super.child, super.key});

  /// The theme.
  final ReaderThemeData data;

  /// The theme around [context].
  static ReaderThemeData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReaderTheme>()!.data;

  @override
  bool updateShouldNotify(ReaderTheme oldWidget) => oldWidget.data != data;
}
