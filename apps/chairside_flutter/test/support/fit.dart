import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'place.dart';
import 'reader.dart';

/// Checks that every word can be read and every control can be pressed, on the
/// part that is in sight and on the part that a reader scrolls to.
///
/// Flutter itself reports a row or a column that does not fit.
void expectEverythingFits(WidgetTester tester, Screen screen) {
  _expectReadableWords(tester, screen);
  _expectPressableControls(tester, screen);
}

void _expectReadableWords(WidgetTester tester, Screen screen) {
  final paragraphs = tester.allRenderObjects.whereType<RenderParagraph>();
  expect(paragraphs, isNotEmpty);
  for (final paragraph in paragraphs) {
    final words = paragraph.text.toPlainText();
    final place = placeOf(paragraph);
    expect(paragraph.didExceedMaxLines, isFalse, reason: 'cut off: $words');
    expect(
      place.left >= -0.01 && place.right <= screen.size.width + 0.01,
      isTrue,
      reason: 'beside the screen: $words at $place',
    );
    for (final dot in '·'.allMatches(words)) {
      expect(
        _lineOf(paragraph, dot.start),
        _lineOf(paragraph, dot.start - 2),
        reason: 'a line starts with a dot: $words',
      );
    }
    if (!paragraph.softWrap) {
      final needed = paragraph.getMaxIntrinsicWidth(double.infinity);
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(needed - 0.01),
        reason: 'wider than its button: $words',
      );
    }
  }
  final labels = find.byType(WholeWords, skipOffstage: false);
  for (final label in labels.evaluate()) {
    final paragraph = _paragraphIn(label);
    final text = paragraph.text.toPlainText();
    for (final word in RegExp('[^ -]+-?').allMatches(text)) {
      final lines = paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          )
          .map((box) => box.top.round())
          .toSet();
      expect(lines, hasLength(1), reason: '"${word[0]}" is broken in "$text"');
    }
  }
}

/// The top of the line on which the letter at [index] stands.
int _lineOf(RenderParagraph paragraph, int index) => paragraph
    .getBoxesForSelection(
      TextSelection(baseOffset: index, extentOffset: index + 1),
    )
    .single
    .top
    .round();

void _expectPressableControls(WidgetTester tester, Screen screen) {
  const target = ChairsideTokens.target;
  // Controls on one page are compared, but not with a sheet or a dock that
  // the page scrolls under.
  final layers = <Object?, List<(String, Rect)>>{};
  final controls = find.byType(Pressable, skipOffstage: false);
  for (final element in controls.evaluate()) {
    final label = (element.widget as Pressable).label;
    final box = element.renderObject! as RenderBox;
    final place = placeOf(box);
    final isInDock = element.findAncestorWidgetOfExactType<Dock>() != null;
    expect(
      place.shortestSide,
      greaterThanOrEqualTo(
        (isInDock ? target.dock : target.primaryHeight) - 0.01,
      ),
      reason: '"$label" is too small: $place',
    );
    expect(place.left, greaterThanOrEqualTo(0), reason: label);
    expect(place.right, lessThanOrEqualTo(screen.size.width), reason: label);
    layers
        .putIfAbsent(
          isInDock ? Dock : RenderAbstractViewport.maybeOf(box),
          () => [],
        )
        .add((label, place));
  }
  final half = target.gap / 2 - 0.01;
  for (final places in layers.values) {
    for (final (index, (label, place)) in places.indexed) {
      for (final (other, near) in places.skip(index + 1)) {
        expect(
          place.inflate(half).overlaps(near.inflate(half)),
          isFalse,
          reason: '"$label" and "$other" are closer than ${target.gap} points',
        );
      }
    }
  }
}

RenderParagraph _paragraphIn(Element element) {
  late RenderParagraph found;
  void visit(Element child) => switch (child.renderObject) {
    final RenderParagraph paragraph => found = paragraph,
    _ => child.visitChildren(visit),
  };
  element.visitChildren(visit);
  return found;
}
