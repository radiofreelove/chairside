import 'dart:async';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/reader.dart';

typedef _Steps = Future<void> Function(Reader reader);

/// Opens the app, takes [steps], and compares the screen with its picture.
///
/// After a change that is meant to look different, run
/// `flutter test --update-goldens test/pictures_test.dart` and look at every
/// picture that changed.
void _picture(
  String name, {
  Screen screen = Screen.phone,
  Look look = Look.daylight,
  double textScale = 1,
  bool reduceTransparency = false,
  bool boldText = false,
  ReaderState state = const ReaderState(),
  FetchEdition? fetch,
  DateTime? now,
  _Steps? steps,
}) => testWidgets(name, (tester) async {
  final reader = await Reader.open(
    tester,
    screen: screen,
    textScale: textScale,
    look: look,
    reduceTransparency: reduceTransparency,
    boldText: boldText,
    state: state,
    fetch: fetch,
    now: now,
  );
  await steps?.call(reader);
  await expectLater(
    find.byType(ChairsideTwin),
    matchesGoldenFile('pictures/$name.png'),
  );
});

/// The reader's own things: two saved stories, a question, and a note.
final _withSavedStories = ReaderState(
  saved: [
    SavedStory(
      story: scalpCoolingStory,
      savedOn: sampleEdition.editionDate,
      question: 'Does our infusion center offer scalp cooling?',
    ),
    SavedStory(story: exerciseColonStory, savedOn: sampleEdition.editionDate),
  ],
  visitNote: 'Ask about the new pill schedule.',
);

void main() {
  for (final look in Look.values) {
    _picture('first-story-${look.name}', look: look);
    _picture('later-story-${look.name}', look: look, steps: (r) => r.turn());
    _picture('end-${look.name}', look: look, steps: (r) => r.turn(6));
    _picture(
      'comfort-${look.name}',
      look: look,
      steps: (r) => r.press(AppCopy.dockComfort),
    );
  }

  _picture(
    'study-notes',
    steps: (r) async {
      await r.press(AppCopy.layerTwoToggle);
      await r.scroll(620);
    },
  );
  _picture(
    'saved-story',
    look: Look.evening,
    state: _withSavedStories,
    steps: (r) => r.scroll(560),
  );
  _picture(
    'saved-later-story',
    state: ReaderState(
      filter: const StoryFilter(savedOnly: true),
      saved: _withSavedStories.saved,
    ),
    steps: (r) => r.turn(),
  );
  _picture(
    'saved-later-story-largest-text',
    screen: Screen.small,
    textScale: 3.1,
    state: ReaderState(
      filter: const StoryFilter(savedOnly: true),
      saved: _withSavedStories.saved,
    ),
    steps: (r) => r.turn(),
  );
  _picture(
    'filtered-later-story',
    state: const ReaderState(
      filter: StoryFilter(topics: {CancerTag.breast, CancerTag.lung}),
    ),
    steps: (r) => r.turn(),
  );
  _picture('filter', steps: (r) => r.press(AppCopy.dockFilter));
  _picture(
    'visit-prep',
    state: _withSavedStories,
    steps: (r) => r.press(AppCopy.dockVisitPrep),
  );
  _picture(
    'visit-prep-confirm-undo',
    state: ReaderState(
      saved: [
        SavedStory(
          story: scalpCoolingStory,
          savedOn: sampleEdition.editionDate,
          question: 'Does our infusion center offer scalp cooling?',
        ),
        SavedStory(
          story: exerciseColonStory,
          savedOn: sampleEdition.editionDate,
        ),
        SavedStory(
          story: lungApprovalStory,
          savedOn: sampleEdition.editionDate,
        ),
      ],
      visitNote: 'Ask about the new pill schedule.',
    ),
    steps: (r) async {
      await r.press(AppCopy.dockVisitPrep);
      final removeThird = find.bySemanticsLabel(
        AppCopy.visitRemoveStory(lungApprovalStory.headline),
      );
      await r.tester.ensureVisible(removeThird);
      await r.tester.pumpAndSettle();
      await r.tester.tap(removeThird);
      await r.tester.pumpAndSettle();

      final removeFirst = find.bySemanticsLabel(
        AppCopy.visitRemoveStory(scalpCoolingStory.headline),
      );
      await r.tester.ensureVisible(removeFirst);
      await r.tester.pumpAndSettle();
      await r.tester.tap(removeFirst);
      await r.tester.pumpAndSettle();
      await r.tester.ensureVisible(find.text(AppCopy.visitTitle).last);
      await r.tester.pumpAndSettle();
    },
  );
  _picture('about', steps: (r) => r.press(AppCopy.dockAbout));
  _picture(
    'glossary',
    steps: (r) => r.press(sampleEdition.stories.first.glossary.first.term),
  );
  _picture(
    'left-hand',
    state: const ReaderState(
      comfort: ComfortPreferences(thumbSide: ThumbSide.left),
    ),
    steps: (r) => r.turn(),
  );
  _picture('solid', reduceTransparency: true, steps: (r) => r.scroll(300));
  _picture('bold-text', boldText: true);

  _picture(
    'could-not-check',
    fetch: () async => Uint8List.fromList(const [1, 2, 3]),
  );
  _picture(
    'offline',
    state: ReaderState(edition: sampleEdition),
    fetch: () async => throw const NoConnectionException(),
  );
  _picture(
    'stale-later-story',
    now: sampleNow.add(const Duration(days: 2)),
    steps: (r) => r.turn(),
  );
  _picture(
    'stale-end',
    now: sampleNow.add(const Duration(days: 2)),
    steps: (r) => r.turn(6),
  );
  testWidgets('checking-later-story', (tester) async {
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
    await tester.tap(reader.button(AppCopy.retry));
    await tester.pump();
    await expectLater(
      find.byType(ChairsideTwin),
      matchesGoldenFile('pictures/checking-later-story.png'),
    );
  });
  _picture(
    'no-stories',
    fetch: () => signed(
      Edition(
        editionDate: sampleEdition.editionDate,
        publishedAt: sampleEdition.publishedAt,
        stories: const [],
        retractedIds: const [],
      ),
    ),
  );

  _picture('small-first-story', screen: Screen.small);
  _picture('small-later-story', screen: Screen.small, steps: (r) => r.turn());
  _picture('medium-text', textScale: 1.5, steps: (r) => r.turn());
  _picture('large-first-story', screen: Screen.large, textScale: 1.35);

  _picture('largest-text-top', screen: Screen.small, textScale: 3.1);
  _picture(
    'largest-text-story',
    screen: Screen.small,
    textScale: 3.1,
    look: Look.evening,
    steps: (r) => r.scroll(760),
  );
  _picture(
    'largest-text-rows',
    screen: Screen.small,
    textScale: 3.1,
    steps: (r) => r.scroll(20000),
  );
  _picture(
    'largest-text-sheet',
    screen: Screen.small,
    textScale: 3.1,
    steps: (r) async {
      await r.scroll(20000);
      await r.press(AppCopy.dockFilter);
    },
  );
  _picture(
    'largest-text-end',
    screen: Screen.small,
    textScale: 3.1,
    steps: (r) => r.turn(6),
  );

  _picture('tablet-first-story', screen: Screen.tablet);
  _picture(
    'tablet-later-story',
    screen: Screen.tablet,
    look: Look.evening,
    steps: (r) => r.turn(),
  );
  _picture('tablet-end', screen: Screen.tablet, steps: (r) => r.turn(6));
  _picture(
    'tablet-visit-prep',
    screen: Screen.tablet,
    state: _withSavedStories,
    steps: (r) => r.press(AppCopy.dockVisitPrep),
  );
}
