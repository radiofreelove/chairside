import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reader.dart';

void main() {
  group('Filter', () {
    testWidgets('shows every topic and narrows the edition', (tester) async {
      final reader = await Reader.open(tester);
      await reader.turn(2);
      await reader.press(AppCopy.dockFilter);
      expect(find.text(AppCopy.filterTitle), findsOneWidget);
      for (final topic in CancerTag.values) {
        expect(reader.button(topic.wire), findsOneWidget);
      }
      await reader.press(CancerTag.lung.wire);
      await reader.press(AppCopy.sheetClose);

      final lung = [
        for (final story in sampleEdition.stories)
          if (story.cancerTag == CancerTag.lung) story,
      ];
      expect(find.text(lung.first.headline), findsOneWidget);
      expect(find.text(AppCopy.storyPosition(1, lung.length)), findsOneWidget);
    });

    testWidgets('lists everything, then saved stories, then the topics', (
      tester,
    ) async {
      final reader = await Reader.open(tester);
      await reader.press(AppCopy.dockFilter);
      final choices = tester.widgetList<Capsule>(
        find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(Capsule),
        ),
      );
      expect(choices.map((choice) => choice.label), [
        AppCopy.filterAll,
        AppCopy.filterSaved,
        for (final topic in CancerTag.values) topic.wire,
      ]);
    });

    testWidgets('one press shows everything again', (tester) async {
      final reader = await Reader.open(
        tester,
        state: const ReaderState(filter: StoryFilter(topics: {CancerTag.lung})),
      );
      await reader.press(AppCopy.dockFilter);
      await reader.press(AppCopy.filterAll);
      await reader.press(AppCopy.sheetClose);
      expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    });

    testWidgets('can show saved stories only', (tester) async {
      final reader = await Reader.open(tester);
      await reader.press(AppCopy.saveOff);
      await reader.press(AppCopy.dockFilter);
      await reader.press(AppCopy.filterSaved);
      await reader.press(AppCopy.sheetClose);
      expect(find.text(AppCopy.storyPosition(1, 1)), findsOneWidget);
    });
  });

  testWidgets('Comfort changes the look, the text, and the thumb side', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.dockComfort);
    await reader.press(AppCopy.lookEvening);
    await reader.press(AppCopy.textLargest);
    await reader.press(AppCopy.handLeft);
    await reader.press(AppCopy.sheetClose);
    expect(
      reader.controller.state.comfort,
      const ComfortPreferences(
        look: ReaderLook.evening,
        textSize: ComfortSize.largest,
        thumbSide: ThumbSide.left,
      ),
    );
    final theme = ReaderTheme.of(
      tester.element(find.byKey(StorySheet.headlineKey)),
    );
    expect(theme.palette, ChairsidePalette.evening);
    expect(theme.scale, closeTo(1.4, 1e-9));
  });

  group('Visit prep', () {
    testWidgets('is empty at first', (tester) async {
      final reader = await Reader.open(tester);
      await reader.press(AppCopy.dockVisitPrep);
      expect(find.text(AppCopy.visitEmpty), findsOneWidget);
    });

    testWidgets('holds saved stories, questions, and a note', (tester) async {
      final reader = await Reader.open(tester);
      final story = sampleEdition.stories.first;
      await reader.press(AppCopy.saveOff);
      await reader.press(AppCopy.dockVisitPrep);
      expect(
        find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.text(story.headline),
        ),
        findsOneWidget,
      );
      final fields = find.descendant(
        of: find.byType(ReaderSheet),
        matching: find.byType(CupertinoTextField),
      );
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.first, 'Could this help me?');
      await tester.ensureVisible(fields.last);
      await tester.enterText(fields.last, 'Bring the pill list.');
      await tester.pumpAndSettle();

      await reader.press(AppCopy.visitShare);
      await reader.press(AppCopy.visitPrint);
      final today = CalendarDate.parse('2027-01-15');
      expect(reader.device.shared, [
        formatVisitPrepPlainText(reader.controller.state, today: today),
      ]);
      expect(reader.device.shared.single, contains('Could this help me?'));
      expect(reader.device.shared.single, contains('Bring the pill list.'));
      expect(reader.device.printed, [
        formatVisitPrepPrintHtml(reader.controller.state, today: today),
      ]);

      await reader.press(AppCopy.visitRemove);
      expect(reader.controller.state.saved, isEmpty);
      expect(find.text(AppCopy.visitEmpty), findsOneWidget);
      expect(find.text(AppCopy.visitRemoved(story.headline)), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'visitEmpty');
    });

    testWidgets(
      'announces removals and moves focus to the next, previous, or empty item',
      (tester) async {
        final first = sampleEdition.stories[0];
        final second = sampleEdition.stories[1];
        final third = sampleEdition.stories[2];
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(story: first, savedOn: sampleEdition.editionDate),
              SavedStory(story: second, savedOn: sampleEdition.editionDate),
              SavedStory(story: third, savedOn: sampleEdition.editionDate),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);

        Future<void> removeStory(Story story) async {
          final button = find.bySemanticsLabel(
            AppCopy.visitRemoveStory(story.headline),
          );
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        await removeStory(first);
        expect(find.text(AppCopy.visitRemoved(first.headline)), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${second.id}',
        );

        await removeStory(third);
        expect(find.text(AppCopy.visitRemoved(third.headline)), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${second.id}',
        );

        await removeStory(second);
        expect(
          find.text(AppCopy.visitRemoved(second.headline)),
          findsOneWidget,
        );
        expect(find.text(AppCopy.visitEmpty), findsOneWidget);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'visitEmpty');
      },
    );

    testWidgets('warns about a story that was retracted', (tester) async {
      final reader = await Reader.open(
        tester,
        state: ReaderState(
          saved: [
            SavedStory(
              story: sampleEdition.stories.last,
              savedOn: CalendarDate.parse('2027-01-10'),
              isRetracted: true,
            ),
          ],
        ),
      );
      await reader.press(AppCopy.dockVisitPrep);
      expect(find.text(AppCopy.retractedSaved), findsOneWidget);
    });

    testWidgets(
      'Tab traversal in an empty sheet skips visitEmpty and shows a ring on '
      'every stop',
      (tester) async {
        final reader = await Reader.open(tester);
        await reader.press(AppCopy.dockVisitPrep);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        for (var i = 0; i < 8; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          final focused = FocusManager.instance.primaryFocus;
          expect(focused, isNotNull);
          expect(focused!.debugLabel, isNot('visitEmpty'));
          final rings = tester
              .widgetList<FocusRing>(
                find.descendant(
                  of: find.byType(ReaderSheet),
                  matching: find.byType(FocusRing),
                ),
              )
              .where((ring) => ring.isFocused);
          expect(rings, hasLength(1), reason: 'Tab $i (${focused.debugLabel})');
        }
      },
    );

    testWidgets(
      'Tab traversal in a populated sheet skips story headings and shows a '
      'ring on every stop',
      (tester) async {
        final first = sampleEdition.stories[0];
        final second = sampleEdition.stories[1];
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(story: first, savedOn: sampleEdition.editionDate),
              SavedStory(story: second, savedOn: sampleEdition.editionDate),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();

        for (var i = 0; i < 12; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          final focused = FocusManager.instance.primaryFocus;
          expect(focused, isNotNull);
          expect(focused!.debugLabel, isNot('story:${first.id}'));
          expect(focused.debugLabel, isNot('story:${second.id}'));
          final rings = tester
              .widgetList<FocusRing>(
                find.descendant(
                  of: find.byType(ReaderSheet),
                  matching: find.byType(FocusRing),
                ),
              )
              .where((ring) => ring.isFocused);
          expect(rings, hasLength(1), reason: 'Tab $i (${focused.debugLabel})');
        }
      },
    );

    testWidgets(
      'programmatic removal focus renders a FocusRing and clears it on Tab',
      (tester) async {
        final first = sampleEdition.stories[0];
        final second = sampleEdition.stories[1];
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(story: first, savedOn: sampleEdition.editionDate),
              SavedStory(story: second, savedOn: sampleEdition.editionDate),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);

        FocusRing ringForText(String text) => tester.widget<FocusRing>(
          find
              .ancestor(
                of: find.descendant(
                  of: find.byType(ReaderSheet),
                  matching: find.text(text),
                ),
                matching: find.byType(FocusRing),
              )
              .first,
        );

        CustomPaint paintForText(String text) => tester.widget<CustomPaint>(
          find
              .descendant(
                of: find
                    .ancestor(
                      of: find.descendant(
                        of: find.byType(ReaderSheet),
                        matching: find.text(text),
                      ),
                      matching: find.byType(FocusRing),
                    )
                    .first,
                matching: find.byType(CustomPaint),
              )
              .first,
        );

        Future<void> removeStory(Story story) async {
          final button = find.bySemanticsLabel(
            AppCopy.visitRemoveStory(story.headline),
          );
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        await removeStory(first);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${second.id}',
        );
        expect(ringForText(second.headline).isFocused, isTrue);
        expect(paintForText(second.headline).foregroundPainter, isNotNull);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          isNot('story:${second.id}'),
        );
        expect(ringForText(second.headline).isFocused, isFalse);
        expect(paintForText(second.headline).foregroundPainter, isNull);

        await removeStory(second);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'visitEmpty');
        expect(ringForText(AppCopy.visitEmpty).isFocused, isTrue);
        expect(paintForText(AppCopy.visitEmpty).foregroundPainter, isNotNull);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          isNot('visitEmpty'),
        );
        expect(ringForText(AppCopy.visitEmpty).isFocused, isFalse);
        expect(paintForText(AppCopy.visitEmpty).foregroundPainter, isNull);
      },
    );
  });

  testWidgets('About says what Chairside is and opens the longer pages', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.dockAbout);
    for (final words in [
      AppCopy.aboutTitle,
      AppCopy.aboutWhat,
      AppCopy.aboutMethod,
      AppCopy.aboutPeople,
      AppCopy.aboutPrivacy,
      AppCopy.aboutReminder,
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
    for (final link in [
      AppCopy.aboutMethodLink,
      AppCopy.aboutCorrectionsLink,
      AppCopy.aboutPrivacyLink,
      AppCopy.aboutReport,
    ]) {
      await reader.press(link);
    }
    expect(reader.device.opened, [
      AppLinks.methodUrl,
      AppLinks.correctionsUrl,
      AppLinks.privacyUrl,
      'mailto:${AppLinks.reportEmail}',
    ]);
  });

  testWidgets('a long sheet fades out above Done, and its last words do not', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.dockFilter);
    final done = reader.place(AppCopy.sheetClose);
    final fade = tester.getRect(find.byKey(ReaderSheet.fadeKey));
    expect(done.top - fade.bottom, 8);
    // It leaves the outline of the sheet alone.
    final sheet = tester.getRect(find.byKey(ReaderSheet.shapeKey));
    expect(fade.left - sheet.left, 4);
    expect(sheet.right - fade.right, 4);
    final box = tester.widget<DecoratedBox>(find.byKey(ReaderSheet.fadeKey));
    final gradient = (box.decoration as BoxDecoration).gradient!;
    expect(gradient.colors.first.a, 0);
    expect(gradient.colors.last, ChairsidePalette.daylight.card);

    await tester.drag(
      find.descendant(
        of: find.byType(ReaderSheet),
        matching: find.byType(SingleChildScrollView),
      ),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    final last = reader.place(CancerTag.values.last.wire);
    expect(last.bottom, lessThanOrEqualTo(fade.top));
  });

  testWidgets('a low sheet has room for the next larger text size', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    for (final button in [AppCopy.dockComfort, AppCopy.dockVisitPrep]) {
      await reader.press(button);
      final sheet = tester.getRect(find.byKey(ReaderSheet.shapeKey));
      final words = tester.getRect(
        find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      expect(words.top, sheet.top, reason: button);
      final end = reader.place(AppCopy.sheetClose).top - 8;
      expect(end - sheet.top, closeTo(words.height * 1.125, 0.01));
      await reader.press(AppCopy.sheetClose);
    }
  });

  testWidgets('a sheet leaves the place in the edition in sight, and closes '
      'from the bottom, from outside, or with Escape', (tester) async {
    final reader = await Reader.open(tester, screen: Screen.small);
    Future<Rect> open() async {
      await reader.press(AppCopy.dockAbout);
      return tester.getRect(find.byKey(ReaderSheet.shapeKey));
    }

    final sheet = await open();
    expect(sheet.top, greaterThanOrEqualTo(72));
    final done = reader.place(AppCopy.sheetClose);
    expect(done.height, greaterThanOrEqualTo(56));
    expect(done.bottom, lessThanOrEqualTo(568 - 8));
    await reader.press(AppCopy.sheetClose);
    expect(find.byType(ReaderSheet), findsNothing);

    await open();
    await tester.tapAt(const Offset(160, 30));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSheet), findsNothing);

    await open();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSheet), findsNothing);
  });
}
