import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:chairside_flutter/ui/sheets.dart';
import 'package:chairside_flutter/ui/study_notes.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fit.dart';
import 'support/reader.dart';

void main() {
  final story = sampleEdition.stories.first;

  testWidgets('a story shows its first layer at once', (tester) async {
    await Reader.open(tester, screen: Screen.tablet);
    final certainty = evidenceCertainty(
      story.evidenceStage,
      pathway: story.approvalPathway,
    );
    for (final words in [
      story.badgeLine,
      story.headline,
      AppCopy.evidenceStep(certainty.label, certainty.steps, 4),
      story.whyItMatters,
      AppCopy.glossaryHeading,
      for (final item in story.glossary) item.term,
      AppCopy.verificationFooter,
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
    for (final item in story.keyTakeaways) {
      expect(
        find.text('${item.label} ${item.text}', findRichText: true),
        findsOneWidget,
      );
    }
    expect(find.text(story.howItWorks), findsNothing);
  });

  testWidgets('a story without glossary items hides Words to know', (
    tester,
  ) async {
    final noGlossary = Story.fromJson({
      ...story.toJson(),
      'glossary': const <Object?>[],
    });
    await Reader.open(
      tester,
      screen: Screen.tablet,
      fetch: () => signed(
        Edition(
          editionDate: sampleEdition.editionDate,
          publishedAt: sampleEdition.publishedAt,
          stories: [noGlossary],
          retractedIds: const [],
        ),
      ),
    );
    expect(find.text(AppCopy.glossaryHeading), findsNothing);
  });

  testWidgets('the study notes unfold and fold again', (tester) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.layerTwoToggle);
    for (final words in [
      AppCopy.howItWorks,
      story.howItWorks,
      AppCopy.whatsMissing,
      story.whatsMissing,
      AppCopy.sourceHeading,
      story.primarySource.title,
      formatSourceCitation(story.primarySource, nonBreakingDots: true),
      AppCopy.auditStamp(
        drafter: 'Google Gemini',
        rules: 58,
        auditors: ['Llama 4 Scout', 'Mistral Small 3.1'],
      ),
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
    expect(
      find.descendant(
        of: find.byType(StudyNotes),
        matching: find.text(AppCopy.glossaryHeading),
      ),
      findsNothing,
    );
    await reader.press(AppCopy.layerTwoToggle);
    expect(find.text(story.howItWorks), findsNothing);
  });

  testWidgets(
    'study notes render partial and missing identifiers cleanly with credit',
    (tester) async {
      final partial = Story.fromJson({
        ...story.toJson(),
        'primary_source': {
          ...story.primarySource.toJson(),
          'credit': 'Trial sponsored by National Cancer Institute.',
          'identifiers': {'doi': null, 'nct': null, 'pmid': '40450658'},
        },
      });
      final none = Story.fromJson({
        ...story.toJson(),
        'id': '8d2f41c7-0b3a-4e6d-8a57-91c4e2b7f699',
        'primary_source': {
          ...story.primarySource.toJson(),
          'credit': null,
          'identifiers': {'doi': null, 'nct': null, 'pmid': null},
        },
      });
      final reader = await Reader.open(
        tester,
        fetch: () => signed(
          Edition(
            editionDate: sampleEdition.editionDate,
            publishedAt: sampleEdition.publishedAt,
            stories: [partial, none],
            retractedIds: const [],
          ),
        ),
      );
      await reader.press(AppCopy.layerTwoToggle);
      final partialCitation = formatSourceCitation(
        partial.primarySource,
        nonBreakingDots: true,
      );
      expect(partialCitation, contains('PMID 40450658'));
      expect(partialCitation, isNot(contains('NCT')));
      expect(partialCitation, isNot(contains('DOI')));
      expect(find.text(partialCitation), findsOneWidget);
      expect(
        find.text('Trial sponsored by National Cancer Institute.'),
        findsOneWidget,
      );
      expect(
        tester.getRect(find.text(partial.primarySource.title)).bottom,
        lessThan(tester.getRect(find.text(partialCitation)).top),
      );
      expect(
        tester.getRect(find.text(partialCitation)).bottom,
        lessThanOrEqualTo(
          tester
              .getRect(
                find.text('Trial sponsored by National Cancer Institute.'),
              )
              .top,
        ),
      );

      await reader.turn();
      await reader.press(AppCopy.layerTwoToggle);
      final noneCitation = formatSourceCitation(
        none.primarySource,
        nonBreakingDots: true,
      );
      expect(noneCitation.endsWith('·'), isFalse);
      expect(noneCitation, isNot(contains('NCT')));
      expect(noneCitation, isNot(contains('PMID')));
      expect(noneCitation, isNot(contains('DOI')));
      expect(find.text(noneCitation), findsOneWidget);
    },
  );

  testWidgets(
    'study notes wrap a long DOI cleanly at 320x568 and 3.1x text scale',
    (tester) async {
      final longDoiStory = Story.fromJson({
        ...story.toJson(),
        'primary_source': {
          ...story.primarySource.toJson(),
          'identifiers': {
            'nct': 'NCT00819208',
            'pmid': '40450658',
            'doi': '10.1056/NEJMoa2502760-supplementary-protocol-update-2027-extended',
          },
        },
      });
      final reader = await Reader.open(
        tester,
        screen: Screen.small,
        textScale: 3.1,
        fetch: () => signed(
          Edition(
            editionDate: sampleEdition.editionDate,
            publishedAt: sampleEdition.publishedAt,
            stories: [longDoiStory],
            retractedIds: const [],
          ),
        ),
      );
      reader.controller.toggleNotes(longDoiStory.id);
      await tester.pumpAndSettle();
      final citation = formatSourceCitation(
        longDoiStory.primarySource,
        nonBreakingDots: true,
      );
      for (
        var step = 0;
        step < 20 && find.text(citation).evaluate().isEmpty;
        step++
      ) {
        await reader.scroll(400);
      }
      expect(find.text(citation), findsOneWidget);
      expectEverythingFits(tester, Screen.small);
    },
  );

  testWidgets('notes stay open when the reader comes back', (tester) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.layerTwoToggle);
    await reader.turn();
    expect(find.text(AppCopy.howItWorks), findsNothing);
    await reader.press(AppCopy.dockPrevious);
    expect(find.text(story.howItWorks), findsOneWidget);
  });

  testWidgets('a word opens its meaning in a sheet', (tester) async {
    final reader = await Reader.open(tester);
    final word = story.glossary.first;
    await reader.press(word.term);
    expect(find.text(word.definition), findsOneWidget);
    await reader.press(AppCopy.sheetClose);
    expect(find.text(word.definition), findsNothing);
  });

  testWidgets('the source opens outside the app', (tester) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.layerTwoToggle);
    await reader.press(AppCopy.sourceLink);
    expect(reader.device.opened, [story.primarySource.url]);
  });

  testWidgets('two compared numbers become bars that only repeat the text', (
    tester,
  ) async {
    await Reader.open(tester, screen: Screen.tablet);
    final numbers = findComparison(story.whyItMatters)!;
    final bars = find.byType(ComparisonBars);
    expect(bars, findsOneWidget);
    for (final side in [numbers.first, numbers.second]) {
      expect(
        find.descendant(of: bars, matching: find.text(side.value)),
        findsOneWidget,
      );
      expect(story.whyItMatters, contains(side.caption));
      expect(find.bySemanticsLabel(side.caption), findsNothing);
    }
  });

  testWidgets('a long number stands above its bar, so its caption has room', (
    tester,
  ) async {
    const words =
        'People lived without growth of the cancer for more than 11 months '
        'with the new drug, compared with less than 5 months with '
        'chemotherapy.';
    final edition = Edition(
      editionDate: sampleEdition.editionDate,
      publishedAt: sampleEdition.publishedAt,
      stories: [
        Story.fromJson({...story.toJson(), 'why_it_matters': words}),
      ],
      retractedIds: const [],
    );
    await Reader.open(tester, textScale: 1.4, fetch: () => signed(edition));
    final numbers = findComparison(words)!;
    expect(numbers.first.value, 'more than 11 months');
    final captionSize = ChairsideType.caption.fontSize! * 1.4;
    for (final side in [numbers.first, numbers.second]) {
      final caption = tester.renderObject<RenderBox>(find.text(side.caption));
      expect(
        caption.constraints.maxWidth,
        greaterThanOrEqualTo(12 * captionSize),
      );
    }
  });

  testWidgets('saving opens a private question that stays with the story', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    expect(find.byType(CupertinoTextField), findsNothing);
    await reader.press(AppCopy.saveOff);
    expect(reader.button(AppCopy.saveOn), findsOneWidget);
    expect(find.text(AppCopy.privateNoteLabel), findsOneWidget);

    final field = find.byType(CupertinoTextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Is a walking plan safe for me?');
    await tester.pumpAndSettle();
    expect(find.text(AppCopy.questionCount(30)), findsOneWidget);
    expect(
      reader.controller.state.saved.single.question,
      'Is a walking plan safe for me?',
    );
    await reader.press(AppCopy.sheetClose);
    await reader.turn();
    await reader.press(AppCopy.dockPrevious);
    expect(find.text('Is a walking plan safe for me?'), findsOneWidget);

    await reader.press(AppCopy.saveOn);
    expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
    expect(reader.controller.state.saved, hasLength(1));

    await reader.press(AppCopy.visitKeepSaved);
    expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsNothing);
    expect(
      reader.controller.state.saved.single.question,
      'Is a walking plan safe for me?',
    );

    await reader.press(AppCopy.saveOn);
    await reader.press(AppCopy.visitConfirmRemove);
    expect(reader.controller.state.saved, isEmpty);
    expect(field, findsNothing);
    expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

    await reader.press(AppCopy.visitUndo);
    expect(reader.controller.state.saved, hasLength(1));
    expect(
      reader.controller.state.saved.single.question,
      'Is a walking plan safe for me?',
    );
    expect(find.text(AppCopy.visitUndoNotice), findsNothing);
  });

  testWidgets(
    'unsaving a current-edition story without a question removes it at once '
    'with an inline undo bar that clears when leaving the page',
    (tester) async {
      final reader = await Reader.open(tester);
      await reader.press(AppCopy.saveOff);
      await reader.press(AppCopy.saveOn);
      expect(reader.controller.state.saved, isEmpty);
      expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsNothing);
      expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);

      await reader.press(AppCopy.visitUndo);
      expect(reader.controller.state.saved, hasLength(1));
      expect(find.text(AppCopy.visitUndoNotice), findsNothing);

      await reader.press(AppCopy.saveOn);
      expect(find.text(AppCopy.visitUndoNotice), findsOneWidget);
      await reader.turn();
      expect(reader.controller.lastRemoved, isNull);
      expect(find.text(AppCopy.visitUndoNotice), findsNothing);
    },
  );

  testWidgets(
    'story-page removal confirmation moves focus to Keep saved and returns '
    'focus to Save on cancel',
    (tester) async {
      final reader = await Reader.open(
        tester,
        state: ReaderState(
          saved: [
            SavedStory(
              story: story,
              savedOn: sampleEdition.editionDate,
              question: 'Should I ask about this?',
            ),
          ],
        ),
      );

      await reader.press(AppCopy.saveOn);
      expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'storyKeepSaved');

      await reader.press(AppCopy.visitKeepSaved);
      expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsNothing);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'storySave');
    },
  );

  testWidgets(
    'unsaving Story 1 in Saved mode pins InlineUndoBar in the viewport without '
    'scrolling, including at 320x568 and 3.1x text scale',
    (tester) async {
      final first = sampleEdition.stories[0];
      final second = sampleEdition.stories[1];
      for (final (screen, scale) in [
        (Screen.phone, 1.0),
        (Screen.small, 3.1),
      ]) {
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
        reader.controller.toggleSave(first.id);
        await tester.pumpAndSettle();

        expect(reader.controller.stories.single.id, second.id);
        expect(reader.controller.deck.index, 0);
        final undoBar = tester.getRect(find.byType(UndoRemovalBar));
        expect(undoBar.top, greaterThanOrEqualTo(0));
        expect(undoBar.bottom, lessThanOrEqualTo(screen.size.height + 0.01));
        if (find.byType(Dock).evaluate().isNotEmpty) {
          final dockRect = tester.getRect(find.byType(Dock));
          expect(undoBar.bottom, lessThanOrEqualTo(dockRect.top - 8 + 0.01));
        }
        expectEverythingFits(tester, screen);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('pinned InlineUndoBar hides while the keyboard is visible', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.saveOff);
    await reader.press(AppCopy.saveOn);
    expect(find.byType(UndoRemovalBar), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(find.byType(UndoRemovalBar), findsNothing);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.byType(UndoRemovalBar), findsOneWidget);
  });

  testWidgets('a question ends at 280 characters', (tester) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.saveOff);
    final field = find.byType(CupertinoTextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, '\u{1F469}\u{1F3FD}' * 200);
    await tester.pumpAndSettle();
    expect(find.text(AppCopy.questionCount(280)), findsOneWidget);
    final typed = tester.widget<CupertinoTextField>(field).controller!.text;
    expect(typed.runes, hasLength(280));
  });

  testWidgets('a quiet nod stays on the device and can be taken back', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.nodOff);
    expect(reader.controller.state.nods, [story.id]);
    await reader.press(AppCopy.nodOn);
    expect(reader.controller.state.nods, isEmpty);
  });

  testWidgets('listening reads what is open and stops on every way out', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.listenOff);
    expect(
      reader.device.speaking,
      listenScript(story, withNotes: false, isRetracted: false),
    );
    await reader.press(AppCopy.listenOn);
    expect(reader.device.speaking, isNull);

    await reader.press(AppCopy.layerTwoToggle);
    await reader.press(AppCopy.listenOff);
    expect(
      reader.device.speaking,
      listenScript(story, withNotes: true, isRetracted: false),
    );
    expect(
      reader.device.speaking!.join(' '),
      allOf(
        isNot(contains('NCT00819208')),
        isNot(contains('PMID')),
        isNot(contains('DOI')),
      ),
    );
    reader.device.finishSpeaking();
    await tester.pumpAndSettle();
    expect(reader.button(AppCopy.listenOff), findsOneWidget);

    await reader.press(AppCopy.listenOff);
    await reader.turn();
    expect(reader.device.speaking, isNull);
  });

  testWidgets('listening can pause, resume, and pause on leave', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.listenOff);
    expect(reader.button(AppCopy.listenPause), findsOneWidget);
    expect(reader.button(AppCopy.listenOn), findsOneWidget);
    expect(reader.button(AppCopy.listenOff), findsNothing);

    await reader.press(AppCopy.listenPause);
    expect(reader.device.isPaused, isTrue);
    expect(reader.device.pauses, 1);
    expect(reader.device.speaking, isNotNull);
    expect(reader.button(AppCopy.listenResume), findsOneWidget);
    expect(reader.button(AppCopy.listenOn), findsOneWidget);
    expect(reader.button(AppCopy.listenPause), findsNothing);

    await reader.press(AppCopy.listenResume);
    expect(reader.device.isPaused, isFalse);
    expect(reader.device.resumes, 1);
    expect(reader.button(AppCopy.listenPause), findsOneWidget);
    expect(reader.button(AppCopy.listenOn), findsOneWidget);

    // Leaving pauses active speech without discarding position.
    reader.controller.leave();
    await tester.pumpAndSettle();
    expect(reader.device.isPaused, isTrue);
    expect(reader.device.pauses, 2);
    expect(reader.device.speaking, isNotNull);
    expect(reader.button(AppCopy.listenResume), findsOneWidget);
    expect(reader.button(AppCopy.listenOn), findsOneWidget);

    // Turning a page while paused stops speech and resets to idle.
    await reader.turn();
    expect(reader.device.speaking, isNull);
    expect(reader.device.isPaused, isFalse);
    expect(reader.button(AppCopy.listenOff), findsOneWidget);

    // System cancellation while paused returns cleanly to Listen.
    await reader.press(AppCopy.listenOff);
    await reader.press(AppCopy.listenPause);
    reader.device.finishSpeaking();
    await tester.pumpAndSettle();
    expect(reader.button(AppCopy.listenOff), findsOneWidget);
  });

  testWidgets('toggling study notes stops speaking or paused playback so the '
      'next Listen reads the visible text', (tester) async {
    final reader = await Reader.open(tester);
    final otherStory = sampleEdition.stories[1];

    // Opening study notes while speaking stops speech and resets to Listen.
    await reader.press(AppCopy.listenOff);
    expect(
      reader.device.speaking,
      listenScript(story, withNotes: false, isRetracted: false),
    );
    await reader.press(AppCopy.layerTwoToggle);
    expect(reader.device.speaking, isNull);
    expect(reader.device.isPaused, isFalse);
    expect(reader.controller.speakingStoryId, isNull);
    expect(reader.button(AppCopy.listenOff), findsOneWidget);
    expect(reader.button(AppCopy.listenPause), findsNothing);

    // Tapping Listen again reads the story with study notes included.
    await reader.press(AppCopy.listenOff);
    expect(
      reader.device.speaking,
      listenScript(story, withNotes: true, isRetracted: false),
    );

    // Toggling study notes on a different story does not interrupt playback.
    reader.controller.toggleNotes(otherStory.id);
    await tester.pumpAndSettle();
    expect(reader.controller.isSpeaking(story.id), isTrue);
    expect(reader.device.speaking, isNotNull);

    // Closing study notes while paused also stops speech and resets to Listen.
    await reader.press(AppCopy.listenPause);
    expect(reader.controller.isPaused(story.id), isTrue);
    await reader.press(AppCopy.layerTwoToggle);
    expect(reader.device.speaking, isNull);
    expect(reader.device.isPaused, isFalse);
    expect(reader.controller.speakingStoryId, isNull);
    expect(reader.button(AppCopy.listenOff), findsOneWidget);
    expect(reader.button(AppCopy.listenResume), findsNothing);

    // Next Listen omits study notes again.
    await reader.press(AppCopy.listenOff);
    expect(
      reader.device.speaking,
      listenScript(story, withNotes: false, isRetracted: false),
    );
  });

  testWidgets('Listen controls stay hidden when accessibleNavigation is on', (
    tester,
  ) async {
    final reader = await Reader.open(tester, accessibleNavigation: true);
    expect(reader.button(AppCopy.listenOff), findsNothing);
    expect(reader.button(AppCopy.listenPause), findsNothing);
    expect(reader.button(AppCopy.listenResume), findsNothing);
    expect(reader.button(AppCopy.listenOn), findsNothing);
    expect(reader.button(AppCopy.saveOff), findsOneWidget);
    expect(reader.button(AppCopy.nodOff), findsOneWidget);
  });

  testWidgets('enabling accessibleNavigation during playback stops speech and '
      'hides Listen controls', (tester) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.listenOff);
    expect(reader.controller.isSpeaking(story.id), isTrue);
    expect(reader.device.speaking, isNotNull);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          reduceMotion: true,
          accessibleNavigation: true,
        );
    await tester.pumpAndSettle();

    expect(reader.device.speaking, isNull);
    expect(reader.controller.speakingStoryId, isNull);
    expect(reader.button(AppCopy.listenOff), findsNothing);
    expect(reader.button(AppCopy.listenPause), findsNothing);
    expect(reader.button(AppCopy.listenOn), findsNothing);

    // Disabling accessibleNavigation restores Listen, and enabling it while
    // paused also stops speech.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    await tester.pumpAndSettle();
    expect(reader.button(AppCopy.listenOff), findsOneWidget);

    await reader.press(AppCopy.listenOff);
    await reader.press(AppCopy.listenPause);
    expect(reader.controller.isPaused(story.id), isTrue);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          reduceMotion: true,
          accessibleNavigation: true,
        );
    await tester.pumpAndSettle();

    expect(reader.device.speaking, isNull);
    expect(reader.device.isPaused, isFalse);
    expect(reader.controller.speakingStoryId, isNull);
    expect(reader.button(AppCopy.listenResume), findsNothing);
    expect(reader.button(AppCopy.listenOn), findsNothing);
  });

  testWidgets('pause and resume controls stay accessible on small and large '
      'text screens', (tester) async {
    for (final (screen, scale) in [(Screen.small, 1.0), (Screen.phone, 3.1)]) {
      final reader = await Reader.open(
        tester,
        screen: screen,
        textScale: scale,
      );
      reader.controller.toggleListening(story);
      await tester.pumpAndSettle();
      final speakingRows = [
        reader.place(AppCopy.listenPause),
        reader.place(AppCopy.listenOn),
      ];
      for (final row in speakingRows) {
        expect(row.height, greaterThanOrEqualTo(52));
      }
      expect(speakingRows[1].top - speakingRows[0].bottom, closeTo(8, 0.01));

      reader.controller.pauseListening();
      await tester.pumpAndSettle();
      final pausedRows = [
        reader.place(AppCopy.listenResume),
        reader.place(AppCopy.listenOn),
      ];
      for (final row in pausedRows) {
        expect(row.height, greaterThanOrEqualTo(52));
      }
      expect(pausedRows[1].top - pausedRows[0].bottom, closeTo(8, 0.01));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('listening stops when a newer edition changes the open story', (
    tester,
  ) async {
    Edition later(int minutes, List<Story> stories) => Edition(
      editionDate: sampleEdition.editionDate,
      publishedAt: sampleEdition.publishedAt.add(Duration(minutes: minutes)),
      stories: stories,
      retractedIds: const [],
    );
    final stories = sampleEdition.stories;
    var edition = sampleEdition;
    final reader = await Reader.open(tester, fetch: () => signed(edition));
    Future<void> comeBack() async {
      await tester.runAsync(reader.controller.refresh);
      await tester.pumpAndSettle();
    }

    await reader.press(AppCopy.listenOff);
    edition = later(1, stories);
    await comeBack();
    expect(reader.device.speaking, isNotNull, reason: 'The story is the same');

    edition = later(2, [
      story.withCorrection(
        note: 'An earlier version gave the wrong year.',
        updatedAt: sampleEdition.publishedAt.add(const Duration(minutes: 2)),
      ),
      ...stories.skip(1),
    ]);
    await comeBack();
    expect(reader.device.speaking, isNull, reason: 'Its words have changed');

    await reader.press(AppCopy.listenOff);
    edition = later(3, stories.sublist(1));
    await comeBack();
    expect(reader.device.speaking, isNull, reason: 'It is gone');
    expect(reader.button(AppCopy.listenOff), findsOneWidget);
  });

  testWidgets('listening stops when the open story is no longer saved', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.saveOff);
    await reader.press(AppCopy.listenOff);
    await reader.press(AppCopy.saveOn);
    expect(reader.device.speaking, isNotNull, reason: 'It is still open');
    await reader.press(AppCopy.listenOn);

    await reader.press(AppCopy.saveOff);
    reader.controller.showSavedOnly();
    await tester.pumpAndSettle();
    await reader.press(AppCopy.listenOff);
    await reader.press(AppCopy.saveOn);
    expect(reader.device.speaking, isNull);
  });

  testWidgets('the open story stays open when an earlier one is removed', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    final [first, second, third, ...] = reader.controller.stories;
    for (final it in [first, second, third]) {
      reader.controller.toggleSave(it.id);
    }
    reader.controller.showSavedOnly();
    final [a, b, _] = [...reader.controller.stories];
    await tester.pumpAndSettle();
    await reader.turn();
    await reader.press(AppCopy.listenOff);
    reader.controller.toggleSave(a.id);
    await tester.pumpAndSettle();
    expect(find.text(b.headline), findsOneWidget);
    expect(find.text(AppCopy.storyPosition(1, 2)), findsOneWidget);
    expect(reader.device.speaking, isNotNull);
  });

  testWidgets('a wider choice of topics starts at its first story', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    final last = sampleEdition.stories.last;
    reader.controller
      ..toggleTopic(last.cancerTag)
      ..showEverything();
    await tester.pumpAndSettle();
    expect(find.text(story.headline), findsOneWidget);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
  });

  testWidgets('a page keeps its place while it fades out', (tester) async {
    final reader = await Reader.open(tester, reduceMotion: false);
    final other = sampleEdition.stories.firstWhere(
      (it) => it.cancerTag != story.cancerTag,
    );
    reader.controller.toggleTopic(other.cancerTag);
    expect(reader.controller.stories, isNot(contains(story)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    expect(find.text(story.headline), findsOneWidget);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(story.headline), findsNothing);
  });

  testWidgets('a retracted story warns on its page and aloud', (tester) async {
    final reader = await Reader.open(
      tester,
      state: ReaderState(
        saved: [
          SavedStory(
            story: story,
            savedOn: CalendarDate.parse('2027-01-10'),
            isRetracted: true,
          ),
        ],
        filter: const StoryFilter(savedOnly: true),
      ),
    );
    expect(find.text(AppCopy.retractedSaved), findsOneWidget);
    expect(find.byType(CupertinoTextField), findsNothing);
    expect(find.text(AppCopy.retractedQuestionLabel), findsNothing);
    await reader.press(AppCopy.listenOff);
    expect(reader.device.speaking?.first, AppCopy.retractedSaved);
  });

  testWidgets('a retracted saved story shows a previously saved question read-only '
      'and locks it immediately when retracted on refresh', (tester) async {
    var retract = false;
    final reader = await Reader.open(
      tester,
      fetch: () => signed(
        Edition(
          editionDate: sampleEdition.editionDate,
          publishedAt: retract
              ? sampleEdition.publishedAt.add(const Duration(minutes: 5))
              : sampleEdition.publishedAt,
          stories: retract
              ? sampleEdition.stories.sublist(1)
              : sampleEdition.stories,
          retractedIds: retract ? [story.id] : const [],
        ),
      ),
    );
    await reader.press(AppCopy.saveOff);
    final field = find.byType(CupertinoTextField);
    expect(field, findsOneWidget);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'Question written before retraction.');
    await tester.pumpAndSettle();

    // Switch to Saved mode so the story remains visible after retraction.
    reader.controller.showSavedOnly();
    await tester.pumpAndSettle();

    retract = true;
    await reader.controller.refresh();
    await tester.pumpAndSettle();

    expect(find.text(AppCopy.retractedSaved), findsOneWidget);
    expect(find.byType(CupertinoTextField), findsNothing);
    expect(find.text(AppCopy.retractedQuestionLabel), findsOneWidget);
    expect(find.text('Question written before retraction.'), findsOneWidget);

    // Removal confirmation still appears for a retracted story with a question.
    await reader.press(AppCopy.saveOn);
    expect(find.text(AppCopy.visitRemoveConfirmQuestion), findsOneWidget);
  });

  testWidgets('a correction stands before the story', (tester) async {
    final corrected = sampleEdition.stories.first.withCorrection(
      note: 'An earlier version gave the wrong year.',
      updatedAt: sampleEdition.publishedAt,
    );
    await Reader.open(
      tester,
      screen: Screen.tablet,
      fetch: () => signed(
        Edition(
          editionDate: sampleEdition.editionDate,
          publishedAt: sampleEdition.publishedAt,
          stories: [corrected],
          retractedIds: const [],
        ),
      ),
    );
    final note = find.textContaining('gave the wrong year', findRichText: true);
    expect(note, findsOneWidget);
    expect(
      tester.getRect(note).bottom,
      lessThan(tester.getRect(find.text(story.whyItMatters)).top),
    );
  });

  testWidgets('actions stand in rows, and in one column when text is large '
      'or the page is narrow', (tester) async {
    final wide = await Reader.open(tester);
    expect(wide.place(AppCopy.listenOff).top, wide.place(AppCopy.saveOff).top);
    await tester.pumpWidget(const SizedBox());

    for (final (screen, scale) in [(Screen.small, 1.0), (Screen.phone, 1.6)]) {
      final reader = await Reader.open(
        tester,
        screen: screen,
        textScale: scale,
      );
      final rows = [
        for (final name in [AppCopy.listenOff, AppCopy.saveOff, AppCopy.nodOff])
          reader.place(name),
      ];
      expect({for (final row in rows) row.left}, hasLength(1));
      expect({for (final row in rows) row.width}, hasLength(1));
      for (final row in rows) {
        expect(row.height, greaterThanOrEqualTo(52));
      }
      expect(rows[1].top - rows[0].bottom, closeTo(8, 0.01));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('text runs in one column of at most 680 points', (tester) async {
    await Reader.open(tester, screen: Screen.tablet);
    final why = tester.getRect(find.text(story.whyItMatters));
    expect(why.width, lessThanOrEqualTo(680));
    expect(why.left, greaterThanOrEqualTo((1024 - 680) / 2));
  });
}
