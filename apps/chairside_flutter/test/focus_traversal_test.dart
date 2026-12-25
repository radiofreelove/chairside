import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reader.dart';

List<String> _storyLabelsFor(Reader reader) {
  final story = reader.controller.stories[reader.controller.deck.index];
  return [
    for (final item in story.glossary) item.term,
    AppCopy.listenOff,
    AppCopy.saveOff,
    AppCopy.nodOff,
    AppCopy.layerTwoToggle,
  ];
}

const _dockTools = [
  AppCopy.dockFilter,
  AppCopy.dockComfort,
  AppCopy.dockVisitPrep,
  AppCopy.dockAbout,
];

void main() {
  bool hasFocusRing(WidgetTester tester, Reader reader, String label) {
    final button = reader.button(label);
    if (button.evaluate().isEmpty) return false;
    return tester
            .widget<CustomPaint>(
              find
                  .descendant(of: button, matching: find.byType(CustomPaint))
                  .first,
            )
            .foregroundPainter !=
        null;
  }

  String? focusedLabel(
    WidgetTester tester,
    Reader reader,
    List<String> candidates,
  ) {
    for (final label in candidates) {
      if (hasFocusRing(tester, reader, label)) return label;
    }
    return null;
  }

  double opaqueFadeTop(WidgetTester tester) {
    final fadeFinder = find.byKey(EditionScreen.fadeKey);
    final fadeRect = tester.getRect(fadeFinder);
    final box =
        tester.widget<DecoratedBox>(fadeFinder).decoration as BoxDecoration;
    final gradient = box.gradient! as LinearGradient;
    final opaqueStop = gradient.stops?.last ?? 1.0;
    return fadeRect.top + fadeRect.height * opaqueStop;
  }

  Future<void> sendTab(WidgetTester tester, {bool reverse = false}) async {
    if (reverse) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    } else {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.pumpAndSettle();
  }

  Future<Reader> openViewport(
    WidgetTester tester, {
    required Screen screen,
    Size? overrideSize,
    bool reduceMotion = true,
  }) async {
    final reader = await Reader.open(
      tester,
      screen: screen,
      reduceMotion: reduceMotion,
    );
    if (overrideSize != null) {
      tester.view.physicalSize = overrideSize;
      await tester.pumpAndSettle();
    }
    return reader;
  }

  final viewports = <({String name, Screen screen, Size? overrideSize})>[
    (name: 'phone (393x852)', screen: Screen.phone, overrideSize: null),
    (name: 'small (320x568)', screen: Screen.small, overrideSize: null),
    (
      name: 'tablet (768x1024)',
      screen: Screen.tablet,
      overrideSize: const Size(768, 1024),
    ),
    (name: 'tablet (1024x1366)', screen: Screen.tablet, overrideSize: null),
  ];

  for (final viewport in viewports) {
    testWidgets(
      '${viewport.name}: forward Tab visits story controls clear of Dock '
      'then Dock buttons once in order',
      (tester) async {
        final reader = await openViewport(
          tester,
          screen: viewport.screen,
          overrideSize: viewport.overrideSize,
        );
        // Move to story 2 so Dock includes Previous as well as tools and Next.
        await reader.turn();
        final storyLabels = _storyLabelsFor(reader);
        const expectedDock = [
          ..._dockTools,
          AppCopy.dockPrevious,
          AppCopy.dockNext,
        ];
        final expectedAll = [...storyLabels, ...expectedDock];

        final dockRect = tester.getRect(find.byKey(Dock.shapeKey));
        final opaqueTop = opaqueFadeTop(tester);

        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        final visited = <String>[];
        for (var i = 0; i < expectedAll.length; i++) {
          await sendTab(tester);
          final label = focusedLabel(tester, reader, expectedAll);
          expect(
            label,
            isNotNull,
            reason: 'Step $i on ${viewport.name} should focus a known control',
          );
          visited.add(label!);

          if (storyLabels.contains(label)) {
            final controlRect = reader.place(label);
            expect(
              controlRect.bottom,
              lessThan(dockRect.top),
              reason:
                  '"$label" bottom (${controlRect.bottom}) overlapped Dock '
                  'top (${dockRect.top}) on ${viewport.name}',
            );
            expect(
              controlRect.bottom,
              lessThan(opaqueTop),
              reason:
                  '"$label" bottom (${controlRect.bottom}) overlapped opaque '
                  'DockFade ($opaqueTop) on ${viewport.name}',
            );
          }
        }

        expect(visited, expectedAll);
      },
    );

    testWidgets(
      '${viewport.name}: reverse Shift+Tab visits Dock then story controls '
      'clear of Dock once in reverse order',
      (tester) async {
        final reader = await openViewport(
          tester,
          screen: viewport.screen,
          overrideSize: viewport.overrideSize,
        );
        await reader.turn();
        final storyLabels = _storyLabelsFor(reader);
        const expectedDock = [
          ..._dockTools,
          AppCopy.dockPrevious,
          AppCopy.dockNext,
        ];
        final expectedAll = [...storyLabels, ...expectedDock];
        final expectedReverse = expectedAll.reversed.toList();

        final dockRect = tester.getRect(find.byKey(Dock.shapeKey));
        final opaqueTop = opaqueFadeTop(tester);

        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        final visited = <String>[];
        for (var i = 0; i < expectedReverse.length; i++) {
          await sendTab(tester, reverse: true);
          final label = focusedLabel(tester, reader, expectedAll);
          expect(
            label,
            isNotNull,
            reason:
                'Reverse step $i on ${viewport.name} should focus a known '
                'control',
          );
          visited.add(label!);

          if (storyLabels.contains(label)) {
            final controlRect = reader.place(label);
            expect(
              controlRect.bottom,
              lessThan(dockRect.top),
              reason:
                  'Reverse "$label" bottom (${controlRect.bottom}) overlapped '
                  'Dock top (${dockRect.top}) on ${viewport.name}',
            );
            expect(
              controlRect.bottom,
              lessThan(opaqueTop),
              reason:
                  'Reverse "$label" bottom (${controlRect.bottom}) overlapped '
                  'opaque DockFade ($opaqueTop) on ${viewport.name}',
            );
          }
        }

        expect(visited, expectedReverse);
      },
    );
  }

  testWidgets(
    'left-hand thumb layout keeps story-then-dock tool-to-turn order',
    (tester) async {
      final reader = await openViewport(
        tester,
        screen: Screen.tablet,
        overrideSize: const Size(768, 1024),
      );
      await reader.turn();
      reader.controller.updateComfort(thumbSide: ThumbSide.left);
      await tester.pumpAndSettle();

      final expectedAll = [
        ..._storyLabelsFor(reader),
        ..._dockTools,
        AppCopy.dockPrevious,
        AppCopy.dockNext,
      ];

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final visited = <String>[];
      for (var i = 0; i < expectedAll.length; i++) {
        await sendTab(tester);
        visited.add(focusedLabel(tester, reader, expectedAll)!);
      }
      expect(visited, expectedAll);
    },
  );

  testWidgets('animated focus reveal (reduceMotion: false) clears Dock', (
    tester,
  ) async {
    final reader = await openViewport(
      tester,
      screen: Screen.phone,
      reduceMotion: false,
    );
    final dockRect = tester.getRect(find.byKey(Dock.shapeKey));
    final opaqueTop = opaqueFadeTop(tester);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    for (final expected in _storyLabelsFor(reader)) {
      await sendTab(tester);
      expect(hasFocusRing(tester, reader, expected), isTrue);
      final controlRect = reader.place(expected);
      expect(controlRect.bottom, lessThan(dockRect.top));
      expect(controlRect.bottom, lessThan(opaqueTop));
    }
  });

  testWidgets('saved story PrivateField scrolls clear of Dock on keyboard '
      'focus', (tester) async {
    final reader = await openViewport(tester, screen: Screen.small);
    await reader.press(AppCopy.saveOff);
    await reader.scroll(-1000);

    final dockRect = tester.getRect(find.byKey(Dock.shapeKey));
    final opaqueTop = opaqueFadeTop(tester);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    FocusRing fieldRing() => tester.widget<FocusRing>(
      find.descendant(
        of: find.byType(PrivateField),
        matching: find.byType(FocusRing),
      ),
    );

    for (var i = 0; i < 12 && !fieldRing().isFocused; i++) {
      await sendTab(tester);
    }
    expect(fieldRing().isFocused, isTrue);
    final fieldRect = tester.getRect(find.byType(PrivateField));
    expect(fieldRect.bottom, lessThan(dockRect.top));
    expect(fieldRect.bottom, lessThan(opaqueTop));
  });

  testWidgets(
    'DockLayout.stacked at 3.1 text scale keeps story, DockRows, and Dock in '
    'order and clear of Dock',
    (tester) async {
      final reader = await Reader.open(
        tester,
        screen: Screen.small,
        textScale: 3.1,
      );
      await reader.turn();
      final expectedAll = [
        ..._storyLabelsFor(reader),
        AppCopy.dockPrevious,
        ..._dockTools,
        AppCopy.dockNext,
      ];
      final dockRect = tester.getRect(find.byKey(Dock.shapeKey));
      final opaqueTop = opaqueFadeTop(tester);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final visited = <String>[];
      for (var i = 0; i < expectedAll.length; i++) {
        await sendTab(tester);
        final label = focusedLabel(tester, reader, expectedAll);
        expect(label, isNotNull);
        visited.add(label!);
        if (label != AppCopy.dockNext) {
          final controlRect = reader.place(label);
          expect(controlRect.bottom, lessThan(dockRect.top));
          expect(controlRect.bottom, lessThan(opaqueTop));
        }
      }
      expect(visited, expectedAll);
    },
  );
}
