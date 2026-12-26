import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:chairside_flutter/ui/sheets.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fit.dart';
import 'support/reader.dart';

Future<void> _removeStory(WidgetTester tester, Story story) async {
  final button = find.bySemanticsLabel(
    AppCopy.visitRemoveStory(story.headline),
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  group('Filter', () {
    testWidgets('shows every topic with counts and narrows the edition', (
      tester,
    ) async {
      final reader = await Reader.open(tester);
      final counts = countFilterStories(sampleEdition.stories);
      await reader.turn(2);
      await reader.press(AppCopy.dockFilter);
      expect(find.text(AppCopy.filterTitle), findsOneWidget);
      expect(reader.button(AppCopy.filterDone(6)), findsOneWidget);
      for (final topic in CancerTag.values) {
        expect(
          reader.button(
            AppCopy.filterCount(topic.wire, counts.forTopic(topic)),
          ),
          findsOneWidget,
        );
      }
      final lungCount = counts.forTopic(CancerTag.lung);
      await reader.press(AppCopy.filterCount(CancerTag.lung.wire, lungCount));
      expect(reader.button(AppCopy.filterDone(lungCount)), findsOneWidget);
      await reader.press(AppCopy.filterDone(lungCount));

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
      final counts = countFilterStories(sampleEdition.stories);
      await reader.press(AppCopy.dockFilter);
      final choices = tester.widgetList<Capsule>(
        find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(Capsule),
        ),
      );
      expect(choices.map((choice) => choice.label), [
        AppCopy.filterCount(AppCopy.filterAll, counts.all),
        AppCopy.filterCount(AppCopy.filterSaved, counts.saved),
        for (final topic in CancerTag.values)
          AppCopy.filterCount(topic.wire, counts.forTopic(topic)),
      ]);
    });

    testWidgets('one press shows everything again', (tester) async {
      final reader = await Reader.open(
        tester,
        state: const ReaderState(filter: StoryFilter(topics: {CancerTag.lung})),
      );
      await reader.press(AppCopy.dockFilterCount(1));
      expect(reader.button(AppCopy.filterDone(1)), findsOneWidget);
      await reader.press(AppCopy.filterCount(AppCopy.filterAll, 6));
      expect(reader.button(AppCopy.filterDone(6)), findsOneWidget);
      await reader.press(AppCopy.filterDone(6));
      expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    });

    testWidgets('can show saved stories only', (tester) async {
      final reader = await Reader.open(tester);
      await reader.press(AppCopy.saveOff);
      await reader.press(AppCopy.dockFilter);
      await reader.press(AppCopy.filterCount(AppCopy.filterSaved, 1));
      expect(reader.button(AppCopy.filterDone(1)), findsOneWidget);
      await reader.press(AppCopy.filterDone(1));
      expect(find.text(AppCopy.storyPosition(1, 1)), findsOneWidget);
    });

    testWidgets('uses saved-scope zero copy when Saved is empty', (
      tester,
    ) async {
      final reader = await Reader.open(tester);
      await reader.press(AppCopy.dockFilter);
      await reader.press(AppCopy.filterCount(AppCopy.filterSaved, 0));
      expect(
        reader.button(AppCopy.filterDone(0, savedOnly: true)),
        findsOneWidget,
      );
      expect(reader.button(AppCopy.filterDoneZero), findsNothing);
      await reader.press(AppCopy.filterDoneSavedZero);
      expect(find.text(AppCopy.visitEmpty), findsOneWidget);
    });

    testWidgets(
      'deduplicates supportive care overlap on Done and keeps zero-story topics interactive',
      (tester) async {
        final reader = await Reader.open(tester);
        await reader.press(AppCopy.dockFilter);

        // Breast has 1 story (which is also supportive care); Supportive Care has 3.
        // Selecting both yields 3 unique stories, not 4.
        await reader.press(AppCopy.filterCount(CancerTag.breast.wire, 1));
        expect(reader.button(AppCopy.filterDone(1)), findsOneWidget);
        await reader.press(
          AppCopy.filterCount(CancerTag.supportiveCare.wire, 3),
        );
        expect(reader.button(AppCopy.filterDone(3)), findsOneWidget);

        // Deselect both and select a zero-story topic.
        await reader.press(AppCopy.filterCount(CancerTag.breast.wire, 1));
        await reader.press(
          AppCopy.filterCount(CancerTag.supportiveCare.wire, 3),
        );
        await reader.press(AppCopy.filterCount(CancerTag.sarcoma.wire, 0));
        expect(reader.controller.state.filter.topics, const {
          CancerTag.sarcoma,
        });
        expect(reader.button(AppCopy.filterDone(0)), findsOneWidget);
        await reader.press(AppCopy.filterDone(0));
        expect(find.text(AppCopy.filterEmpty), findsOneWidget);
      },
    );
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

    testWidgets(
      'shows visit note limit, live count, and clears trim notice below limit',
      (tester) async {
        final reader = await Reader.open(tester);
        await reader.press(AppCopy.dockVisitPrep);

        expect(find.text(AppCopy.visitNoteLabel), findsOneWidget);
        expect(
          find.text(AppCopy.questionCount(0, limit: maxVisitNoteLength)),
          findsOneWidget,
        );
        expect(
          find.text(AppCopy.textTrimmed(maxVisitNoteLength)),
          findsNothing,
        );

        final field = find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(CupertinoTextField),
        );

        // Line-ending normalization under the limit does not show a trim notice.
        await tester.enterText(field, 'First line\r\nSecond line');
        await tester.pumpAndSettle();
        expect(
          find.text(AppCopy.questionCount(22, limit: maxVisitNoteLength)),
          findsOneWidget,
        );
        expect(
          find.text(AppCopy.textTrimmed(maxVisitNoteLength)),
          findsNothing,
        );

        // Reaching the exact limit does not show a trim notice.
        final atLimit = 'a' * maxVisitNoteLength;
        await tester.enterText(field, atLimit);
        await tester.pumpAndSettle();
        expect(
          find.text(
            AppCopy.questionCount(
              maxVisitNoteLength,
              limit: maxVisitNoteLength,
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.text(AppCopy.textTrimmed(maxVisitNoteLength)),
          findsNothing,
        );

        // Typing or pasting past the limit trims and shows an attention notice.
        await tester.enterText(field, '${atLimit}extra');
        await tester.pumpAndSettle();
        expect(
          reader.controller.state.visitNote.runes.length,
          maxVisitNoteLength,
        );
        final noticeFinder = find.text(AppCopy.textTrimmed(maxVisitNoteLength));
        expect(noticeFinder, findsOneWidget);
        final noticeText = tester.widget<Text>(noticeFinder);
        expect(
          noticeText.style?.color,
          ChairsidePalette.daylight.accentAttention,
        );

        // Editing below the limit clears the trim notice.
        await tester.enterText(field, 'a' * (maxVisitNoteLength - 1));
        await tester.pumpAndSettle();
        expect(
          find.text(
            AppCopy.questionCount(
              maxVisitNoteLength - 1,
              limit: maxVisitNoteLength,
            ),
          ),
          findsOneWidget,
        );
        expect(noticeFinder, findsNothing);
      },
    );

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
      expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
      expect(reader.controller.state.saved, hasLength(1));
      await reader.press(AppCopy.visitKeepSaved);
      expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsNothing);
      expect(reader.controller.state.saved, hasLength(1));

      await reader.press(AppCopy.visitRemove);
      await reader.press(AppCopy.visitConfirmRemove);
      expect(reader.controller.state.saved, isEmpty);
      expect(find.text(AppCopy.visitEmpty), findsOneWidget);
      expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
      expect(reader.button(AppCopy.visitUndo), findsOneWidget);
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

        await _removeStory(tester, first);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${second.id}',
        );

        await _removeStory(tester, third);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${second.id}',
        );

        await _removeStory(tester, second);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        expect(find.text(AppCopy.visitEmpty), findsOneWidget);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'visitEmpty');
      },
    );

    testWidgets(
      'confirms prior-edition removal and restores exact snapshot on Undo',
      (tester) async {
        final priorStory = Story.fromJson({
          ...sampleEdition.stories.first.toJson(),
          'id': '7d3f6f0e-0000-4000-8000-0000000000bb',
        });
        final savedOn = CalendarDate.parse('2027-01-10');
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(
                story: priorStory,
                savedOn: savedOn,
                isRetracted: true,
              ),
              SavedStory(
                story: sampleEdition.stories.last,
                savedOn: sampleEdition.editionDate,
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrepCount(1));

        final removePrior = find.bySemanticsLabel(
          AppCopy.visitRemoveStory(priorStory.headline),
        );
        await tester.ensureVisible(removePrior);
        await tester.pumpAndSettle();
        await tester.tap(removePrior);
        await tester.pumpAndSettle();

        expect(find.text(AppCopy.visitRemoveConfirmPrior), findsOneWidget);
        expect(reader.controller.state.saved, hasLength(2));

        await reader.press(AppCopy.visitConfirmRemove);
        expect(reader.controller.state.saved, hasLength(1));
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        await reader.press(AppCopy.visitUndo);
        expect(reader.controller.state.saved, hasLength(2));
        expect(reader.controller.state.saved.first.story.id, priorStory.id);
        expect(reader.controller.state.saved.first.savedOn, savedOn);
        expect(reader.controller.state.saved.first.isRetracted, isTrue);
        expect(find.text(AppCopy.visitUndoNotice), findsNothing);
      },
    );

    testWidgets(
      'hands focus to Keep saved, back to Remove, and to restored heading on '
      'Undo with restoration announcement',
      (tester) async {
        final story = sampleEdition.stories.first;
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(
                story: story,
                savedOn: sampleEdition.editionDate,
                question: 'Could this help me?',
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);

        await reader.press(AppCopy.visitRemove);
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'keep:${story.id}',
        );

        await reader.press(AppCopy.visitKeepSaved);
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'remove:${story.id}',
        );

        await reader.press(AppCopy.visitRemove);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'keep:${story.id}',
        );
        await reader.press(AppCopy.visitConfirmRemove);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'visitEmpty');

        tester.takeAnnouncements();
        await reader.press(AppCopy.visitUndo);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${story.id}',
        );
        expect(
          tester.takeAnnouncements(),
          contains(
            isAccessibilityAnnouncement(AppCopy.visitRestored(story.headline)),
          ),
        );
      },
    );

    testWidgets(
      'StorySheet hands focus to Keep saved and restores focus to save button '
      'on cancel, confirm, and Undo with announcement',
      (tester) async {
        final story = sampleEdition.stories.first;
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(
                story: story,
                savedOn: sampleEdition.editionDate,
                question: 'Could this help me?',
              ),
            ],
          ),
        );

        await reader.press(AppCopy.saveOn);
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'storyKeepSaved',
        );

        await reader.press(AppCopy.visitKeepSaved);
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsNothing);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'storySave');

        await reader.press(AppCopy.saveOn);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'storyKeepSaved',
        );
        await reader.press(AppCopy.visitConfirmRemove);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'storySave');

        tester.takeAnnouncements();
        await reader.press(AppCopy.visitUndo);
        expect(find.text(AppCopy.visitUndoNotice), findsNothing);
        expect(FocusManager.instance.primaryFocus?.debugLabel, 'storySave');
        expect(
          tester.takeAnnouncements(),
          contains(
            isAccessibilityAnnouncement(AppCopy.visitRestored(story.headline)),
          ),
        );
      },
    );

    testWidgets('clears the undo bar when Visit prep closes', (tester) async {
      final reader = await Reader.open(tester);
      await reader.press(AppCopy.saveOff);
      await reader.press(AppCopy.dockVisitPrep);
      await reader.press(AppCopy.visitRemove);
      expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

      await reader.press(AppCopy.sheetClose);
      expect(reader.controller.lastRemoved, isNull);
      expect(find.text(AppCopy.visitUndoNotice), findsNothing);
    });

    testWidgets(
      'hands off focus to Keep saved on confirmation open and returns to '
      'Remove on cancel',
      (tester) async {
        final story = sampleEdition.stories.first;
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(
                story: story,
                savedOn: sampleEdition.editionDate,
                question: 'Could this apply to my stage?',
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);

        await reader.press(AppCopy.visitRemove);
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'keep:${story.id}',
        );

        await reader.press(AppCopy.visitKeepSaved);
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsNothing);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'remove:${story.id}',
        );
      },
    );

    testWidgets(
      'pins UndoRemovalBar above Done in the viewport when removing from the '
      'bottom of a long list, including at 320x568 and 3.1x text scale',
      (tester) async {
        for (final (screen, scale) in [
          (Screen.phone, 1.0),
          (Screen.small, 3.1),
        ]) {
          final reader = await Reader.open(
            tester,
            screen: screen,
            textScale: scale,
            state: ReaderState(
              saved: [
                for (final story in sampleEdition.stories.take(4))
                  SavedStory(story: story, savedOn: sampleEdition.editionDate),
              ],
            ),
          );
          await reader.scroll(20000);
          await reader.press(AppCopy.dockVisitPrep);
          final last = sampleEdition.stories[3];
          final removeLast = find.bySemanticsLabel(
            AppCopy.visitRemoveStory(last.headline),
          );
          await tester.scrollUntilVisible(
            removeLast,
            250,
            maxScrolls: 200,
            scrollable: find
                .descendant(
                  of: find.byType(ReaderSheet),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await Scrollable.ensureVisible(
            tester.element(removeLast),
            alignment: 0.5,
          );
          await tester.pumpAndSettle();
          await tester.tap(removeLast);
          await tester.pumpAndSettle();

          final undoBar = tester.getRect(find.byType(UndoRemovalBar));
          final done = reader.place(AppCopy.sheetClose);
          expect(undoBar.top, greaterThanOrEqualTo(0));
          expect(undoBar.bottom, lessThanOrEqualTo(done.top - 8 + 0.01));
          expect(done.bottom, lessThanOrEqualTo(screen.size.height + 0.01));
          expectEverythingFits(tester, screen);
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets(
      'opening and closing Visit prep preserves a pending story-page undo',
      (tester) async {
        final reader = await Reader.open(tester);
        await reader.press(AppCopy.saveOff);
        await reader.press(AppCopy.saveOn);
        expect(reader.controller.lastRemoved?.origin, RemovalOrigin.story);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        await reader.press(AppCopy.dockVisitPrep);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        await reader.press(AppCopy.sheetClose);

        expect(reader.controller.lastRemoved?.origin, RemovalOrigin.story);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        await reader.press(AppCopy.visitUndo);
        expect(reader.controller.state.saved, hasLength(1));
        expect(reader.controller.lastRemoved, isNull);
      },
    );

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

        await _removeStory(tester, first);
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

        await _removeStory(tester, second);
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
      await reader.press(AppCopy.dockVisitPrepCount(1));
      expect(find.text(AppCopy.retractedSaved), findsOneWidget);
    });

    testWidgets('omits retracted stories from share and print and says so', (
      tester,
    ) async {
      final retracted = sampleEdition.stories[0];
      final active = sampleEdition.stories[1];
      final reader = await Reader.open(
        tester,
        state: ReaderState(
          saved: [
            SavedStory(
              story: retracted,
              savedOn: CalendarDate.parse('2027-01-10'),
              question: 'Old question?',
              isRetracted: true,
            ),
            SavedStory(
              story: active,
              savedOn: CalendarDate.parse('2027-01-15'),
              question: 'Still active?',
            ),
          ],
        ),
      );
      await reader.press(AppCopy.dockVisitPrepCount(1));
      expect(
        find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.text(AppCopy.retractedSaved),
        ),
        findsOneWidget,
      );
      expect(find.text(AppCopy.visitRetractedExcluded), findsOneWidget);
      expect(
        find.bySemanticsLabel(AppCopy.visitRemoveStory(retracted.headline)),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(AppCopy.visitQuestionLabel(retracted.headline)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.text(AppCopy.retractedQuestionLabel),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.text('Old question?'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(AppCopy.visitQuestionLabel(active.headline)),
        findsOneWidget,
      );

      final noteRect = tester.getRect(
        find.text(AppCopy.visitRetractedExcluded),
      );
      final shareRect = reader.place(AppCopy.visitShare);
      expect(noteRect.bottom, lessThanOrEqualTo(shareRect.top));

      await reader.press(AppCopy.visitShare);
      await reader.press(AppCopy.visitPrint);
      expect(reader.device.shared.single, contains('1. ${active.headline}'));
      expect(reader.device.shared.single, contains('Still active?'));
      expect(reader.device.shared.single, isNot(contains(retracted.headline)));
      expect(reader.device.shared.single, isNot(contains('Old question?')));
      expect(reader.device.printed.single, contains('1. ${active.headline}'));
      expect(reader.device.printed.single, isNot(contains(retracted.headline)));
    });

    testWidgets(
      'shows exclusion notice and hides share/print when only retracted '
      'stories remain without a note, and locks retracted story questions',
      (tester) async {
        final retracted = sampleEdition.stories.last;
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(
                story: retracted,
                savedOn: CalendarDate.parse('2027-01-10'),
                isRetracted: true,
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrepCount(1));
        expect(find.text(AppCopy.retractedSaved), findsOneWidget);
        expect(find.text(AppCopy.visitRetractedOnly), findsOneWidget);
        expect(find.text(AppCopy.visitRetractedExcluded), findsNothing);
        expect(find.text(AppCopy.retractedQuestionLabel), findsNothing);
        expect(reader.button(AppCopy.visitShare), findsNothing);
        expect(reader.button(AppCopy.visitPrint), findsNothing);

        // Only the general visit note field is editable; the retracted story
        // has no question field.
        final noteField = find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(CupertinoTextField),
        );
        expect(noteField, findsOneWidget);
        await tester.ensureVisible(noteField);
        await tester.enterText(noteField, 'Ask about lab timing.');
        await tester.pumpAndSettle();

        expect(find.text(AppCopy.visitRetractedOnly), findsNothing);
        expect(find.text(AppCopy.visitRetractedExcluded), findsOneWidget);
        expect(reader.button(AppCopy.visitShare), findsOneWidget);
        expect(reader.button(AppCopy.visitPrint), findsOneWidget);

        await reader.press(AppCopy.visitShare);
        expect(reader.device.shared.single, contains('Ask about lab timing.'));
        expect(
          reader.device.shared.single,
          isNot(contains(retracted.headline)),
        );
      },
    );

    testWidgets(
      'shows read-only saved question on retracted card, preserves removal '
      'confirmation, and fits at 320x568 with 3.1x text scale',
      (tester) async {
        final retracted = sampleEdition.stories.first;
        final reader = await Reader.open(
          tester,
          screen: Screen.small,
          textScale: 3.1,
          state: ReaderState(
            saved: [
              SavedStory(
                story: retracted,
                savedOn: sampleEdition.editionDate,
                question: 'Could this fit my current infusion schedule?',
                isRetracted: true,
              ),
            ],
          ),
        );
        await reader.scroll(20000);
        await reader.press(AppCopy.dockVisitPrepCount(1));
        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.text(AppCopy.retractedSaved),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.text(AppCopy.retractedQuestionLabel),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.text('Could this fit my current infusion schedule?'),
          ),
          findsOneWidget,
        );
        expect(find.text(AppCopy.visitRetractedOnly), findsOneWidget);
        expect(reader.button(AppCopy.visitShare), findsNothing);
        expect(reader.button(AppCopy.visitPrint), findsNothing);
        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.byType(CupertinoTextField),
          ),
          findsOneWidget,
        );
        expectEverythingFits(tester, Screen.small);

        final removeButton = find.bySemanticsLabel(
          AppCopy.visitRemoveStory(retracted.headline),
        );
        await tester.ensureVisible(removeButton);
        await tester.pumpAndSettle();
        await tester.tap(removeButton);
        await tester.pumpAndSettle();
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
        expect(reader.controller.state.saved, hasLength(1));
      },
    );

    testWidgets(
      'shows saved date, clinical citation, correction note, and opens source',
      (tester) async {
        final corrected = sampleEdition.stories.first.withCorrection(
          note: 'Updated follow-up window to 36 months.',
          updatedAt: DateTime.utc(2027, 1, 16),
        );
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            saved: [
              SavedStory(
                story: corrected,
                savedOn: CalendarDate.parse('2027-01-10'),
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);
        expect(
          find.text(
            '${corrected.badgeLine}\u00A0· '
            '${AppCopy.visitSaved('10 January 2027')}',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            formatSourceCitation(
              corrected.primarySource,
              nonBreakingDots: true,
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Updated follow-up window to 36 months.'),
          findsOneWidget,
        );
        await reader.press(AppCopy.sourceLink);
        expect(reader.device.opened, [corrected.primarySource.url]);
      },
    );

    testWidgets('Read story dismisses Visit prep and jumps in current deck or switches '
        'to Saved for earlier editions', (tester) async {
      final target = sampleEdition.stories[3];
      final earlier = Story.fromJson(
        sampleEdition.stories.last.toJson()
          ..['id'] = '7d3f6f0e-0000-4000-8000-0000000000bb'
          ..['headline'] = 'Earlier edition saved study headline.',
      );
      final reader = await Reader.open(
        tester,
        state: ReaderState(
          saved: [
            SavedStory(story: target, savedOn: sampleEdition.editionDate),
            SavedStory(
              story: earlier,
              savedOn: CalendarDate.parse('2027-01-10'),
            ),
          ],
        ),
      );

      // Story is in the current visible deck: keeps All filter and lands on it.
      await reader.press(AppCopy.dockVisitPrep);
      final readTarget = find.bySemanticsLabel(
        AppCopy.visitReadStoryLabel(target.headline),
      );
      await tester.ensureVisible(readTarget);
      await tester.tap(readTarget);
      await tester.pumpAndSettle();
      expect(find.byType(ReaderSheet), findsNothing);
      expect(reader.controller.state.filter.isEverything, isTrue);
      expect(reader.controller.deck.index, 3);
      expect(find.text(target.headline), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'page');

      // Story is from an earlier edition: switches to Saved and lands on it.
      await reader.press(AppCopy.dockVisitPrep);
      final readEarlier = find.bySemanticsLabel(
        AppCopy.visitReadStoryLabel(earlier.headline),
      );
      await tester.ensureVisible(readEarlier);
      await tester.tap(readEarlier);
      await tester.pumpAndSettle();
      expect(find.byType(ReaderSheet), findsNothing);
      expect(reader.controller.state.filter.savedOnly, isTrue);
      expect(find.text(earlier.headline), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'page');
    });

    testWidgets(
      'lazily builds large saved lists and keeps undo, confirmation, and focus '
      'handoff intact',
      (tester) async {
        final baseJson = sampleEdition.stories.first.toJson();
        final saved = [
          SavedStory(
            story: sampleEdition.stories[0],
            savedOn: sampleEdition.editionDate,
          ),
          SavedStory(
            story: sampleEdition.stories[1],
            savedOn: sampleEdition.editionDate,
            question: 'Ask about side effects?',
          ),
          for (var i = 2; i < 25; i++)
            SavedStory(
              story: Story.fromJson({
                ...baseJson,
                'id':
                    '7d3f6f0e-0000-4000-8000-'
                    '${(i + 1).toString().padLeft(12, '0')}',
                'headline': 'Saved study number ${i + 1} headline.',
              }),
              savedOn: sampleEdition.editionDate,
            ),
        ];
        final reader = await Reader.open(
          tester,
          state: ReaderState(saved: saved),
        );
        await reader.press(AppCopy.dockVisitPrep);

        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.byType(ListView),
          ),
          findsOneWidget,
        );
        final builtHeadlines = find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(WholeWords),
        );
        // Only the sheet title and the visible/cached cards build up front.
        expect(builtHeadlines.evaluate().length, lessThan(10));
        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.text(saved.first.story.headline),
          ),
          findsOneWidget,
        );
        expect(find.text(saved.last.story.headline), findsNothing);

        // Removing the first card moves focus to the second and exposes Undo at
        // the top of the sheet.
        final removeFirst = find.bySemanticsLabel(
          AppCopy.visitRemoveStory(saved[0].story.headline),
        );
        await tester.ensureVisible(removeFirst);
        await tester.pumpAndSettle();
        await tester.tap(removeFirst);
        await tester.pumpAndSettle();
        expect(reader.controller.state.saved, hasLength(24));
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${saved[1].story.id}',
        );
        final sheetScrollable = find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.drag(find.byType(ListView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        // Removing a card with a question asks for inline confirmation.
        final removeSecond = find.bySemanticsLabel(
          AppCopy.visitRemoveStory(saved[1].story.headline),
        );
        await Scrollable.ensureVisible(
          tester.element(removeSecond),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        await tester.tap(removeSecond);
        await tester.pumpAndSettle();
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
        await reader.press(AppCopy.visitConfirmRemove);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${saved[2].story.id}',
        );

        // Scrolling down lazily materializes the last saved card.
        await tester.scrollUntilVisible(
          find.text(saved.last.story.headline),
          600,
          scrollable: sheetScrollable,
        );
        expect(find.text(saved.last.story.headline), findsOneWidget);
      },
    );

    testWidgets(
      'keeps natural height sizing with spare room for a single saved story',
      (tester) async {
        final reader = await Reader.open(
          tester,
          screen: Screen.tablet,
          state: ReaderState(
            saved: [
              SavedStory(
                story: sampleEdition.stories.first,
                savedOn: sampleEdition.editionDate,
              ),
            ],
          ),
        );
        await reader.press(AppCopy.dockVisitPrep);
        final sheet = tester.getRect(find.byKey(ReaderSheet.shapeKey));
        final words = tester.getRect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(words.top, sheet.top);
        final end = reader.place(AppCopy.sheetClose).top - 8;
        expect(end - sheet.top, closeTo(words.height * 1.125, 0.01));
      },
    );

    testWidgets(
      'preserves focus handoff and undo bar when dropping from lazy to eager',
      (tester) async {
        final saved = [
          for (final story in sampleEdition.stories.take(4))
            SavedStory(story: story, savedOn: sampleEdition.editionDate),
        ];
        final reader = await Reader.open(
          tester,
          state: ReaderState(saved: saved),
        );
        await reader.press(AppCopy.dockVisitPrep);
        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.byType(ListView),
          ),
          findsOneWidget,
        );

        final removeFirst = find.bySemanticsLabel(
          AppCopy.visitRemoveStory(saved[0].story.headline),
        );
        await tester.ensureVisible(removeFirst);
        await tester.pumpAndSettle();
        await tester.tap(removeFirst);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(ReaderSheet),
            matching: find.byType(SingleChildScrollView),
          ),
          findsOneWidget,
        );
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'story:${saved[1].story.id}',
        );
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
    final done = reader.place(AppCopy.filterDone(6));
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
    final counts = countFilterStories(sampleEdition.stories);
    final lastTag = CancerTag.values.last;
    final last = reader.place(
      AppCopy.filterCount(lastTag.wire, counts.forTopic(lastTag)),
    );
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

  testWidgets(
    'opening any modal sheet pauses active speech and leaves it paused on close',
    (tester) async {
      final reader = await Reader.open(tester);
      final story = sampleEdition.stories.first;
      final sheets = <(String, String)>[
        (story.glossary.first.term, AppCopy.sheetClose),
        (AppCopy.dockVisitPrep, AppCopy.sheetClose),
        (AppCopy.dockFilter, AppCopy.filterDone(6)),
        (AppCopy.dockComfort, AppCopy.sheetClose),
        (AppCopy.dockAbout, AppCopy.sheetClose),
      ];

      await reader.press(AppCopy.listenOff);
      expect(reader.controller.isSpeaking(story.id), isTrue);

      for (final (index, (openLabel, closeLabel)) in sheets.indexed) {
        await reader.press(openLabel);
        expect(find.byType(ReaderSheet), findsOneWidget, reason: openLabel);
        expect(reader.controller.isPaused(story.id), isTrue, reason: openLabel);
        expect(reader.device.isPaused, isTrue, reason: openLabel);
        expect(reader.device.pauses, index + 1, reason: openLabel);
        expect(reader.device.resumes, index, reason: openLabel);

        await reader.press(closeLabel);
        expect(find.byType(ReaderSheet), findsNothing, reason: openLabel);
        expect(reader.controller.isPaused(story.id), isTrue, reason: openLabel);
        expect(reader.device.isPaused, isTrue, reason: openLabel);
        expect(reader.device.resumes, index, reason: openLabel);
        expect(
          reader.button(AppCopy.listenResume),
          findsOneWidget,
          reason: openLabel,
        );
        expect(
          reader.button(AppCopy.listenOn),
          findsOneWidget,
          reason: openLabel,
        );

        await reader.press(AppCopy.listenResume);
        expect(
          reader.controller.isSpeaking(story.id),
          isTrue,
          reason: openLabel,
        );
        expect(reader.device.resumes, index + 1, reason: openLabel);
      }
    },
  );
}
