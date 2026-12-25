import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reader.dart';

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

  group('ReaderSheet FocusReveal', () {
    testWidgets(
      'Filter sheet scrolls every focused Pressable clear of the bottom fade',
      (tester) async {
        final reader = await Reader.open(tester, screen: Screen.small);
        await reader.press(AppCopy.dockFilter);
        final fade = tester.getRect(find.byKey(ReaderSheet.fadeKey));

        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        final counts = countFilterStories(sampleEdition.stories);
        final expectedLabels = [
          AppCopy.filterCount(AppCopy.filterAll, counts.all),
          AppCopy.filterCount(AppCopy.filterSaved, counts.saved),
          for (final topic in CancerTag.values)
            AppCopy.filterCount(topic.wire, counts.forTopic(topic)),
        ];

        for (final label in expectedLabels) {
          await sendTab(tester);
          expect(
            hasFocusRing(tester, reader, label),
            isTrue,
            reason:
                'Expected "$label" to be focused; primaryFocus='
                '${FocusManager.instance.primaryFocus?.debugLabel}',
          );
          final rect = reader.place(label);
          expect(
            rect.bottom,
            lessThanOrEqualTo(fade.top + 0.5),
            reason:
                '"$label" bottom (${rect.bottom}) overlapped sheet fade top '
                '(${fade.top})',
          );
        }
      },
    );

    testWidgets(
      'Comfort and About sheets scroll focused controls clear of the bottom '
      'fade with animations enabled',
      (tester) async {
        final reader = await Reader.open(
          tester,
          screen: Screen.small,
          reduceMotion: false,
        );

        for (final sheetButton in [AppCopy.dockComfort, AppCopy.dockAbout]) {
          await reader.press(sheetButton);
          final fade = tester.getRect(find.byKey(ReaderSheet.fadeKey));

          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();

          final pressables = tester
              .widgetList<Pressable>(
                find.descendant(
                  of: find.descendant(
                    of: find.byType(ReaderSheet),
                    matching: find.byType(SingleChildScrollView),
                  ),
                  matching: find.byType(Pressable),
                ),
              )
              .map((widget) => widget.label)
              .toList();

          expect(pressables, isNotEmpty, reason: sheetButton);
          for (final label in pressables) {
            await sendTab(tester);
            final rect = reader.place(label);
            expect(
              rect.bottom,
              lessThanOrEqualTo(fade.top + 0.5),
              reason:
                  '"$label" in $sheetButton bottom (${rect.bottom}) overlapped '
                  'sheet fade top (${fade.top})',
            );
          }

          await reader.press(AppCopy.sheetClose);
        }
      },
    );

    testWidgets(
      'Visit prep scrolls focused PrivateField clear of the bottom fade',
      (tester) async {
        final reader = await Reader.open(
          tester,
          screen: Screen.small,
          state: ReaderState(
            saved: [
              SavedStory(
                story: sampleEdition.stories[0],
                savedOn: sampleEdition.editionDate,
              ),
              SavedStory(
                story: sampleEdition.stories[1],
                savedOn: sampleEdition.editionDate,
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);
        final fade = tester.getRect(find.byKey(ReaderSheet.fadeKey));

        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        final noteField = find.byType(PrivateField).last;
        FocusRing noteRing() => tester.widget<FocusRing>(
          find.descendant(of: noteField, matching: find.byType(FocusRing)),
        );

        for (var i = 0; i < 20 && !noteRing().isFocused; i++) {
          await sendTab(tester);
        }
        expect(noteRing().isFocused, isTrue);

        final rect = tester.getRect(noteField);
        expect(
          rect.bottom,
          lessThanOrEqualTo(fade.top + 0.5),
          reason:
              'Visit note PrivateField bottom (${rect.bottom}) overlapped '
              'sheet fade top (${fade.top})',
        );
      },
    );
  });

  group('ReaderSheet keyboard dismissal', () {
    testWidgets(
      'dragging inside Visit prep dismisses active keyboard focus via onDrag',
      (tester) async {
        final reader = await Reader.open(
          tester,
          screen: Screen.small,
          state: ReaderState(
            saved: [
              SavedStory(
                story: sampleEdition.stories[0],
                savedOn: sampleEdition.editionDate,
              ),
              SavedStory(
                story: sampleEdition.stories[1],
                savedOn: sampleEdition.editionDate,
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);

        final scrollView = tester.widget<SingleChildScrollView>(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(
          scrollView.keyboardDismissBehavior,
          ScrollViewKeyboardDismissBehavior.onDrag,
        );

        final firstField = find
            .descendant(
              of: find.byType(ReaderSheet),
              matching: find.byType(CupertinoTextField),
            )
            .first;
        await tester.ensureVisible(firstField);
        await tester.tap(firstField);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>(),
          isNotNull,
        );

        await tester.drag(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.byType(SingleChildScrollView),
          ),
          const Offset(0, -180),
        );
        await tester.pumpAndSettle();

        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>(),
          isNull,
        );
        expect(find.byType(ReaderSheet), findsOneWidget);
      },
    );

    testWidgets(
      'Visit prep Done hides keyboard first and pops sheet on the second tap',
      (tester) async {
        final reader = await Reader.open(
          tester,
          screen: Screen.small,
          state: ReaderState(
            saved: [
              SavedStory(
                story: sampleEdition.stories[0],
                savedOn: sampleEdition.editionDate,
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);

        final firstField = find
            .descendant(
              of: find.byType(ReaderSheet),
              matching: find.byType(CupertinoTextField),
            )
            .first;
        await tester.ensureVisible(firstField);
        await tester.tap(firstField);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>(),
          isNotNull,
        );

        // First Done tap dismisses the keyboard / editable focus without
        // closing the sheet.
        await tester.tap(reader.button(AppCopy.sheetClose));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSheet), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>(),
          isNull,
        );

        // Second Done tap closes the sheet.
        await tester.tap(reader.button(AppCopy.sheetClose));
        await tester.pumpAndSettle();
        expect(find.byType(ReaderSheet), findsNothing);
      },
    );
  });

  group('EditionScreen DoneBar', () {
    testWidgets(
      'focusing story question swaps Dock for DoneBar and tapping Done '
      'restores Dock',
      (tester) async {
        final reader = await Reader.open(tester, screen: Screen.phone);
        await reader.press(AppCopy.saveOff);
        expect(find.byKey(Dock.shapeKey), findsOneWidget);
        expect(reader.button(AppCopy.sheetClose), findsNothing);

        final field = find.byType(CupertinoTextField);
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();

        expect(find.byKey(Dock.shapeKey), findsNothing);
        final doneButton = reader.button(AppCopy.sheetClose);
        expect(doneButton, findsOneWidget);
        expect(
          tester.getRect(doneButton).height,
          greaterThanOrEqualTo(ChairsideTokens.target.dockPrimary),
        );

        await tester.tap(doneButton);
        await tester.pumpAndSettle();

        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>(),
          isNull,
        );
        expect(reader.button(AppCopy.sheetClose), findsNothing);
        expect(find.byKey(Dock.shapeKey), findsOneWidget);
      },
    );

    for (final (screen, textScale) in const [
      (Screen.small, 3.1),
      (Screen.phone, 1.0),
      (Screen.tablet, 1.0),
    ]) {
      testWidgets(
        '${screen.name} at ${textScale}x: simulated keyboard insets position '
        'DoneBar above the keyboard without overflow',
        (tester) async {
          final reader = await Reader.open(
            tester,
            screen: screen,
            textScale: textScale,
            state: ReaderState(
              saved: [
                SavedStory(
                  story: sampleEdition.stories.first,
                  savedOn: sampleEdition.editionDate,
                ),
              ],
            ),
          );
          if (textScale > 2) {
            await reader.scroll(1500);
          }

          final field = find.byType(CupertinoTextField);
          await tester.ensureVisible(field);
          await tester.showKeyboard(field);
          tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          await tester.pumpAndSettle();

          expect(find.byKey(Dock.shapeKey), findsNothing);
          expect(find.byType(DoneBar), findsOneWidget);
          expect(find.byKey(DoneBar.fadeKey), findsOneWidget);

          final doneRect = reader.place(AppCopy.sheetClose);
          expect(
            doneRect.height,
            greaterThanOrEqualTo(ChairsideTokens.target.dockPrimary),
          );
          expect(
            doneRect.bottom,
            lessThanOrEqualTo(screen.size.height - 240),
            reason: '${screen.name} at ${textScale}x DoneBar overlapped inset',
          );

          await tester.tap(reader.button(AppCopy.sheetClose));
          tester.view.viewInsets = FakeViewPadding.zero;
          await tester.pumpAndSettle();

          expect(find.byType(DoneBar), findsNothing);
          expect(find.byKey(Dock.shapeKey), findsOneWidget);
        },
      );
    }

    testWidgets(
      'opening a ReaderSheet does not show EditionScreen DoneBar behind it',
      (tester) async {
        final reader = await Reader.open(
          tester,
          screen: Screen.phone,
          state: ReaderState(
            saved: [
              SavedStory(
                story: sampleEdition.stories[0],
                savedOn: sampleEdition.editionDate,
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);
        final field = find
            .descendant(
              of: find.byType(ReaderSheet),
              matching: find.byType(CupertinoTextField),
            )
            .first;
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();

        // Only the ReaderSheet's own DoneBar should exist, not EditionScreen's.
        expect(find.byType(DoneBar), findsOneWidget);
        expect(find.byKey(DoneBar.fadeKey), findsNothing);
      },
    );
  });

  testWidgets(
    'Reduce Motion jumps immediately on sheet focus reveal without animating',
    (tester) async {
      final reader = await Reader.open(
        tester,
        screen: Screen.small,
        reduceMotion: true,
      );
      await reader.press(AppCopy.dockFilter);
      final fade = tester.getRect(find.byKey(ReaderSheet.fadeKey));

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      // Tab down past the initial fold using single-frame pumps (no settling
      // needed because Reduce Motion jumps immediately).
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.pump();
      }

      final counts = countFilterStories(sampleEdition.stories);
      final label = AppCopy.filterCount(
        CancerTag.values[3].wire,
        counts.forTopic(CancerTag.values[3]),
      );
      expect(hasFocusRing(tester, reader, label), isTrue);
      expect(reader.place(label).bottom, lessThanOrEqualTo(fade.top + 0.5));
    },
  );
}
