import 'dart:ui' show ImageFilter;

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reader.dart';

const _tools = [
  AppCopy.dockFilter,
  AppCopy.dockComfort,
  AppCopy.dockVisitPrep,
  AppCopy.dockAbout,
];

void main() {
  const gap = 8.0;
  const least = 56.0;

  testWidgets('every page has the four tools and a way on', (tester) async {
    final reader = await Reader.open(tester);
    for (var page = 0; page <= 6; page++) {
      for (final tool in _tools) {
        expect(reader.button(tool), findsOneWidget, reason: '$tool on $page');
      }
      expect(
        reader.button(AppCopy.dockPrevious),
        page == 0 ? findsNothing : findsOneWidget,
      );
      if (page < 6) await reader.turn();
    }
    expect(reader.button(AppCopy.dockNext), findsNothing);
    await reader.press(AppCopy.dockTop);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
  });

  testWidgets('Previous goes back one page', (tester) async {
    final reader = await Reader.open(tester);
    await reader.turn(2);
    await reader.press(AppCopy.dockPrevious);
    expect(find.text(AppCopy.storyPosition(2, 6)), findsOneWidget);
  });

  for (final screen in [Screen.small, Screen.phone, Screen.large]) {
    testWidgets('${screen.name}: two level rows of large buttons', (
      tester,
    ) async {
      final reader = await Reader.open(tester, screen: screen);
      await reader.turn();
      final tools = [for (final tool in _tools) reader.place(tool)];
      final previous = reader.place(AppCopy.dockPrevious);
      final next = reader.place(AppCopy.dockNext);

      // Level: one top edge and one height for each row.
      expect({for (final it in tools) it.top}, hasLength(1));
      expect({for (final it in tools) it.height}, hasLength(1));
      expect((previous.top, previous.height), (next.top, next.height));
      expect(next.top - tools.first.bottom, gap);

      for (final it in [...tools, previous, next]) {
        expect(it.width, greaterThanOrEqualTo(least));
        expect(it.height, greaterThanOrEqualTo(least));
      }
      for (var i = 1; i < tools.length; i++) {
        expect(tools[i].left - tools[i - 1].right, closeTo(gap, 0.01));
      }
      expect(next.left - previous.right, closeTo(gap, 0.01));
      expect(next.width, greaterThan(previous.width));
    });

    testWidgets('${screen.name}: floats 8 points from the edges', (
      tester,
    ) async {
      final reader = await Reader.open(tester, screen: screen);
      final dock = tester.getRect(find.byKey(Dock.shapeKey));
      expect(dock.left, 8);
      expect(screen.size.width - dock.right, 8);
      expect(
        screen.size.height - dock.bottom,
        screen.bottom > 8 ? screen.bottom : 8,
      );
      final shape = tester.widget<DecoratedBox>(find.byKey(Dock.shapeKey));
      final box = shape.decoration as BoxDecoration;
      expect(box.borderRadius, BorderRadius.circular(34));
      expect(reader.button(AppCopy.dockPrevious), findsNothing);
    });
  }

  testWidgets('a tablet has room for one row: the tools, then the way on', (
    tester,
  ) async {
    final reader = await Reader.open(tester, screen: Screen.tablet);
    List<Rect> tools() => [for (final tool in _tools) reader.place(tool)];
    final dock = tester.getRect(find.byKey(Dock.shapeKey));
    expect(dock.width, 680 + 2 * 44);
    expect(dock.center.dx, 512);

    // The main button fills the row until there is a way back.
    final toolsFirst = tools();
    final nextFirst = reader.place(AppCopy.dockNext);
    final onFirst = [...toolsFirst, nextFirst];
    for (var i = 1; i < onFirst.length; i++) {
      expect(onFirst[i].left - onFirst[i - 1].right, closeTo(gap, 0.01));
    }
    expect(toolsFirst.first.left - dock.left, dock.right - nextFirst.right);

    await reader.turn();
    expect(tools(), toolsFirst);
    final previous = reader.place(AppCopy.dockPrevious);
    final next = reader.place(AppCopy.dockNext);
    expect(previous.left, nextFirst.left);
    expect(next.left - previous.right, closeTo(gap, 0.01));
    expect(next.right, nextFirst.right);
    expect(next.width, greaterThan(previous.width));
    final all = [...toolsFirst, previous, next];
    expect({for (final it in all) it.top}, hasLength(1));
    expect({for (final it in all) it.height}, hasLength(1));

    // The other hand sees the same row from the other side.
    reader.controller.updateComfort(thumbSide: ThumbSide.left);
    await tester.pumpAndSettle();
    final mirrored = [
      reader.place(AppCopy.dockNext),
      reader.place(AppCopy.dockPrevious),
      ...tools(),
    ];
    for (var i = 1; i < mirrored.length; i++) {
      expect(mirrored[i].left - mirrored[i - 1].right, closeTo(gap, 0.01));
    }
    expect(mirrored.first.left - dock.left, dock.right - next.right);
    expect(mirrored.first.width, closeTo(next.width, 0.01));
  });

  testWidgets('on a phone only the main button changes sides', (tester) async {
    final right = await Reader.open(tester);
    await right.turn();
    final toolsBefore = [for (final tool in _tools) right.place(tool)];
    final before = right.place(AppCopy.dockNext);

    right.controller.updateComfort(thumbSide: ThumbSide.left);
    await tester.pumpAndSettle();
    expect([for (final tool in _tools) right.place(tool)], toolsBefore);
    final after = right.place(AppCopy.dockNext);
    expect(after.left, lessThan(before.left));
    expect(after.width, closeTo(before.width, 0.01));
    expect(after.right, lessThan(right.place(AppCopy.dockPrevious).left));
  });

  testWidgets('at large text the main button stays and the rest follow the '
      'story as rows', (tester) async {
    final reader = await Reader.open(
      tester,
      screen: Screen.small,
      textScale: 3.1,
    );
    await reader.turn();
    final dock = tester.getRect(find.byKey(Dock.shapeKey));
    expect(
      find.descendant(
        of: find.byKey(Dock.shapeKey),
        matching: find.byType(Pressable),
      ),
      findsOneWidget,
    );
    // One line, so more of the small screen is left for the story.
    expect(reader.place(AppCopy.dockNext).height, lessThan(80));
    expect(dock.top, greaterThan(568 * 0.8));

    await reader.scroll(100000);
    Rect? above;
    for (final name in [AppCopy.dockPrevious, ..._tools]) {
      final row = reader.place(name);
      expect(row.height, greaterThanOrEqualTo(least));
      expect(row.left, 16);
      expect(row.right, 320 - 16);
      if (above != null) expect(row.top - above.bottom, closeTo(gap, 0.01));
      above = row;
    }
    expect(above!.bottom, lessThan(dock.top));
  });

  testWidgets('is translucent, and solid when transparency is reduced', (
    tester,
  ) async {
    Color fill() {
      final shape = tester.widget<DecoratedBox>(find.byKey(Dock.shapeKey));
      return (shape.decoration as BoxDecoration).color!;
    }

    await Reader.open(tester);
    expect(fill().a, closeTo(0.94, 0.005));
    final blur = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(blur.filter, ImageFilter.blur(sigmaX: 18, sigmaY: 18));

    await tester.pumpWidget(const SizedBox());
    await Reader.open(tester, reduceTransparency: true);
    expect(fill().a, 1);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('no text of a story shows below the dock', (tester) async {
    await Reader.open(tester);
    final dock = tester.getRect(find.byKey(Dock.shapeKey));
    final fade = tester.getRect(find.byKey(EditionScreen.fadeKey));
    expect(fade.bottom, 852);
    expect(fade.top, lessThan(dock.top + 40));
    final box =
        tester
                .widget<DecoratedBox>(find.byKey(EditionScreen.fadeKey))
                .decoration
            as BoxDecoration;
    final gradient = box.gradient! as LinearGradient;
    expect(gradient.colors.first.a, 0);
    expect(gradient.colors.last, ChairsidePalette.daylight.canvas);
  });
}
