import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import 'support/repository.dart';

void main() {
  final tokens = DesignTokens.parse(
    File('${repositoryRoot()}/config/design_tokens.json').readAsStringSync(),
  ).panes;

  group('The rail', () {
    test('has one leaning pane for each story', () {
      final rail = RailDrawing(tokens, total: 6);
      expect(rail.panes, hasLength(6));
      expect(rail.panes.first, [
        (1.5 + 4.305, 1.5),
        (18.5 + 4.305, 1.5),
        (18.5, 15.0),
        (1.5, 15.0),
      ]);
      expect(rail.panes[1].last, (23.5, 15.0));
    });

    test('has room for the last pane and for the mark', () {
      final rail = RailDrawing(tokens, total: 2);
      expect(rail.width, closeTo(46.305, 1e-9));
      expect(rail.height, 23);
      final (from, to) = rail.mark(2);
      expect(from, (23.5, 20.0));
      expect(to, (40.5, 20.0));
    });

    test('says how far words move up to stand level with the panes', () {
      final rail = RailDrawing(tokens, total: 3);
      final [topLeft, _, _, bottomLeft] = rail.panes.first;
      final middle = (topLeft.$2 + bottomLeft.$2) / 2;
      expect(rail.height / 2 - rail.wordShift, middle);
    });
  });

  test('the evidence steps rise and stand on one line', () {
    final steps = StepsDrawing(tokens);
    expect(steps.panes, hasLength(EvidenceCertainty.maxSteps));
    final tops = [for (final pane in steps.panes) pane.first.$2];
    expect(tops, [9.75, 6.75, 3.75, 0.75]);
    expect({for (final pane in steps.panes) pane.last.$2}, {17.0});
    final right = steps.panes.last[1].$1;
    expect(steps.width, greaterThanOrEqualTo(right + tokens.stroke / 2));
    expect(steps.height, greaterThanOrEqualTo(17 + tokens.stroke / 2));
  });

  group('A bar', () {
    test('fills the same share of its inside', () {
      final bar = BarDrawing(length: 200, share: 0.5);
      expect(bar.outline, [
        (4.0, 1.0),
        (199.0, 1.0),
        (196.0, 12.0),
        (1.0, 12.0),
      ]);
      expect(bar.fill, [(4.0, 1.0), (101.5, 1.0), (98.5, 12.0), (1.0, 12.0)]);
    });

    test('draws the second number with slanted lines inside that share', () {
      final bar = BarDrawing(length: 200, share: 0.5);
      expect(bar.lines, hasLength(27));
      expect(bar.lines.first, ((4.5, 12.0), (7.5, 1.0)));
      expect(bar.lines.last.$1.$1, lessThanOrEqualTo(98.5));
    });

    test('is empty for nothing', () {
      final bar = BarDrawing(length: 200, share: 0);
      expect(bar.lines, isEmpty);
      expect(bar.fill.first, (4.0, 1.0));
      expect(bar.fill[1], (4.0, 1.0));
    });
  });
}
