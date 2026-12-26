import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reader.dart';

/// Tall enough that a screen reader has a whole page before it.
Future<Reader> _open(WidgetTester tester, {ReaderState? state}) async {
  final reader = await Reader.open(tester, state: state ?? const ReaderState());
  tester.view.physicalSize = const Size(393, 6000);
  await tester.pumpAndSettle();
  return reader;
}

const _tools = [
  'button: ${AppCopy.dockFilter}',
  'button: ${AppCopy.dockComfort}',
  'button: ${AppCopy.dockVisitPrep}',
  'button: ${AppCopy.dockAbout}',
];

bool _hasRing(Reader reader, String label) =>
    reader.tester
        .widget<CustomPaint>(
          find
              .descendant(
                of: reader.button(label),
                matching: find.byType(CustomPaint),
              )
              .first,
        )
        .foregroundPainter !=
    null;

void main() {
  final story = sampleEdition.stories.first;

  testWidgets('a page reads from its name to the way on', (tester) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    expect(reader.heard, [
      'heading 1: ${AppCopy.mastheadTitle}',
      'text: Friday, 15 January',
      'text: ${AppCopy.mastheadPresenceLine}',
      'text: ${AppCopy.mastheadDisclaimer}',
      'news: Story 1 of 6',
      'text: ${story.badgeLine}',
      'heading 2: ${story.headline}',
      'text: Strong evidence, step 3 of 4',
      'text: ${story.whyItMatters}',
      for (final item in story.keyTakeaways) 'text: ${item.label} ${item.text}',
      'heading 3: ${AppCopy.glossaryHeading}',
      for (final item in story.glossary)
        'button: ${item.term} (${AppCopy.glossaryHint})',
      'button: ${AppCopy.listenOff}',
      'button: ${AppCopy.saveOff}',
      'button: ${AppCopy.nodOff}',
      'folded button: ${AppCopy.layerTwoToggle}',
      'text: ${AppCopy.verificationFooter}',
      ..._tools,
      'button: ${AppCopy.dockNext}',
    ]);
    semantics.dispose();
  });

  testWidgets('open notes have headings, and words say what they do', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    await reader.press(AppCopy.layerTwoToggle);
    final source = story.primarySource;
    final heard = reader.heard;
    final from = heard.indexOf('open button: ${AppCopy.layerTwoToggle}');
    expect(heard.sublist(from + 1, heard.length - 6), [
      'heading 3: ${AppCopy.howItWorks}',
      'text: ${story.howItWorks}',
      'heading 3: ${AppCopy.whatsMissing}',
      'text: ${story.whatsMissing}',
      'heading 3: ${AppCopy.sourceHeading}',
      'text: ${source.title}',
      'text: ${formatSourceCitation(source, nonBreakingDots: true)}',
      'link: ${AppCopy.sourceLink} (${AppCopy.sourceLinkHint})',
      'text: ${auditLine(story.audit)}',
    ]);
    semantics.dispose();
  });

  testWidgets('the dock reads the same for either hand', (tester) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    await reader.turn();
    const dock = [
      ..._tools,
      'button: ${AppCopy.dockPrevious}',
      'button: ${AppCopy.dockNext}',
    ];
    List<String> lastSix() => reader.heard.sublist(reader.heard.length - 6);
    expect(lastSix(), dock);
    reader.controller.updateComfort(thumbSide: ThumbSide.left);
    await tester.pumpAndSettle();
    expect(lastSix(), dock);
    semantics.dispose();
  });

  testWidgets('a new page says where the reader is', (tester) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    await reader.turn();
    expect(reader.heard, contains('news: Story 2 of 6'));
    await reader.turn(5);
    expect(reader.heard, [
      'heading 1: ${AppCopy.mastheadTitle}',
      'news: ${AppCopy.railEnd}',
      'heading 2: ${AppCopy.endCardHeadline}',
      'text: ${AppCopy.endCardReminder}',
      ..._tools,
      'button: ${AppCopy.dockPrevious}',
      'button: ${AppCopy.dockTop}',
    ]);
    semantics.dispose();
  });

  testWidgets('a sheet keeps a screen reader inside, and says Done once', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    final word = story.glossary.first;
    await reader.press(word.term);
    expect(reader.heard, [
      'heading 1: ${word.term}',
      'text: ${word.definition}',
      'button: ${AppCopy.sheetClose}',
    ]);
    semantics.dispose();
  });

  testWidgets('choices say what is chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    await reader.press(AppCopy.dockComfort);
    expect(reader.heard, [
      'heading 1: ${AppCopy.comfortTitle}',
      'heading 2: ${AppCopy.comfortLook}',
      'chosen: ${AppCopy.lookMatch}',
      'choice: ${AppCopy.lookDaylight}',
      'choice: ${AppCopy.lookEvening}',
      'heading 2: ${AppCopy.comfortText}',
      'chosen: ${AppCopy.textStandard}',
      'choice: ${AppCopy.textLarger}',
      'choice: ${AppCopy.textLargest}',
      'heading 2: ${AppCopy.comfortHand}',
      'chosen: ${AppCopy.handRight}',
      'choice: ${AppCopy.handLeft}',
      'button: ${AppCopy.sheetClose}',
    ]);
    await reader.press(AppCopy.sheetClose);

    await reader.press(AppCopy.dockFilter);
    expect(
      reader.heard,
      contains('on: ${AppCopy.filterCountAccessible(AppCopy.filterAll, 6)}'),
    );
    expect(reader.heard, contains('button: ${AppCopy.filterDone(6)}'));
    await reader.press(AppCopy.filterCount(CancerTag.lung.wire, 1));
    expect(
      reader.heard,
      contains('off: ${AppCopy.filterCountAccessible(AppCopy.filterAll, 6)}'),
    );
    expect(
      reader.heard,
      contains('on: ${AppCopy.filterCountAccessible(CancerTag.lung.wire, 1)}'),
    );
    expect(reader.heard, contains('button: ${AppCopy.filterDone(1)}'));
    semantics.dispose();
  });

  testWidgets('a private question has a name', (tester) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    await reader.press(AppCopy.saveOff);
    expect(
      reader.heard,
      containsAllInOrder([
        'field: ${AppCopy.privateNoteLabel}',
        'text: ${AppCopy.questionCount(0)}',
      ]),
    );
    semantics.dispose();
  });

  testWidgets('visit note announces its limit, live count, and trim notice', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final reader = await _open(tester);
    await reader.press(AppCopy.dockVisitPrep);
    expect(
      reader.heard,
      containsAllInOrder([
        'field: ${AppCopy.visitNoteLabel}',
        'text: ${AppCopy.questionCount(0, limit: maxVisitNoteLength)}',
      ]),
    );

    final field = find.descendant(
      of: find.byType(ReaderSheet),
      matching: find.byType(CupertinoTextField),
    );
    await tester.enterText(field, 'a' * (maxVisitNoteLength + 10));
    await tester.pumpAndSettle();
    expect(
      reader.heard,
      contains('news: ${AppCopy.textTrimmed(maxVisitNoteLength)}'),
    );

    await tester.enterText(field, 'a' * (maxVisitNoteLength - 1));
    await tester.pumpAndSettle();
    expect(
      reader.heard,
      isNot(contains('news: ${AppCopy.textTrimmed(maxVisitNoteLength)}')),
    );
    semantics.dispose();
  });

  testWidgets('visit prep names each saved story field and remove button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final first = sampleEdition.stories[0];
    final second = sampleEdition.stories[1];
    final reader = await _open(
      tester,
      state: ReaderState(
        saved: [
          SavedStory(story: first, savedOn: sampleEdition.editionDate),
          SavedStory(story: second, savedOn: sampleEdition.editionDate),
        ],
      ),
    );
    await reader.press(AppCopy.dockVisitPrep);
    expect(
      reader.heard,
      containsAllInOrder([
        'heading 2: ${first.headline}',
        'field: ${AppCopy.visitQuestionLabel(first.headline)}',
        'button: ${AppCopy.visitReadStoryLabel(first.headline)}',
        'link: ${AppCopy.visitSourceLinkLabel(first.headline)} '
            '(${AppCopy.sourceLinkHint})',
        'button: ${AppCopy.visitRemoveStory(first.headline)}',
        'heading 2: ${second.headline}',
        'field: ${AppCopy.visitQuestionLabel(second.headline)}',
        'button: ${AppCopy.visitReadStoryLabel(second.headline)}',
        'link: ${AppCopy.visitSourceLinkLabel(second.headline)} '
            '(${AppCopy.sourceLinkHint})',
        'button: ${AppCopy.visitRemoveStory(second.headline)}',
      ]),
    );
    await tester.tap(
      find.bySemanticsLabel(AppCopy.visitRemoveStory(first.headline)),
    );
    await tester.pumpAndSettle();
    expect(
      reader.heard,
      contains('news: ${AppCopy.visitRemoved(first.headline)}'),
    );
    semantics.dispose();
  });

  testWidgets(
    'RemovalConfirmation exposes its prompt as a live region in Visit prep '
    'and StorySheet',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final first = sampleEdition.stories[0];
      final reader = await _open(
        tester,
        state: ReaderState(
          saved: [
            SavedStory(
              story: first,
              savedOn: sampleEdition.editionDate,
              question: 'Should we discuss this?',
            ),
          ],
        ),
      );

      await reader.press(AppCopy.saveOn);
      expect(
        reader.heard,
        contains('news: ${AppCopy.visitRemoveConfirmQuestion}'),
      );
      await reader.press(AppCopy.visitKeepSaved);

      await reader.press(AppCopy.dockVisitPrep);
      await tester.tap(
        find.bySemanticsLabel(AppCopy.visitRemoveStory(first.headline)),
      );
      await tester.pumpAndSettle();
      expect(
        reader.heard,
        contains('news: ${AppCopy.visitRemoveConfirmQuestion}'),
      );
      semantics.dispose();
    },
  );

  testWidgets(
    'everything works from a keyboard, with a ring around the focus',
    (tester) async {
      final reader = await Reader.open(tester);

      for (var i = 0; i < 40 && !_hasRing(reader, AppCopy.dockNext); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(_hasRing(reader, AppCopy.dockNext), isTrue);
      expect(_hasRing(reader, AppCopy.dockFilter), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text(AppCopy.storyPosition(2, 6)), findsOneWidget);
    },
  );

  testWidgets('PrivateField shows a focus ring when focused by keyboard', (
    tester,
  ) async {
    final reader = await Reader.open(tester);
    await reader.press(AppCopy.saveOff);

    FocusRing fieldRing() => tester.widget<FocusRing>(
      find.descendant(
        of: find.byType(PrivateField),
        matching: find.byType(FocusRing),
      ),
    );

    CustomPaint fieldPaint() => tester.widget<CustomPaint>(
      find
          .descendant(
            of: find.byType(PrivateField),
            matching: find.byType(CustomPaint),
          )
          .first,
    );

    expect(fieldRing().isFocused, isFalse);
    expect(fieldPaint().foregroundPainter, isNull);

    for (var i = 0; i < 40 && !fieldRing().isFocused; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(fieldRing().isFocused, isTrue);
    expect(fieldPaint().foregroundPainter, isNotNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(fieldRing().isFocused, isFalse);
    expect(fieldPaint().foregroundPainter, isNull);
  });

  for (final screen in [Screen.phone, Screen.tablet]) {
    testWidgets('${screen.name}: Tab visits Dock in the same order for either '
        'hand', (tester) async {
      final reader = await Reader.open(tester, screen: screen);
      await reader.turn();

      const dockLabels = [
        AppCopy.dockFilter,
        AppCopy.dockComfort,
        AppCopy.dockVisitPrep,
        AppCopy.dockAbout,
        AppCopy.dockPrevious,
        AppCopy.dockNext,
      ];

      Future<List<String>> tabThroughDock() async {
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final visited = <String>[];
        for (var i = 0; i < 40 && visited.length < dockLabels.length; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();
          for (final label in dockLabels) {
            if (_hasRing(reader, label) &&
                (visited.isEmpty || visited.last != label)) {
              visited.add(label);
            }
          }
        }
        return visited;
      }

      expect(await tabThroughDock(), dockLabels);

      reader.controller.updateComfort(thumbSide: ThumbSide.left);
      await tester.pumpAndSettle();
      expect(await tabThroughDock(), dockLabels);
    });
  }

  testWidgets('Previous from story 2 hands keyboard focus to story 1', (
    tester,
  ) async {
    final reader = await _open(tester);
    await reader.turn();
    expect(find.text(AppCopy.storyPosition(2, 6)), findsOneWidget);

    for (var i = 0; i < 40 && !_hasRing(reader, AppCopy.dockPrevious); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(_hasRing(reader, AppCopy.dockPrevious), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    expect(reader.button(AppCopy.dockPrevious), findsNothing);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused, isNotNull);
    expect(focused!.debugLabel, 'page');
    expect(
      focused.context?.findAncestorWidgetOfExactType<Masthead>(),
      isNotNull,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(_hasRing(reader, story.glossary.first.term), isTrue);
  });

  testWidgets('opening a sheet right after a turn cancels page focus handoff', (
    tester,
  ) async {
    final reader = await Reader.open(tester, reduceMotion: false);
    await tester.tap(reader.button(AppCopy.dockNext));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(reader.button(AppCopy.dockFilter));
    await tester.pumpAndSettle();

    expect(find.byKey(ReaderSheet.shapeKey), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused?.debugLabel, isNot('page'));
  });

  testWidgets('rapid page turns cancel stale handoffs and land on final page', (
    tester,
  ) async {
    final reader = await Reader.open(tester, reduceMotion: false);
    await tester.tap(reader.button(AppCopy.dockNext));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(reader.button(AppCopy.dockNext));
    await tester.pumpAndSettle();

    expect(find.text(AppCopy.storyPosition(3, 6)), findsOneWidget);
    final focused = FocusManager.instance.primaryFocus;
    expect(focused, isNotNull);
    expect(focused!.debugLabel, 'page');
    expect(
      focused.context?.findAncestorWidgetOfExactType<Masthead>(),
      isNotNull,
    );
  });

  testWidgets(
    'a retracted saved story adds a live notice and prefixes the visit prep '
    'dock accessible name with the visible count label',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final reader = await _open(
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
      final visible = AppCopy.dockVisitPrepCount(1);
      final spoken = AppCopy.dockVisitPrepRetracted(1);
      expect(spoken, startsWith(visible));
      expect(find.text(visible), findsOneWidget);
      expect(
        reader.heard,
        containsAllInOrder([
          'news: ${AppCopy.retractedSavedNotice}',
          'button: ${AppCopy.reviewVisitPrep}',
          'button: $spoken',
        ]),
      );
      expect(reader.heard, isNot(contains('button: ${AppCopy.dockVisitPrep}')));
      semantics.dispose();
    },
  );

  testWidgets(
    'multiple retracted saved stories expose the plural count prefix on both '
    'the floating dock and stacked dock rows',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final retractedState = ReaderState(
        saved: [
          SavedStory(
            story: sampleEdition.stories.first,
            savedOn: CalendarDate.parse('2027-01-10'),
            isRetracted: true,
          ),
          SavedStory(
            story: sampleEdition.stories.last,
            savedOn: CalendarDate.parse('2027-01-10'),
            isRetracted: true,
          ),
        ],
      );
      final visible = AppCopy.dockVisitPrepCount(2);
      final spoken = AppCopy.dockVisitPrepRetracted(2);
      expect(spoken, startsWith(visible));

      final compact = await _open(tester, state: retractedState);
      expect(find.byType(Dock), findsOneWidget);
      expect(find.text(visible), findsOneWidget);
      expect(compact.heard, contains('button: $spoken'));
      expect(
        compact.heard,
        isNot(contains('button: ${AppCopy.dockVisitPrep}')),
      );

      final stacked = await Reader.open(
        tester,
        state: retractedState,
        textScale: 3.1,
      );
      expect(find.byType(DockRows), findsOneWidget);
      await tester.ensureVisible(find.byType(DockRows));
      await tester.pumpAndSettle();
      expect(find.text(visible), findsOneWidget);
      expect(stacked.heard, contains('button: $spoken'));
      expect(
        stacked.heard,
        isNot(contains('button: ${AppCopy.dockVisitPrep}')),
      );
      semantics.dispose();
    },
  );

  testWidgets(
    'the dock keeps its exact geometry when a saved story is retracted',
    (tester) async {
      final normal = await Reader.open(tester);
      final normalDock = tester.getRect(find.byKey(Dock.shapeKey));
      final normalVisit = normal.place(AppCopy.dockVisitPrep);

      final retracted = await Reader.open(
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
      final retractedDock = tester.getRect(find.byKey(Dock.shapeKey));
      final retractedVisit = retracted.place(AppCopy.dockVisitPrepCount(1));
      expect(retractedDock, normalDock);
      expect(retractedVisit, normalVisit);
    },
  );

  testWidgets(
    'a non-first saved story reads Saved stories and the filter banner before the story',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final reader = await _open(
        tester,
        state: ReaderState(
          filter: const StoryFilter(savedOnly: true),
          saved: [
            SavedStory(
              story: scalpCoolingStory,
              savedOn: sampleEdition.editionDate,
            ),
            SavedStory(
              story: exerciseColonStory,
              savedOn: sampleEdition.editionDate,
            ),
          ],
        ),
      );
      await reader.turn();
      expect(
        reader.heard,
        containsAllInOrder([
          'heading 1: ${AppCopy.mastheadTitle}',
          'text: ${AppCopy.mastheadSaved}',
          'news: ${AppCopy.storyPosition(2, 2)}',
          'text: ${AppCopy.filterBannerSaved(2)}',
          'button: ${AppCopy.backToToday}',
          'heading 2: ${exerciseColonStory.headline}',
        ]),
      );
      semantics.dispose();
    },
  );
}
