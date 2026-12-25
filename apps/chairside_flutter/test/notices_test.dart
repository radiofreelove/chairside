import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/contrast.dart';
import 'support/fit.dart';
import 'support/reader.dart';

void main() {
  Future<Never> noConnection() async => throw const NoConnectionException();

  testWidgets('without a connection and without an edition it says so', (
    tester,
  ) async {
    final reader = await Reader.open(tester, fetch: noConnection);
    expect(find.text(AppCopy.offlineEmpty), findsOneWidget);
    expect(reader.button(AppCopy.retry), findsOneWidget);
    // Nothing leads anywhere yet, and nothing pretends to be a story.
    expect(reader.button(AppCopy.dockNext), findsNothing);
    expect(reader.button(AppCopy.dockTop), findsNothing);
    expect(find.byKey(StorySheet.headlineKey), findsNothing);
    expect(reader.button(AppCopy.dockVisitPrep), findsOneWidget);
  });

  testWidgets('a second try brings the edition', (tester) async {
    var isOnline = false;
    final reader = await Reader.open(
      tester,
      fetch: () => isOnline ? signed(sampleEdition) : noConnection(),
    );
    isOnline = true;
    await tester.runAsync(() async {
      await tester.tap(reader.button(AppCopy.retry));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text(AppCopy.offlineEmpty), findsNothing);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
  });

  testWidgets('a changed file is refused, and the last good edition stays', (
    tester,
  ) async {
    var isChanged = false;
    final reader = await Reader.open(
      tester,
      fetch: () async {
        final file = await signed(sampleEdition);
        if (!isChanged) return file;
        final text = utf8.decode(file);
        return utf8.encode(text.replaceFirst('"payload":"ey', '"payload":"eZ'));
      },
    );
    isChanged = true;
    await tester.runAsync(reader.controller.refresh);
    await tester.pumpAndSettle();
    expect(find.text(AppCopy.verifyFailed), findsOneWidget);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    expect(find.text(sampleEdition.stories.first.headline), findsOneWidget);
  });

  testWidgets('a late edition is called late and offers to try again', (
    tester,
  ) async {
    final reader = await Reader.open(
      tester,
      now: sampleNow.add(const Duration(days: 2)),
    );
    expect(find.text(AppCopy.staleOver36h), findsOneWidget);
    expect(reader.button(AppCopy.retry), findsOneWidget);
  });

  testWidgets('a notice appears on every story page and the resting page', (
    tester,
  ) async {
    final reader = await Reader.open(
      tester,
      now: sampleNow.add(const Duration(days: 2)),
    );
    expect(find.text(AppCopy.staleOver36h), findsOneWidget);
    await reader.turn();
    expect(find.text(AppCopy.storyPosition(2, 6)), findsOneWidget);
    expect(find.text(AppCopy.staleOver36h), findsOneWidget);
    expect(reader.button(AppCopy.retry), findsOneWidget);
    await reader.turn(5);
    expect(find.text(AppCopy.railEnd), findsOneWidget);
    expect(find.text(AppCopy.staleOver36h), findsOneWidget);
    expect(reader.button(AppCopy.retry), findsOneWidget);
  });

  testWidgets(
    'a manual retry keeps the banner steady with checking copy and an inactive button',
    (tester) async {
      final pending = Completer<Uint8List>();
      var calls = 0;
      final reader = await Reader.open(
        tester,
        now: sampleNow.add(const Duration(days: 2)),
        fetch: () {
          calls++;
          return calls == 1 ? signed(sampleEdition) : pending.future;
        },
      );
      await reader.turn();
      final beforeRect = tester.getRect(find.byType(ShadedPart).first);
      final beforeButton = reader.place(AppCopy.retry);

      await tester.tap(reader.button(AppCopy.retry));
      await tester.pump();

      expect(find.text(AppCopy.checking), findsOneWidget);
      final checkingButton = tester.widget<Pressable>(
        reader.button(AppCopy.retry),
      );
      expect(checkingButton.onPressed, isNull);
      final checkingRect = tester.getRect(find.byType(ShadedPart).first);
      expect(checkingRect.top, beforeRect.top);
      expect(checkingRect.width, beforeRect.width);
      final checkingButtonRect = reader.place(AppCopy.retry);
      expect(checkingButtonRect.left, beforeButton.left);
      expect(checkingButtonRect.size, beforeButton.size);
      expect(
        checkingButtonRect.height,
        greaterThanOrEqualTo(ChairsideTokens.target.primaryHeight),
      );

      // Tapping again while checking sends no extra request.
      await tester.tap(reader.button(AppCopy.retry));
      await tester.pump();
      expect(calls, 2);

      pending.completeError(const NoConnectionException());
      await tester.pumpAndSettle();
      expect(find.text(AppCopy.offlineCached), findsOneWidget);
      expect(
        tester.widget<Pressable>(reader.button(AppCopy.retry)).onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('an automatic refresh stays quiet over a cached edition', (
    tester,
  ) async {
    final pending = Completer<Uint8List>();
    var calls = 0;
    final reader = await Reader.open(
      tester,
      now: sampleNow.add(const Duration(days: 2)),
      fetch: () {
        calls++;
        return calls == 1 ? signed(sampleEdition) : pending.future;
      },
    );
    expect(find.text(AppCopy.staleOver36h), findsOneWidget);

    unawaited(reader.controller.refresh());
    await tester.pump();
    expect(reader.controller.editionNote, isNull);
    expect(find.text(AppCopy.checking), findsNothing);

    pending.completeError(const NoConnectionException());
    await tester.pumpAndSettle();
    expect(find.text(AppCopy.offlineCached), findsOneWidget);
  });

  testWidgets(
    'reopening on the same edition restores the saved story or resting card',
    (tester) async {
      final first = await Reader.open(tester);
      await first.turn(2);
      expect(find.text(AppCopy.storyPosition(3, 6)), findsOneWidget);
      final savedStoryJson = first.controller.state.toJson();

      final restored = await Reader.open(
        tester,
        state: ReaderState.fromJson(savedStoryJson),
      );
      expect(find.text(AppCopy.storyPosition(3, 6)), findsOneWidget);
      expect(find.text(sampleEdition.stories[2].headline), findsOneWidget);

      await restored.turn(4);
      expect(find.text(AppCopy.railEnd), findsOneWidget);
      final savedEndJson = restored.controller.state.toJson();

      await Reader.open(tester, state: ReaderState.fromJson(savedEndJson));
      expect(find.text(AppCopy.railEnd), findsOneWidget);
      expect(find.text(AppCopy.endCardHeadline), findsOneWidget);

      final nextDay = Edition(
        editionDate: CalendarDate.parse('2027-01-16'),
        publishedAt: sampleEdition.publishedAt.add(const Duration(days: 1)),
        stories: [sampleEdition.stories.last],
        retractedIds: const [],
      );
      await Reader.open(
        tester,
        state: ReaderState.fromJson(savedEndJson),
        fetch: () => signed(nextDay),
      );
      expect(find.text(AppCopy.storyPosition(1, 1)), findsOneWidget);
    },
  );

  testWidgets('a new day opens at its first story', (tester) async {
    Edition day(int number, List<Story> stories) => Edition(
      editionDate: sampleEdition.editionDate,
      publishedAt: sampleEdition.publishedAt.add(Duration(minutes: number)),
      stories: stories,
      retractedIds: const [],
    );
    final stories = sampleEdition.stories;
    var edition = day(1, stories.sublist(0, 3));
    final reader = await Reader.open(tester, fetch: () => signed(edition));
    Future<void> comeBack() async {
      await tester.runAsync(reader.controller.refresh);
      await tester.pumpAndSettle();
    }

    await reader.turn();
    await reader.turn();
    expect(find.text(AppCopy.storyPosition(3, 3)), findsOneWidget);

    // The open story is still there, so the reader stays with it.
    edition = day(2, stories.sublist(1, 3));
    await comeBack();
    expect(find.text(AppCopy.storyPosition(2, 2)), findsOneWidget);
    expect(find.text(stories[2].headline), findsOneWidget);

    edition = day(3, stories.sublist(3));
    await comeBack();
    expect(find.text(AppCopy.storyPosition(1, 3)), findsOneWidget);
    expect(find.text(stories[3].headline), findsOneWidget);
  });

  testWidgets('while the first edition loads it says so', (tester) async {
    final file = Completer<Never>();
    final controller = ReaderController(
      trustedKeys: const {},
      fetch: () => file.future,
      device: RecordingDevice(),
      now: () => sampleNow,
    );
    addTearDown(controller.dispose);
    unawaited(controller.refresh());
    await tester.pumpWidget(ChairsideTwin(controller: controller));
    expect(find.text(AppCopy.loading), findsOneWidget);
  });

  group('a day without news', () {
    Future<Uint8List> file() => signed(
      Edition(
        editionDate: sampleEdition.editionDate,
        publishedAt: sampleEdition.publishedAt,
        stories: const [],
        retractedIds: const [],
      ),
    );

    testWidgets('ends at once', (tester) async {
      final reader = await Reader.open(tester, fetch: file);
      expect(find.text(AppCopy.noStories), findsOneWidget);
      expect(find.text(AppCopy.endCardReminder), findsOneWidget);
      expect(reader.button(AppCopy.dockTop), findsNothing);
    });

    testWidgets('says when it was, once it is late', (tester) async {
      await Reader.open(
        tester,
        fetch: file,
        now: sampleNow.add(const Duration(days: 2)),
      );
      expect(find.text(AppCopy.staleOver36h), findsOneWidget);
      expect(find.text(AppCopy.latestIsEmpty), findsOneWidget);
      expect(
        find.text(formatEditionDate(sampleEdition.editionDate)),
        findsOneWidget,
      );
    });

    testWidgets('offers to try again without a connection', (tester) async {
      var isOnline = true;
      final reader = await Reader.open(
        tester,
        fetch: () => isOnline ? file() : throw const NoConnectionException(),
      );
      isOnline = false;
      await tester.runAsync(reader.controller.refresh);
      await tester.pumpAndSettle();
      expect(find.text(AppCopy.offlineCached), findsOneWidget);
      expect(find.text(AppCopy.latestIsEmpty), findsOneWidget);
      isOnline = true;
      await tester.runAsync(() async {
        await tester.tap(reader.button(AppCopy.retry));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.text(AppCopy.offlineCached), findsNothing);
      expect(find.text(AppCopy.endCardReminder), findsOneWidget);
    });
  });

  testWidgets('a filter without a match offers every topic', (tester) async {
    final reader = await Reader.open(
      tester,
      state: const ReaderState(
        filter: StoryFilter(topics: {CancerTag.sarcoma}),
      ),
    );
    expect(find.text(AppCopy.filterEmpty), findsOneWidget);
    await reader.press(AppCopy.filterClear);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
  });

  testWidgets('nothing saved yet', (tester) async {
    final reader = await Reader.open(
      tester,
      state: const ReaderState(filter: StoryFilter(savedOnly: true)),
    );
    expect(find.text(AppCopy.mastheadSaved), findsOneWidget);
    expect(
      find.text(formatEditionDate(sampleEdition.editionDate)),
      findsNothing,
    );
    expect(find.text(AppCopy.visitEmpty), findsOneWidget);
    await reader.press(AppCopy.backToToday);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
  });

  testWidgets('the edition ends with rest', (tester) async {
    final reader = await Reader.open(tester);
    await reader.turn(6);
    expect(find.text(AppCopy.endCardHeadline), findsOneWidget);
    expect(find.text(AppCopy.endCardReminder), findsOneWidget);
    expect(find.text(AppCopy.railEnd), findsOneWidget);
    expect(find.byType(WindowLight), findsOneWidget);
  });

  group('retracted saved story notice', () {
    testWidgets(
      'warns on every story page and the resting page, opens Visit prep, and '
      'clears when removed',
      (tester) async {
        final story = sampleEdition.stories.first;
        var edition = sampleEdition;
        final reader = await Reader.open(tester, fetch: () => signed(edition));
        await reader.press(AppCopy.saveOff);

        edition = Edition(
          editionDate: sampleEdition.editionDate,
          publishedAt: sampleEdition.publishedAt.add(
            const Duration(minutes: 5),
          ),
          stories: sampleEdition.stories.sublist(1),
          retractedIds: [story.id],
        );
        await tester.runAsync(reader.controller.refresh);
        await tester.pumpAndSettle();

        expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
        expect(reader.button(AppCopy.reviewVisitPrep), findsOneWidget);

        await reader.turn();
        expect(find.text(AppCopy.storyPosition(2, 5)), findsOneWidget);
        expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
        expect(reader.button(AppCopy.reviewVisitPrep), findsOneWidget);

        await reader.turn(4);
        expect(find.text(AppCopy.railEnd), findsOneWidget);
        expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
        expect(reader.button(AppCopy.reviewVisitPrep), findsOneWidget);

        await reader.press(AppCopy.reviewVisitPrep);
        expect(find.byType(ReaderSheet), findsOneWidget);
        expect(find.text(AppCopy.retractedSaved), findsOneWidget);

        await reader.press(AppCopy.visitRemove);
        expect(find.text(AppCopy.visitRemoveConfirmPrior), findsOneWidget);
        await reader.press(AppCopy.visitConfirmRemove);
        await reader.press(AppCopy.sheetClose);
        expect(find.text(AppCopy.retractedSavedNotice), findsNothing);
      },
    );

    testWidgets('still appears on a notice page when the filter is empty', (
      tester,
    ) async {
      final reader = await Reader.open(
        tester,
        state: ReaderState(
          filter: const StoryFilter(topics: {CancerTag.sarcoma}),
          saved: [
            SavedStory(
              story: sampleEdition.stories.last,
              savedOn: CalendarDate.parse('2027-01-10'),
              isRetracted: true,
            ),
          ],
        ),
      );
      expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
      expect(reader.button(AppCopy.reviewVisitPrep), findsOneWidget);
      expect(find.text(AppCopy.filterEmpty), findsOneWidget);
    });

    testWidgets(
      'fits and meets contrast on the smallest screen at largest text',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await Reader.open(
          tester,
          screen: Screen.small,
          look: Look.daylight,
          textScale: 3.1,
          reduceMotion: true,
          reduceTransparency: true,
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
        await tester.scrollUntilVisible(
          find.text(AppCopy.retractedSavedNotice),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
        expectEverythingFits(tester, Screen.small);
        await expectContrast(
          tester,
          atLeast: 6,
          floating: [Dock.shapeKey, ReaderSheet.shapeKey],
        );
        semantics.dispose();
      },
    );

    testWidgets('refreshing while on story 2 or the resting page shows the retraction '
        'banner without navigating away', (tester) async {
      final saved = sampleEdition.stories.first;
      var edition = sampleEdition;
      final reader = await Reader.open(tester, fetch: () => signed(edition));
      await reader.press(AppCopy.saveOff);

      // Advance to story 3 so story 2 remains open after story 1 is retracted.
      await reader.turn(2);
      expect(find.text(AppCopy.storyPosition(3, 6)), findsOneWidget);
      final openHeadline = sampleEdition.stories[2].headline;

      edition = Edition(
        editionDate: sampleEdition.editionDate,
        publishedAt: sampleEdition.publishedAt.add(const Duration(minutes: 5)),
        stories: sampleEdition.stories.sublist(1),
        retractedIds: [saved.id],
      );
      await tester.runAsync(reader.controller.refresh);
      await tester.pumpAndSettle();

      expect(find.text(AppCopy.storyPosition(2, 5)), findsOneWidget);
      expect(find.text(openHeadline), findsOneWidget);
      expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
      expect(reader.button(AppCopy.reviewVisitPrep), findsOneWidget);

      // Also verify refreshing while on the resting page keeps the reader
      // on the resting page and shows both edition and retraction notices.
      await reader.turn(4);
      expect(find.text(AppCopy.railEnd), findsOneWidget);
      expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
      expect(reader.button(AppCopy.reviewVisitPrep), findsOneWidget);
    });

    testWidgets(
      'Visit prep dock button shows attention styling and count across '
      'one-row, two-row, and stacked layouts and clears when removed',
      (tester) async {
        BoxDecoration? buttonDecoration(String label) {
          final button = find.byWidgetPredicate(
            (widget) => widget is Pressable && widget.label == label,
          );
          final boxes = find.descendant(
            of: button,
            matching: find.byType(DecoratedBox),
          );
          if (boxes.evaluate().isEmpty) return null;
          return tester.widget<DecoratedBox>(boxes.first).decoration
              as BoxDecoration?;
        }

        final twoRetracted = ReaderState(
          saved: [
            SavedStory(
              story: sampleEdition.stories[0],
              savedOn: CalendarDate.parse('2027-01-10'),
              isRetracted: true,
            ),
            SavedStory(
              story: sampleEdition.stories[1],
              savedOn: CalendarDate.parse('2027-01-10'),
              isRetracted: true,
            ),
          ],
        );

        for (final (screen, scale) in [
          (Screen.tablet, 1.0),
          (Screen.small, 1.0),
          (Screen.small, 3.1),
        ]) {
          final reader = await Reader.open(
            tester,
            screen: screen,
            textScale: scale,
            state: twoRetracted,
          );
          if (scale == 3.1) await reader.scroll(20000);
          final twoLabel = AppCopy.dockVisitPrepCount(2);
          expect(reader.button(twoLabel), findsOneWidget);
          final box = buttonDecoration(twoLabel);
          expect(box, isNotNull);
          expect(box!.color, ChairsidePalette.daylight.wash);
          expect(
            (box.border as Border?)?.top.color,
            ChairsidePalette.daylight.accentAttention,
          );
          expectEverythingFits(tester, screen);
        }

        // Removing one retracted story decrements the count from 2 to 1, and
        // removing the last clears attention styling and restores the label.
        final reader = await Reader.open(tester, state: twoRetracted);
        expect(reader.button(AppCopy.dockVisitPrepCount(2)), findsOneWidget);

        await reader.press(AppCopy.dockVisitPrepCount(2));
        final removeFirst = find.bySemanticsLabel(
          AppCopy.visitRemoveStory(sampleEdition.stories[0].headline),
        );
        await tester.ensureVisible(removeFirst);
        await tester.pumpAndSettle();
        await tester.tap(removeFirst);
        await tester.pumpAndSettle();
        await reader.press(AppCopy.sheetClose);

        expect(reader.button(AppCopy.dockVisitPrepCount(1)), findsOneWidget);
        expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);

        await reader.press(AppCopy.dockVisitPrepCount(1));
        final removeSecond = find.bySemanticsLabel(
          AppCopy.visitRemoveStory(sampleEdition.stories[1].headline),
        );
        await tester.ensureVisible(removeSecond);
        await tester.pumpAndSettle();
        await tester.tap(removeSecond);
        await tester.pumpAndSettle();
        await reader.press(AppCopy.sheetClose);

        expect(reader.button(AppCopy.dockVisitPrep), findsOneWidget);
        expect(buttonDecoration(AppCopy.dockVisitPrep), isNull);
        expect(find.text(AppCopy.retractedSavedNotice), findsNothing);
      },
    );

    testWidgets(
      'story 2 and resting page with retraction notice fit on small screen '
      'across text scales',
      (tester) async {
        final retracted = ReaderState(
          saved: [
            SavedStory(
              story: sampleEdition.stories.last,
              savedOn: CalendarDate.parse('2027-01-10'),
              isRetracted: true,
            ),
          ],
        );
        for (final scale in const [1.0, 1.6, 3.1]) {
          final reader = await Reader.open(
            tester,
            screen: Screen.small,
            textScale: scale,
            state: retracted,
          );
          await reader.turn();
          expect(find.text(AppCopy.storyPosition(2, 6)), findsOneWidget);
          expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
          expectEverythingFits(tester, Screen.small);

          await reader.turn(5);
          expect(find.text(AppCopy.railEnd), findsOneWidget);
          expect(find.text(AppCopy.retractedSavedNotice), findsOneWidget);
          expectEverythingFits(tester, Screen.small);
        }
      },
    );
  });

  group('inline undo on notice and resting pages', () {
    testWidgets(
      'removing the only saved story in Saved mode shows inline undo on the '
      'notice page and restores the story and its question on Undo',
      (tester) async {
        final only = sampleEdition.stories.first;
        const question = 'Does this apply to stage II?';
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            filter: const StoryFilter(savedOnly: true),
            saved: [
              SavedStory(
                story: only,
                savedOn: sampleEdition.editionDate,
                question: question,
              ),
            ],
          ),
        );
        expect(find.text(only.headline), findsOneWidget);

        await reader.press(AppCopy.saveOn);
        expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
        await reader.press(AppCopy.visitConfirmRemove);

        expect(find.text(AppCopy.visitEmpty), findsOneWidget);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        expect(reader.button(AppCopy.visitUndo), findsOneWidget);

        await reader.press(AppCopy.visitUndo);
        expect(find.text(AppCopy.visitUndoNotice), findsNothing);
        expect(find.text(only.headline), findsOneWidget);
        expect(find.text(AppCopy.storyPosition(1, 1)), findsOneWidget);
        expect(reader.controller.state.saved.single.question, question);
      },
    );

    testWidgets(
      'removing the last saved story in a two-story Saved list shows inline '
      'undo on the resting page and restores directly to that last story',
      (tester) async {
        final first = sampleEdition.stories[0];
        final second = sampleEdition.stories[1];
        const question = 'How long do side effects last?';
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            filter: const StoryFilter(savedOnly: true),
            saved: [
              SavedStory(story: first, savedOn: sampleEdition.editionDate),
              SavedStory(
                story: second,
                savedOn: sampleEdition.editionDate,
                question: question,
              ),
            ],
          ),
        );
        await reader.turn();
        expect(find.text(second.headline), findsOneWidget);
        expect(find.text(AppCopy.storyPosition(2, 2)), findsOneWidget);

        await reader.press(AppCopy.saveOn);
        await reader.press(AppCopy.visitConfirmRemove);

        expect(find.text(AppCopy.endCardSavedHeadline), findsOneWidget);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
        expect(reader.button(AppCopy.visitUndo), findsOneWidget);

        await reader.press(AppCopy.visitUndo);
        expect(find.text(AppCopy.visitUndoNotice), findsNothing);
        expect(find.text(second.headline), findsOneWidget);
        expect(find.text(AppCopy.storyPosition(2, 2)), findsOneWidget);
        expect(reader.controller.state.saved[1].question, question);
      },
    );

    testWidgets(
      'opening Visit prep over a notice or resting page does not duplicate '
      'UndoRemovalBar and closing Visit prep preserves story-page lastRemoved',
      (tester) async {
        final first = sampleEdition.stories[0];
        final second = sampleEdition.stories[1];
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            filter: const StoryFilter(savedOnly: true),
            saved: [
              SavedStory(story: first, savedOn: sampleEdition.editionDate),
              SavedStory(story: second, savedOn: sampleEdition.editionDate),
            ],
          ),
        );
        await reader.turn();
        await reader.press(AppCopy.saveOn);
        expect(find.text(AppCopy.endCardSavedHeadline), findsOneWidget);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        await reader.press(AppCopy.dockVisitPrep);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        await reader.press(AppCopy.sheetClose);
        expect(reader.controller.lastRemoved?.saved.story.id, second.id);
        expect(reader.controller.lastRemoved?.origin, RemovalOrigin.story);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
      },
    );

    testWidgets(
      'navigating away from notice or resting page clears lastRemoved',
      (tester) async {
        final first = sampleEdition.stories[0];
        final second = sampleEdition.stories[1];
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            filter: const StoryFilter(savedOnly: true),
            saved: [
              SavedStory(story: first, savedOn: sampleEdition.editionDate),
              SavedStory(story: second, savedOn: sampleEdition.editionDate),
            ],
          ),
        );
        await reader.turn();
        await reader.press(AppCopy.saveOn);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        await reader.press(AppCopy.dockPrevious);
        expect(reader.controller.lastRemoved, isNull);
        expect(find.text(AppCopy.visitUndoNotice), findsNothing);

        await reader.press(AppCopy.saveOn);
        expect(find.text(AppCopy.visitEmpty), findsOneWidget);
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        await reader.press(AppCopy.backToToday);
        expect(reader.controller.lastRemoved, isNull);
        expect(find.text(AppCopy.visitUndoNotice), findsNothing);
      },
    );

    for (final screen in const [Screen.small, Screen.tablet]) {
      for (final scale in const [1.0, 3.1]) {
        testWidgets(
          'inline undo on notice and resting pages fits on ${screen.name} at $scale',
          (tester) async {
            final first = sampleEdition.stories[0];
            final second = sampleEdition.stories[1];
            final reader = await Reader.open(
              tester,
              screen: screen,
              textScale: scale,
              state: ReaderState(
                filter: const StoryFilter(savedOnly: true),
                saved: [
                  SavedStory(story: first, savedOn: sampleEdition.editionDate),
                  SavedStory(story: second, savedOn: sampleEdition.editionDate),
                ],
              ),
            );
            reader.controller.next();
            await tester.pumpAndSettle();
            reader.controller.toggleSave(second.id);
            await tester.pumpAndSettle();
            expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
            expectEverythingFits(tester, screen);

            reader.controller.previous();
            await tester.pumpAndSettle();
            reader.controller.toggleSave(first.id);
            await tester.pumpAndSettle();
            await tester.scrollUntilVisible(
              find.text(AppCopy.visitUndoNotice),
              200,
              scrollable: find.byType(Scrollable).last,
            );
            await tester.pumpAndSettle();
            expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
            expectEverythingFits(tester, screen);
            await tester.scrollUntilVisible(
              find.text(AppCopy.visitEmpty),
              200,
              scrollable: find.byType(Scrollable).last,
            );
            await tester.pumpAndSettle();
            expect(find.text(AppCopy.visitEmpty), findsOneWidget);
            expectEverythingFits(tester, screen);
          },
        );
      }
    }
  });
}
