import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'place.dart';

/// Checks the color of every word in sight against what is painted around it.
///
/// WCAG compares the colors that a design names. Flutter's own guideline
/// guesses them from a picture, where the thin strokes of small words are paler
/// than their color.
///
/// The edge of something that [floating] names, such as a dock, is not behind
/// the words that end right above it.
Future<void> expectContrast(
  WidgetTester tester, {
  required double atLeast,
  List<Key> floating = const [],
}) async {
  final picture = await _Picture.of(tester);
  final lines = [
    for (final (:box, :words, :lines) in _wordsIn(tester))
      for (final line in _whole(lines))
        if (placeOf(box, line) case final place
            when _isInSight(tester, box, place))
          (words: words, place: place, shown: _shownOf(box)),
  ];
  expect(lines, isNotEmpty, reason: 'There are no words in sight.');
  final covers = [
    for (final key in floating)
      for (final box in tester.renderObjectList<RenderBox>(find.byKey(key)))
        placeOf(box),
  ];
  for (final (:words, :place, :shown) in lines) {
    expect(shown, 1, reason: 'half faded words: "${_text(words)}"');
    final others = [
      for (final line in lines)
        if (line.place != place) line.place,
      for (final cover in covers)
        if (!cover.contains(place.center)) cover,
    ];
    for (final behind in picture.colorsAround(place, except: others)) {
      for (final color in _colorsOf(words)) {
        expect(color.a, 1, reason: 'see-through words: "${_text(words)}"');
        expect(
          _contrast(color, behind),
          greaterThanOrEqualTo(atLeast),
          reason: '"${_text(words)}" is $color on $behind',
        );
      }
    }
  }
}

typedef _Words = ({RenderBox box, InlineSpan words, List<TextBox> lines});

Iterable<_Words> _wordsIn(WidgetTester tester) sync* {
  for (final object in tester.allRenderObjects) {
    switch (object) {
      case RenderParagraph(:final text):
        final lines = object.getBoxesForSelection(_all(text));
        yield (box: object, words: text, lines: lines);
      case RenderEditable(:final text?):
        final lines = object.getBoxesForSelection(_all(text));
        yield (box: object, words: text, lines: lines);
    }
  }
}

String _text(InlineSpan words) => words.toPlainText();

TextSelection _all(InlineSpan words) =>
    TextSelection(baseOffset: 0, extentOffset: _text(words).length);

/// Bold and plain words come in boxes of their own. This joins each line.
List<Rect> _whole(List<TextBox> boxes) {
  final lines = <Rect>[];
  for (final box in boxes.map((box) => box.toRect())) {
    if (lines.isNotEmpty && box.top < lines.last.center.dy) {
      lines.last = lines.last.expandToInclude(box);
    } else {
      lines.add(box);
    }
  }
  return lines;
}

/// Whether nothing, such as a dock or a sheet, covers the line at [place].
bool _isInSight(WidgetTester tester, RenderBox box, Rect place) =>
    [
      place.centerLeft + const Offset(0.5, 0),
      place.center,
      place.centerRight - const Offset(0.5, 0),
    ].every(
      (point) => tester
          .hitTestOnBinding(point)
          .path
          .any((entry) => identical(entry.target, box)),
    );

/// How much of [box] is left after everything around it that fades, from 0 to
/// 1.
double _shownOf(RenderBox box) {
  var shown = 1.0;
  for (RenderObject? at = box; at != null; at = at.parent) {
    shown *= switch (at) {
      RenderOpacity(:final opacity) => opacity,
      RenderAnimatedOpacity(:final opacity) => opacity.value,
      _ => 1,
    };
  }
  return shown;
}

/// Each part of a text has a color of its own or that of the text around it.
Set<Color> _colorsOf(InlineSpan words, [Color? inherited]) {
  if (words is! TextSpan) return const {};
  final color = words.style?.color ?? inherited;
  return {
    if (words.text != null) color!,
    for (final part in words.children ?? const <InlineSpan>[])
      ..._colorsOf(part, color),
  };
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// The screen, one pixel for each point.
class _Picture {
  const _Picture(this._pixels, this._width, this._height);

  final ByteData _pixels;
  final int _width;
  final int _height;

  static Future<_Picture> of(WidgetTester tester) async {
    final view = tester.binding.renderViews.single;
    final picture = await tester.runAsync(() async {
      final image = await (view.debugLayer! as OffsetLayer).toImage(
        view.paintBounds,
        pixelRatio: 1 / view.flutterView.devicePixelRatio,
      );
      final pixels = await image.toByteData();
      final picture = _Picture(pixels!, image.width, image.height);
      image.dispose();
      return picture;
    });
    return picture!;
  }

  /// The colors that touch the edge of [place], where no word is painted.
  ///
  /// Parts that belong to something else, such as the next line, are left out.
  /// So are the corners, where no letter reaches, because a round button can
  /// cut them off.
  Set<Color> colorsAround(Rect place, {required List<Rect> except}) {
    final near = [
      for (final other in except)
        if (other.overlaps(place.inflate(3))) other.inflate(1),
    ];
    Color? at(int x, int y) {
      final pixel = Offset(x + 0.5, y + 0.5);
      return near.any((line) => line.contains(pixel)) ? null : _at(x, y);
    }

    final edge = place.inflate(1);
    final left = edge.left.floor();
    final right = edge.right.ceil();
    final top = edge.top.floor();
    final bottom = edge.bottom.ceil();
    final corner = (place.height / 4).ceil();
    return {
      for (var x = left + corner; x <= right - corner; x++) ...[
        at(x, top),
        at(x, bottom),
      ],
      for (var y = top + corner; y <= bottom - corner; y++) ...[
        at(left, y),
        at(right, y),
      ],
    }.nonNulls.toSet();
  }

  Color? _at(int x, int y) {
    if (x < 0 || y < 0 || x >= _width || y >= _height) return null;
    final rgba = _pixels.getUint32((y * _width + x) * 4);
    return Color((rgba >> 8) | ((rgba & 0xFF) << 24));
  }
}
