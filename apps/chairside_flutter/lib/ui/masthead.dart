import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';
import '../theme/whole_words.dart';
import 'panes.dart';

/// Where the reader is in the edition, in words and in panes.
@immutable
final class EditionPlace {
  /// The story at [current] of [total], counted from 1.
  EditionPlace.story(int this.current, this.total)
    : words = AppCopy.storyPosition(current, total);

  /// The end of a list of [total] stories.
  const EditionPlace.end(this.total, {this.words = AppCopy.railEnd})
    : current = null;

  /// The open story, or null at the end.
  final int? current;

  /// The number of stories.
  final int total;

  /// What the reader sees and hears.
  final String words;

  /// Whether there is a pane for every story.
  ///
  /// An edition always has one. A long list of saved stories does not.
  bool get hasPanes => total > 0 && total <= Edition.maxStories;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EditionPlace &&
          current == other.current &&
          total == other.total &&
          words == other.words;

  @override
  int get hashCode => Object.hash(current, total, words);
}

/// The name of the edition and the reader's place in it.
///
/// The first page opens with all of it, over window light. While the reader
/// scrolls it folds into a strip with the name and the place, and later pages
/// start with that strip.
class Masthead extends StatelessWidget {
  /// Creates a header that is [shrunkBy] points shorter than its full size.
  const Masthead(this.layout, {this.shrunkBy = 0, this.focusNode, super.key});

  /// Finds the outside of the header.
  static const shapeKey = Key('masthead');

  /// The sizes for this width and text.
  final MastheadLayout layout;

  /// How far it has folded already.
  final double shrunkBy;

  /// Receives keyboard focus when a page arrives.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final MastheadLayout(:full, :strip, :lines) = layout;
    final foldable = full - strip;
    final height = math.max(full - shrunkBy, strip);
    final open = foldable > 0 ? (height - strip) / foldable : 0.0;
    final side = theme.columnInset + theme.gutter;
    double between(double folded, double opened) =>
        lerpDouble(folded, opened, open)!;

    final nameTop = between(layout.stripNameTop, layout.nameTop);
    final nameStyle = theme.text(
      ChairsideType.masthead,
      size: between(layout.stripNameSize, layout.nameSize),
    );
    final placeBottom = between(_stripBottom, _railBottom);
    final placeTop = layout.place == null
        ? height
        : height - placeBottom - layout.placeHeight;
    return SizedBox(
      key: shapeKey,
      height: height,
      child: ColoredBox(
        color: layout.isClear ? const Color(0x00000000) : theme.palette.canvas,
        child: ClipRect(
          child: Stack(
            children: [
              if (open > 0 && lines.isNotEmpty)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: full,
                  child: Opacity(opacity: open, child: const _ArrivingLight()),
                ),
              Positioned(
                top: nameTop,
                left: side,
                right: side,
                child: _maybeAnchor(
                  attach: layout.place == null,
                  child: Semantics(
                    sortKey: const OrdinalSortKey(0),
                    header: true,
                    headingLevel: 1,
                    child: Text(
                      AppCopy.mastheadTitle,
                      style: nameStyle,
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
              if (layout.stripLine case final line?)
                Positioned(
                  top: line.top,
                  left: side,
                  right: side,
                  child: Semantics(
                    sortKey: const OrdinalSortKey(1),
                    child: Text(line.text, style: line.style),
                  ),
                ),
              for (final (index, line) in lines.indexed)
                Positioned(
                  top: line.top,
                  left: side,
                  right: side,
                  child: Semantics(
                    sortKey: OrdinalSortKey(2.0 + index),
                    child: _HeaderLine(
                      line,
                      isHere: line.bottom + _lineGap <= placeTop,
                    ),
                  ),
                ),
              if (layout.place case final place?)
                Positioned(
                  left: side,
                  right: side,
                  bottom: placeBottom,
                  child: Semantics(
                    sortKey: OrdinalSortKey(2.0 + lines.length),
                    child: _Place(layout, place, focusNode: focusNode),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _maybeAnchor({required bool attach, required Widget child}) {
    final node = focusNode;
    if (!attach || node == null) return child;
    return Focus(
      focusNode: node,
      skipTraversal: true,
      includeSemantics: false,
      child: child,
    );
  }

  static const _lineGap = ChairsideTokens.spaceXs;
  static const _railTop = ChairsideTokens.spaceXl;
  static const _railBottom = ChairsideTokens.spaceL;
  static const _stripTop = 2.0;
  static const _stripBottom = 11.0;
}

/// A line under the name.
///
/// It is all there until the reader's place comes near, and then it goes at
/// once. The reader can stop anywhere, so nothing may rest half faded.
class _HeaderLine extends StatelessWidget {
  const _HeaderLine(this.line, {required this.isHere});

  final MastheadLine line;
  final bool isHere;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: ReaderTheme.of(context).duration(MotionToken.press),
    layoutBuilder: (current, previous) =>
        Stack(children: [...previous, ?current]),
    child: isHere ? Text(line.text, style: line.style) : null,
  );
}

/// The panes and the words that say where the reader is.
class _Place extends StatelessWidget {
  const _Place(this.layout, this.place, {this.focusNode});

  final MastheadLayout layout;
  final EditionPlace place;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    Widget words = Semantics(
      liveRegion: true,
      child: Text(place.words, style: layout.placeStyle),
    );
    if (focusNode case final node?) {
      words = Focus(
        focusNode: node,
        skipTraversal: true,
        includeSemantics: false,
        child: words,
      );
    }
    if (!place.hasPanes) return words;
    final rail = ProgressRail(current: place.current, total: place.total);
    if (!layout.placeIsOneLine) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ChairsideTokens.spaceXs,
        children: [rail, words],
      );
    }
    // The mark under the open pane is not part of its height.
    final lift =
        ProgressRail.shapeFor(place.total).wordShift *
        ReaderTheme.of(context).drawingScale;
    return Row(
      spacing: ChairsideTokens.spaceM,
      children: [
        rail,
        Transform.translate(offset: Offset(0, -lift), child: words),
      ],
    );
  }
}

/// The light arrives once, when an edition opens.
class _ArrivingLight extends StatelessWidget {
  const _ArrivingLight();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(begin: 0, end: 1),
    duration: ReaderTheme.of(context).duration(MotionToken.lightArrives),
    curve: Curves.easeOut,
    builder: (context, arrived, light) => Opacity(
      opacity: arrived,
      child: FractionalTranslation(
        translation: Offset((arrived - 1) * 0.05, 0),
        child: light,
      ),
    ),
    child: const WindowLight(ChairsideTokens.mastheadLight),
  );
}

/// One line under the name, and its place in an open header.
typedef MastheadLine = ({
  String text,
  TextStyle style,
  double top,
  double bottom,
});

/// The heights and text sizes of a [Masthead].
@immutable
final class MastheadLayout {
  const MastheadLayout._({
    required this.full,
    required this.strip,
    required this.nameTop,
    required this.nameSize,
    required this.stripNameTop,
    required this.stripNameSize,
    required this.stripLine,
    required this.lines,
    required this.place,
    required this.placeHeight,
    required this.placeStyle,
    required this.placeIsOneLine,
    required this.isClear,
    required this.scrollsAway,
  });

  /// The header of the first page, with the day of the edition or saved mode.
  factory MastheadLayout.opening(
    ReaderThemeData theme, {
    required CalendarDate? date,
    bool savedOnly = false,
    EditionPlace? place,
  }) => MastheadLayout._measured(
    theme,
    place: place,
    words: [
      if (savedOnly)
        (text: AppCopy.mastheadSaved, style: theme.text(ChairsideType.date))
      else if (date != null)
        (text: formatEditionDate(date), style: theme.text(ChairsideType.date)),
      (
        text: AppCopy.mastheadPresenceLine,
        style: theme.text(ChairsideType.note),
      ),
      (
        text: AppCopy.mastheadDisclaimer,
        style: theme.text(
          ChairsideType.caption,
          color: theme.palette.secondaryText,
        ),
      ),
    ],
  );

  /// The strip of a later page. A clear one lets the light behind it show.
  factory MastheadLayout.strip(
    ReaderThemeData theme, {
    required EditionPlace? place,
    bool savedOnly = false,
    bool isClear = false,
  }) => MastheadLayout._measured(
    theme,
    place: place,
    words: const [],
    stripMode: savedOnly ? AppCopy.mastheadSaved : null,
    isClear: isClear,
  );

  factory MastheadLayout._measured(
    ReaderThemeData theme, {
    required EditionPlace? place,
    required List<({String text, TextStyle style})> words,
    String? stripMode,
    bool isClear = false,
  }) {
    final room = theme.textWidth;
    final safeTop = theme.safeArea.top;
    final name = theme.text(ChairsideType.masthead);
    final stripSize = theme.text(ChairsideType.sheetTitle).fontSize!;
    double nameHeight(double size) => measureText(
      AppCopy.mastheadTitle,
      theme.text(ChairsideType.masthead, size: size),
    ).height;

    final placeWords = place?.words ?? '';
    final placeStyle = theme.wholeWords(
      placeWords,
      ChairsideType.date,
      room: room,
      onOneLine: true,
    );
    var placeIsOneLine = true;
    var placeHeight = 0.0;
    if (place != null) {
      final text = measureText(placeWords, placeStyle, maxWidth: room);
      placeHeight = text.height;
      if (place.hasPanes) {
        final rail = ProgressRail.shapeFor(place.total);
        final width = rail.width * theme.drawingScale;
        final height = rail.height * theme.drawingScale;
        placeIsOneLine = width + ChairsideTokens.spaceM + text.width <= room;
        placeHeight = placeIsOneLine
            ? math.max(height, text.height)
            : height + ChairsideTokens.spaceXs + text.height;
      }
    }

    // A strip that scrolls away can give large letters room to breathe.
    final railGap = theme.isVeryLarge
        ? ChairsideTokens.spaceM
        : ChairsideTokens.spaceXs;
    final stripNameTop = safeTop + Masthead._stripTop;
    var stripBottomOfName = stripNameTop + nameHeight(stripSize);
    MastheadLine? stripLine;
    if (stripMode != null) {
      final style = theme.text(ChairsideType.date);
      final top = stripBottomOfName + Masthead._lineGap;
      final bottom = top + measureText(stripMode, style, maxWidth: room).height;
      stripLine = (text: stripMode, style: style, top: top, bottom: bottom);
      stripBottomOfName = bottom;
    }
    final strip =
        safeTop +
        math.max(
          ChairsideTokens.layout.mastheadMinHeight,
          (stripBottomOfName - safeTop) +
              (place == null ? 0 : railGap + placeHeight) +
              Masthead._stripBottom,
        );
    final nameTop =
        safeTop + (theme.screen.height < 600 ? 12 : ChairsideTokens.spaceXl);
    var end = nameTop + nameHeight(name.fontSize!);
    final lines = <MastheadLine>[];
    for (final (:text, :style) in words) {
      final top = end + Masthead._lineGap;
      end = top + measureText(text, style, maxWidth: room).height;
      lines.add((text: text, style: style, top: top, bottom: end));
    }
    final full = lines.isEmpty
        ? strip
        : end +
              (place == null ? 0 : Masthead._railTop + placeHeight) +
              Masthead._railBottom;
    return MastheadLayout._(
      full: math.max(full, strip),
      strip: strip,
      nameTop: nameTop,

      nameSize: name.fontSize!,
      stripNameTop: stripNameTop,
      stripNameSize: stripSize,
      stripLine: stripLine,
      lines: lines,
      place: place,
      placeHeight: placeHeight,
      placeStyle: placeStyle,
      placeIsOneLine: placeIsOneLine,
      isClear: isClear,
      scrollsAway: isClear || theme.isVeryLarge,
    );
  }

  /// The height before anything folds.
  final double full;

  /// The height after everything has folded.
  final double strip;

  /// Where the name starts on an open header.
  final double nameTop;

  /// The size of the name on an open header.
  final double nameSize;

  /// Where the name starts in the strip.
  final double stripNameTop;

  /// The size of the name in the strip.
  final double stripNameSize;

  /// A mode line kept in the compact strip, such as Saved stories on later pages.
  final MastheadLine? stripLine;

  /// The lines under the name. The strip of a later page has none.
  final List<MastheadLine> lines;

  /// The reader's place, or null when there is no story.
  final EditionPlace? place;

  /// The height of the panes and the words that say the place.
  final double placeHeight;

  /// The style of those words.
  final TextStyle placeStyle;

  /// Whether those words stand beside the panes and not under them.
  final bool placeIsOneLine;

  /// Whether the page behind it shows through.
  final bool isClear;

  /// Whether it leaves with the page. The header of a story folds and stays
  /// until text is very large.
  final bool scrollsAway;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MastheadLayout &&
          full == other.full &&
          strip == other.strip &&
          nameTop == other.nameTop &&
          nameSize == other.nameSize &&
          stripNameTop == other.stripNameTop &&
          stripNameSize == other.stripNameSize &&
          stripLine == other.stripLine &&
          listEquals(lines, other.lines) &&
          place == other.place &&
          placeHeight == other.placeHeight &&
          placeStyle == other.placeStyle &&
          placeIsOneLine == other.placeIsOneLine &&
          isClear == other.isClear &&
          scrollsAway == other.scrollsAway;

  @override
  int get hashCode => Object.hash(
    full,
    strip,
    nameTop,
    nameSize,
    stripNameTop,
    stripNameSize,
    stripLine,
    Object.hashAll(lines),
    place,
    placeHeight,
    placeStyle,
    placeIsOneLine,
    isClear,
    scrollsAway,
  );
}

/// A [Masthead] at the top of a page that scrolls.
class MastheadSliver extends StatelessWidget {
  /// Creates the header with this [layout].
  const MastheadSliver(this.layout, {this.focusNode, super.key});

  /// The sizes for this width and text.
  final MastheadLayout layout;

  /// Receives keyboard focus when a page arrives.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => layout.scrollsAway
      ? SliverToBoxAdapter(child: Masthead(layout, focusNode: focusNode))
      : SliverPersistentHeader(
          pinned: true,
          delegate: _Folding(layout, focusNode: focusNode),
        );
}

class _Folding extends SliverPersistentHeaderDelegate {
  const _Folding(this.layout, {this.focusNode});

  final MastheadLayout layout;
  final FocusNode? focusNode;

  @override
  double get maxExtent => layout.full;

  @override
  double get minExtent => layout.strip;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool _) =>
      Masthead(layout, shrunkBy: shrinkOffset, focusNode: focusNode);

  @override
  bool shouldRebuild(_Folding old) =>
      old.layout != layout || old.focusNode != focusNode;
}
