import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:chairside_flutter/ui/study_notes.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reader.dart';

void main() {
  ReaderThemeData baseTheme({
    ChairsidePalette palette = ChairsidePalette.daylight,
    double scale = 1,
    Size screen = const Size(390, 844),
    EdgeInsets safeArea = const EdgeInsets.only(top: 59, bottom: 34),
    ThumbSide thumbSide = ThumbSide.right,
    bool reduceMotion = false,
    bool reduceTransparency = false,
    bool boldText = false,
  }) => ReaderThemeData(
    palette: palette,
    scale: scale,
    screen: screen,
    safeArea: safeArea,
    thumbSide: thumbSide,
    reduceMotion: reduceMotion,
    reduceTransparency: reduceTransparency,
    boldText: boldText,
  );

  group('ReaderThemeData value equality', () {
    test('returns true and matches hashCode for identical inputs', () {
      final first = baseTheme();
      final second = baseTheme();
      expect(first, equals(second));
      expect(first.hashCode, equals(second.hashCode));
    });

    test('returns false when any field differs', () {
      final reference = baseTheme();
      final variants = <String, ReaderThemeData>{
        'palette': baseTheme(palette: ChairsidePalette.evening),
        'scale': baseTheme(scale: 1.25),
        'screen': baseTheme(screen: const Size(430, 932)),
        'safeArea': baseTheme(
          safeArea: const EdgeInsets.only(top: 47, bottom: 34),
        ),
        'thumbSide': baseTheme(thumbSide: ThumbSide.left),
        'reduceMotion': baseTheme(reduceMotion: true),
        'reduceTransparency': baseTheme(reduceTransparency: true),
        'boldText': baseTheme(boldText: true),
      };
      for (final MapEntry(:key, :value) in variants.entries) {
        expect(value, isNot(equals(reference)), reason: '$key differs');
      }
    });
  });

  group('EditionPlace value equality', () {
    test('returns true and matches hashCode for identical places', () {
      final storyA = EditionPlace.story(2, 6);
      final storyB = EditionPlace.story(2, 6);
      expect(storyA, equals(storyB));
      expect(storyA.hashCode, equals(storyB.hashCode));

      const endA = EditionPlace.end(6);
      const endB = EditionPlace.end(6);
      expect(endA, equals(endB));
      expect(endA.hashCode, equals(endB.hashCode));
    });

    test('returns false when current or total differs', () {
      expect(EditionPlace.story(1, 6), isNot(equals(EditionPlace.story(2, 6))));
      expect(EditionPlace.story(1, 6), isNot(equals(EditionPlace.story(1, 5))));
      expect(
        EditionPlace.story(1, 6),
        isNot(equals(const EditionPlace.end(6))),
      );
      expect(
        const EditionPlace.end(6),
        isNot(equals(const EditionPlace.end(5))),
      );
    });
  });

  group('MastheadLayout value equality', () {
    final day = CalendarDate.parse('2027-01-15');
    final nextDay = CalendarDate.parse('2027-01-16');

    test('returns true and matches hashCode for identical inputs', () {
      final theme = baseTheme();
      final openingA = MastheadLayout.opening(
        theme,
        date: day,
        place: EditionPlace.story(1, 6),
      );
      final openingB = MastheadLayout.opening(
        baseTheme(),
        date: day,
        place: EditionPlace.story(1, 6),
      );
      expect(openingA, equals(openingB));
      expect(openingA.hashCode, equals(openingB.hashCode));

      final stripA = MastheadLayout.strip(
        theme,
        place: EditionPlace.story(2, 6),
      );
      final stripB = MastheadLayout.strip(
        baseTheme(),
        place: EditionPlace.story(2, 6),
      );
      expect(stripA, equals(stripB));
      expect(stripA.hashCode, equals(stripB.hashCode));
    });

    test('returns false when any layout input differs', () {
      final theme = baseTheme();
      final opening = MastheadLayout.opening(
        theme,
        date: day,
        place: EditionPlace.story(1, 6),
      );
      final strip = MastheadLayout.strip(
        theme,
        place: EditionPlace.story(2, 6),
      );

      final openingVariants = <String, MastheadLayout>{
        'date': MastheadLayout.opening(
          theme,
          date: nextDay,
          place: EditionPlace.story(1, 6),
        ),
        'null date': MastheadLayout.opening(
          theme,
          date: null,
          place: EditionPlace.story(1, 6),
        ),
        'place': MastheadLayout.opening(
          theme,
          date: day,
          place: EditionPlace.story(2, 6),
        ),
        'null place': MastheadLayout.opening(theme, date: day),
        'palette': MastheadLayout.opening(
          baseTheme(palette: ChairsidePalette.evening),
          date: day,
          place: EditionPlace.story(1, 6),
        ),
        'scale': MastheadLayout.opening(
          baseTheme(scale: 1.5),
          date: day,
          place: EditionPlace.story(1, 6),
        ),
        'scrollsAway': MastheadLayout.opening(
          baseTheme(scale: 2.5),
          date: day,
          place: EditionPlace.story(1, 6),
        ),
        'screen': MastheadLayout.opening(
          baseTheme(screen: const Size(320, 568)),
          date: day,
          place: EditionPlace.story(1, 6),
        ),
        'safeArea': MastheadLayout.opening(
          baseTheme(safeArea: const EdgeInsets.only(top: 20, bottom: 0)),
          date: day,
          place: EditionPlace.story(1, 6),
        ),
        'boldText': MastheadLayout.opening(
          baseTheme(boldText: true),
          date: day,
          place: EditionPlace.story(1, 6),
        ),
        'strip vs opening': strip,
      };
      for (final MapEntry(:key, :value) in openingVariants.entries) {
        expect(value, isNot(equals(opening)), reason: '$key differs');
      }

      final clearStrip = MastheadLayout.strip(
        theme,
        place: EditionPlace.story(2, 6),
        isClear: true,
      );
      expect(clearStrip, isNot(equals(strip)), reason: 'isClear differs');
    });
  });

  group('Private note isolation', () {
    testWidgets(
      'typing into PrivateField does not rebuild ReaderTheme, EditionScreen, '
      'Masthead, StorySheet, StudyNotes, or WholeWords headlines',
      (tester) async {
        final reader = await Reader.open(tester);
        await reader.press(AppCopy.saveOff);

        final field = find.byType(CupertinoTextField);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();

        var readerThemeBuilds = 0;
        var editionScreenBuilds = 0;
        var mastheadBuilds = 0;
        var storySheetBuilds = 0;
        var studyNotesBuilds = 0;
        var wholeWordsBuilds = 0;
        var privateFieldBuilds = 0;

        addTearDown(() => debugOnRebuildDirtyWidget = null);
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          switch (element.widget) {
            case ReaderTheme():
              readerThemeBuilds++;
            case EditionScreen():
              editionScreenBuilds++;
            case Masthead() || MastheadSliver():
              mastheadBuilds++;
            case StorySheet():
              storySheetBuilds++;
            case StudyNotes():
              studyNotesBuilds++;
            case WholeWords():
              wholeWordsBuilds++;
            case PrivateField():
              privateFieldBuilds++;
            default:
              break;
          }
        };

        var typed = '';
        for (var i = 1; i <= 50; i++) {
          typed += i % 10 == 0 ? ' ' : 'a';
          await tester.enterText(field, typed);
          await tester.pump();
        }

        expect(readerThemeBuilds, 0);
        expect(editionScreenBuilds, 0);
        expect(mastheadBuilds, 0);
        expect(storySheetBuilds, 0);
        expect(studyNotesBuilds, 0);
        expect(wholeWordsBuilds, 0);
        expect(privateFieldBuilds, greaterThan(0));
        expect(find.text(AppCopy.questionCount(50)), findsOneWidget);
        expect(reader.controller.state.saved.single.question, typed);
      },
    );

    testWidgets(
      'editing a question in VisitPrepSheet keeps StorySheet synchronized '
      'without rebuilding Masthead or WholeWords headlines',
      (tester) async {
        final reader = await Reader.open(tester);
        await reader.press(AppCopy.saveOff);
        await reader.press(AppCopy.dockVisitPrep);

        final sheetFields = find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(CupertinoTextField),
        );
        final questionField = sheetFields.first;
        await tester.ensureVisible(questionField);
        await tester.pumpAndSettle();

        var readerThemeBuilds = 0;
        var editionScreenBuilds = 0;
        var mastheadBuilds = 0;
        var wholeWordsBuilds = 0;

        addTearDown(() => debugOnRebuildDirtyWidget = null);
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          switch (element.widget) {
            case ReaderTheme():
              readerThemeBuilds++;
            case EditionScreen():
              editionScreenBuilds++;
            case Masthead() || MastheadSliver():
              mastheadBuilds++;
            case WholeWords():
              wholeWordsBuilds++;
            default:
              break;
          }
        };

        await tester.enterText(questionField, 'Ask about dosing schedule?');
        await tester.pump();

        expect(readerThemeBuilds, 0);
        expect(editionScreenBuilds, 0);
        expect(mastheadBuilds, 0);
        expect(wholeWordsBuilds, 0);

        debugOnRebuildDirtyWidget = null;
        await reader.press(AppCopy.sheetClose);

        final storyField = tester.widget<CupertinoTextField>(
          find.byType(CupertinoTextField),
        );
        expect(storyField.controller?.text, 'Ask about dosing schedule?');
        expect(
          find.text(AppCopy.questionCount('Ask about dosing schedule?'.length)),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'clearing lastRemoved on notice and resting pages does not rebuild '
      'ReaderTheme, EditionScreen, Masthead, or WholeWords',
      (tester) async {
        final reader = await Reader.open(
          tester,
          state: ReaderState(
            filter: const StoryFilter(savedOnly: true),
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
        reader.controller.next();
        await tester.pumpAndSettle();
        reader.controller.toggleSave(sampleEdition.stories[1].id);
        await tester.pumpAndSettle();
        expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

        var readerThemeBuilds = 0;
        var editionScreenBuilds = 0;
        var mastheadBuilds = 0;
        var wholeWordsBuilds = 0;

        addTearDown(() => debugOnRebuildDirtyWidget = null);
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          switch (element.widget) {
            case ReaderTheme():
              readerThemeBuilds++;
            case EditionScreen():
              editionScreenBuilds++;
            case Masthead() || MastheadSliver():
              mastheadBuilds++;
            case WholeWords():
              wholeWordsBuilds++;
            default:
              break;
          }
        };

        reader.controller.clearLastRemoved();
        await tester.pump();

        expect(readerThemeBuilds, 0);
        expect(editionScreenBuilds, 0);
        expect(mastheadBuilds, 0);
        expect(wholeWordsBuilds, 0);
        expect(find.text(AppCopy.visitUndoNotice), findsNothing);
      },
    );
  });

  group('Scoped mutations and incremental snapshots', () {
    Future<ReaderController> createController({
      ReaderState? state,
      FetchEdition? fetch,
    }) async {
      final trustedKeys = {
        for (final MapEntry(:key, :value)
            in (await sampleTrustedKeys()).entries)
          key: decodeStrictBase64(value)!,
      };
      final controller = ReaderController(
        trustedKeys: trustedKeys,
        device: RecordingDevice(),
        fetch: fetch ?? () => signed(sampleEdition),
        state: state ?? ReaderState(edition: sampleEdition),
        now: () => sampleNow,
      );
      addTearDown(controller.dispose);
      return controller;
    }

    test(
      'updateQuestion skips deck updates and suppresses unchanged cleaned text',
      () async {
        final story = sampleEdition.stories.first;
        final controller = await createController(
          state: ReaderState(
            edition: sampleEdition,
            saved: [
              SavedStory(story: story, savedOn: sampleEdition.editionDate),
            ],
          ),
        );
        var notifications = 0;
        controller.addListener(() => notifications++);

        final initialDeck = controller.deck;
        final initialDeckRev = controller.deckRevision;
        final initialStoriesRev = controller.storiesRevision;
        final initialSavedRev = controller.savedRevision;
        final initialQuestionsRev = controller.questionsRevision;

        // Unsaved story does not notify or bump any revision.
        controller.updateQuestion(sampleEdition.stories[1].id, 'Ignored');
        expect(notifications, 0);
        expect(controller.questionsRevision, initialQuestionsRev);

        // Changing text notifies once and bumps only questionsRevision.
        controller.updateQuestion(story.id, 'Ask about side effects');
        expect(notifications, 1);
        expect(controller.questionsRevision, initialQuestionsRev + 1);
        expect(controller.deck, initialDeck);
        expect(controller.deckRevision, initialDeckRev);
        expect(controller.storiesRevision, initialStoriesRev);
        expect(controller.savedRevision, initialSavedRev);

        // Identical text and stripped control characters do not notify.
        controller.updateQuestion(story.id, 'Ask about side effects');
        controller.updateQuestion(story.id, 'Ask about side effects\x00');
        expect(notifications, 1);
        expect(controller.questionsRevision, initialQuestionsRev + 1);

        // Exceeding maxQuestionLength after reaching the limit does not notify.
        final atLimit = 'a' * maxQuestionLength;
        controller.updateQuestion(story.id, atLimit);
        expect(notifications, 2);
        controller.updateQuestion(story.id, '${atLimit}extra');
        expect(notifications, 2);
        expect(controller.state.saved.single.question, atLimit);
      },
    );

    test('updateVisitNote skips deck updates and suppresses unchanged cleaned text', () async {
      final controller = await createController();
      var notifications = 0;
      controller.addListener(() => notifications++);

      final initialDeck = controller.deck;
      final initialDeckRev = controller.deckRevision;
      final initialStoriesRev = controller.storiesRevision;
      final initialSavedRev = controller.savedRevision;
      final initialVisitNoteRev = controller.visitNoteRevision;

      expect(controller.hasVisitPrepExport, isFalse);

      controller.updateVisitNote('Bring medication list');
      expect(notifications, 1);
      expect(controller.visitNoteRevision, initialVisitNoteRev + 1);
      expect(controller.deck, initialDeck);
      expect(controller.deckRevision, initialDeckRev);
      expect(controller.storiesRevision, initialStoriesRev);
      expect(controller.savedRevision, initialSavedRev);
      expect(controller.hasVisitPrepExport, isTrue);

      // Identical text and stripped control characters do not notify.
      controller.updateVisitNote('Bring medication list');
      controller.updateVisitNote('Bring medication list\x00');
      expect(notifications, 1);
      expect(controller.visitNoteRevision, initialVisitNoteRev + 1);

      // Exceeding maxVisitNoteLength after reaching limit does not notify.
      final atLimit = 'b' * maxVisitNoteLength;
      controller.updateVisitNote(atLimit);
      expect(notifications, 2);
      controller.updateVisitNote('${atLimit}extra');
      expect(notifications, 2);

      // Clearing back to empty notifies and flips hasVisitPrepExport.
      controller.updateVisitNote('');
      expect(notifications, 3);
      expect(controller.hasVisitPrepExport, isFalse);
    });

    test(
      'toggleNod and updateComfort skip deck updates and scope revisions',
      () async {
        final story = sampleEdition.stories.first;
        final controller = await createController();
        var notifications = 0;
        controller.addListener(() => notifications++);

        final initialDeckRev = controller.deckRevision;
        final initialStoriesRev = controller.storiesRevision;
        final initialSavedRev = controller.savedRevision;
        final initialNodsRev = controller.nodsRevision;
        final initialComfortRev = controller.comfortRevision;

        controller.toggleNod(story.id);
        expect(notifications, 1);
        expect(controller.nodsRevision, initialNodsRev + 1);
        expect(controller.deckRevision, initialDeckRev);
        expect(controller.storiesRevision, initialStoriesRev);
        expect(controller.savedRevision, initialSavedRev);

        controller.updateComfort(look: ReaderLook.evening);
        expect(notifications, 2);
        expect(controller.comfortRevision, initialComfortRev + 1);
        expect(controller.deckRevision, initialDeckRev);
        expect(controller.storiesRevision, initialStoriesRev);
        expect(controller.savedRevision, initialSavedRev);

        // Repeating the same comfort value does not notify.
        controller.updateComfort(look: ReaderLook.evening);
        expect(notifications, 2);
        expect(controller.comfortRevision, initialComfortRev + 1);
      },
    );

    testWidgets(
      'updateVisitNote empty transitions rebuild visitPrepActions without '
      'rebuilding unrelated aspects',
      (tester) async {
        final controller = await createController();
        final builds = <String, int>{
          'visitNote': 0,
          'visitPrepActions': 0,
          'navigation': 0,
          'filter': 0,
          'savedList': 0,
          'comfort': 0,
        };
        var observedHasVisitPrep = false;

        Widget probe(
          String key,
          ReaderAspect aspect,
          void Function(ReaderController) read,
        ) => Builder(
          builder: (context) {
            final c = ReaderScope.of(context, aspect: aspect);
            builds[key] = builds[key]! + 1;
            read(c);
            return const SizedBox.shrink();
          },
        );

        await tester.pumpWidget(
          ReaderScope(
            controller: controller,
            child: Column(
              children: [
                probe('visitNote', ReaderAspect.visitNote, (_) {}),
                probe(
                  'visitPrepActions',
                  ReaderAspect.visitPrepActions,
                  (c) => observedHasVisitPrep = c.hasVisitPrepExport,
                ),
                probe('navigation', ReaderAspect.navigation, (_) {}),
                probe('filter', ReaderAspect.filter, (_) {}),
                probe('savedList', ReaderAspect.savedList, (_) {}),
                probe('comfort', ReaderAspect.comfort, (_) {}),
              ],
            ),
          ),
        );

        expect(observedHasVisitPrep, isFalse);
        builds.updateAll((_, _) => 0);

        // Empty -> non-empty rebuilds both visitNote and visitPrepActions.
        controller.updateVisitNote('Ask about labs');
        await tester.pump();
        expect(observedHasVisitPrep, isTrue);
        expect(builds['visitNote'], 1);
        expect(builds['visitPrepActions'], 1);
        expect(builds['navigation'], 0);
        expect(builds['filter'], 0);
        expect(builds['savedList'], 0);
        expect(builds['comfort'], 0);

        // Non-empty -> non-empty rebuilds only visitNote.
        controller.updateVisitNote('Ask about labs next week');
        await tester.pump();
        expect(observedHasVisitPrep, isTrue);
        expect(builds['visitNote'], 2);
        expect(builds['visitPrepActions'], 1);
        expect(builds['navigation'], 0);
        expect(builds['filter'], 0);
        expect(builds['savedList'], 0);
        expect(builds['comfort'], 0);

        // Non-empty -> empty rebuilds both visitNote and visitPrepActions.
        controller.updateVisitNote('');
        await tester.pump();
        expect(observedHasVisitPrep, isFalse);
        expect(builds['visitNote'], 3);
        expect(builds['visitPrepActions'], 2);
        expect(builds['navigation'], 0);
        expect(builds['filter'], 0);
        expect(builds['savedList'], 0);
        expect(builds['comfort'], 0);
      },
    );

    testWidgets(
      'toggleSave, undoRemove, and refresh recompute saved collections and '
      'filterCounts together',
      (tester) async {
        final story = sampleEdition.stories.first;
        final retractedEdition = Edition(
          editionDate: sampleEdition.editionDate,
          publishedAt: sampleEdition.publishedAt.add(const Duration(hours: 1)),
          stories: sampleEdition.stories.sublist(1),
          retractedIds: [story.id],
        );
        final controller = await createController(
          fetch: () => signed(retractedEdition),
        );

        final builds = <String, int>{
          'filter': 0,
          'savedList': 0,
          'visitPrepActions': 0,
          'controls': 0,
          'question': 0,
          'edition': 0,
        };
        var savedCount = -1;
        var hasVisitPrep = false;
        var hasRetracted = false;
        var isSaved = false;
        var isRetracted = false;
        var questionText = '';

        Widget probe(
          String key,
          ReaderAspect aspect,
          void Function(ReaderController) read,
        ) => Builder(
          builder: (context) {
            final c = ReaderScope.of(context, aspect: aspect);
            builds[key] = builds[key]! + 1;
            read(c);
            return const SizedBox.shrink();
          },
        );

        await tester.pumpWidget(
          ReaderScope(
            controller: controller,
            child: Column(
              children: [
                probe(
                  'filter',
                  ReaderAspect.filter,
                  (c) => savedCount = c.filterCounts.saved,
                ),
                probe('savedList', ReaderAspect.savedList, (_) {}),
                probe('visitPrepActions', ReaderAspect.visitPrepActions, (c) {
                  hasVisitPrep = c.hasVisitPrepExport;
                  hasRetracted = c.hasRetractedSaved;
                }),
                probe('controls', ReaderAspect.storyControls(story.id), (c) {
                  isSaved = c.state.isSaved(story.id);
                  isRetracted =
                      c.state.savedStory(story.id)?.isRetracted ?? false;
                }),
                probe(
                  'question',
                  ReaderAspect.storyQuestion(story.id),
                  (c) => questionText =
                      c.state.savedStory(story.id)?.question ?? '',
                ),
                probe('edition', ReaderAspect.edition, (_) {}),
              ],
            ),
          ),
        );

        expect(savedCount, 0);
        builds.updateAll((_, _) => 0);

        // Save story -> filterCounts and all saved-dependent aspects update.
        controller.toggleSave(story.id);
        await tester.pump();
        expect(savedCount, 1);
        expect(hasVisitPrep, isTrue);
        expect(isSaved, isTrue);
        expect(builds['filter'], 1);
        expect(builds['savedList'], 1);
        expect(builds['visitPrepActions'], 1);
        expect(builds['controls'], 1);
        expect(builds['question'], 1);

        // Edit question -> only storyQuestion rebuilds.
        builds.updateAll((_, _) => 0);
        controller.updateQuestion(story.id, 'Ask at Tuesday visit');
        await tester.pump();
        expect(questionText, 'Ask at Tuesday visit');
        expect(builds['question'], 1);
        expect(builds['filter'], 0);
        expect(builds['savedList'], 0);
        expect(builds['visitPrepActions'], 0);
        expect(builds['controls'], 0);

        // Remove saved story -> counts and saved aspects update.
        builds.updateAll((_, _) => 0);
        controller.toggleSave(story.id);
        await tester.pump();
        expect(savedCount, 0);
        expect(hasVisitPrep, isFalse);
        expect(isSaved, isFalse);
        expect(questionText, '');
        expect(builds['filter'], 1);
        expect(builds['savedList'], 1);
        expect(builds['visitPrepActions'], 1);
        expect(builds['controls'], 1);
        expect(builds['question'], 1);

        // Undo remove -> restores saved story, question, and filterCounts.
        builds.updateAll((_, _) => 0);
        controller.undoRemove();
        await tester.pump();
        expect(savedCount, 1);
        expect(hasVisitPrep, isTrue);
        expect(isSaved, isTrue);
        expect(questionText, 'Ask at Tuesday visit');
        expect(builds['filter'], 1);
        expect(builds['savedList'], 1);
        expect(builds['visitPrepActions'], 1);
        expect(builds['controls'], 1);
        expect(builds['question'], 1);

        // Refresh with retraction -> updates retracted state, counts, and notices.
        builds.updateAll((_, _) => 0);
        await tester.runAsync(controller.refresh);
        await tester.pump();
        expect(hasRetracted, isTrue);
        expect(hasVisitPrep, isFalse);
        expect(isRetracted, isTrue);
        expect(builds['filter'], 1);
        expect(builds['savedList'], 1);
        expect(builds['visitPrepActions'], 1);
        expect(builds['controls'], 1);
        expect(builds['edition'], greaterThan(0));
      },
    );
  });
}
