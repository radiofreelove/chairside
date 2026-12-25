import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/contrast.dart';
import 'support/fit.dart';
import 'support/reader.dart';

void main() {
  final savedTwo = ReaderState(
    filter: const StoryFilter(savedOnly: true),
    saved: [
      SavedStory(
        story: scalpCoolingStory,
        savedOn: CalendarDate.parse('2027-01-03'),
      ),
      SavedStory(
        story: exerciseColonStory,
        savedOn: CalendarDate.parse('2027-01-02'),
      ),
    ],
  );

  BoxDecoration? activeDockDecoration(WidgetTester tester, String label) {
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

  testWidgets('topic filter shows page-1 banner, worded active dock button, '
      'and filtered resting page', (tester) async {
    final topics = {CancerTag.breast, CancerTag.lung};
    final matching = [
      for (final story in sampleEdition.stories)
        if (topics.contains(story.cancerTag)) story,
    ];
    expect(matching.length, greaterThanOrEqualTo(2));

    final reader = await Reader.open(
      tester,
      state: ReaderState(filter: StoryFilter(topics: topics)),
    );

    // Page 1 shows edition date, shaded filter banner, and worded active dock button.
    expect(
      find.text(formatEditionDate(sampleEdition.editionDate)),
      findsOneWidget,
    );
    expect(
      find.text(AppCopy.filterBannerTopics(matching.length, 'Breast, Lung')),
      findsOneWidget,
    );
    expect(reader.button(AppCopy.filterClear), findsOneWidget);
    expect(reader.button(AppCopy.dockFilterCount(2)), findsOneWidget);

    final box = activeDockDecoration(tester, AppCopy.dockFilterCount(2));
    expect(box, isNotNull);
    expect(box!.color, ChairsidePalette.daylight.wash);
    expect(
      (box.border as Border?)?.top.color,
      ChairsidePalette.daylight.controlBorder,
    );

    // Later page omits the page-1 banner but keeps the active dock button.
    await reader.turn();
    expect(
      find.text(AppCopy.filterBannerTopics(matching.length, 'Breast, Lung')),
      findsNothing,
    );
    expect(reader.button(AppCopy.dockFilterCount(2)), findsOneWidget);

    // Resting page shows filtered end copy and Back to today's edition button.
    await reader.turn(matching.length - 1);
    expect(find.text(AppCopy.railEndFiltered), findsOneWidget);
    expect(find.text(AppCopy.endCardFilteredHeadline), findsOneWidget);
    expect(reader.button(AppCopy.backToToday), findsOneWidget);

    // Tapping Back to today's edition restores the full edition.
    await reader.press(AppCopy.backToToday);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    expect(reader.button(AppCopy.dockFilter), findsOneWidget);
    expect(activeDockDecoration(tester, AppCopy.dockFilter), isNull);
  });

  testWidgets('topic filter banner clears filter in one tap', (tester) async {
    final reader = await Reader.open(
      tester,
      state: const ReaderState(filter: StoryFilter(topics: {CancerTag.lung})),
    );
    expect(find.text(AppCopy.filterBannerTopics(1, 'Lung')), findsOneWidget);
    await reader.press(AppCopy.filterClear);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    expect(reader.button(AppCopy.dockFilter), findsOneWidget);
  });

  testWidgets('saved mode replaces masthead date, shows shaded banner, '
      'active Saved dock button, and saved resting page', (tester) async {
    final reader = await Reader.open(tester, state: savedTwo);

    // Masthead shows Saved stories instead of today's edition date.
    expect(find.text(AppCopy.mastheadSaved), findsOneWidget);
    expect(
      find.text(formatEditionDate(sampleEdition.editionDate)),
      findsNothing,
    );

    // Page 1 shows shaded saved banner and active Saved dock button.
    expect(find.text(AppCopy.filterBannerSaved(2)), findsOneWidget);
    expect(reader.button(AppCopy.backToToday), findsOneWidget);
    expect(reader.button(AppCopy.filterSaved), findsOneWidget);

    final box = activeDockDecoration(tester, AppCopy.filterSaved);
    expect(box, isNotNull);
    expect(box!.color, ChairsidePalette.daylight.wash);
    expect(
      (box.border as Border?)?.top.color,
      ChairsidePalette.daylight.controlBorder,
    );

    // Resting page shows saved end copy and Back to today's edition button.
    await reader.turn(2);
    expect(find.text(AppCopy.railEndSaved), findsOneWidget);
    expect(find.text(AppCopy.endCardSavedHeadline), findsOneWidget);
    expect(reader.button(AppCopy.backToToday), findsOneWidget);

    await reader.press(AppCopy.backToToday);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
    expect(
      find.text(formatEditionDate(sampleEdition.editionDate)),
      findsOneWidget,
    );
    expect(find.text(AppCopy.mastheadSaved), findsNothing);
  });

  testWidgets('saved mode banner and active dock meet contrast and fit '
      'from small screen up to 3.1x text scale', (tester) async {
    for (final scale in const [1.0, 1.6, 3.1]) {
      final reader = await Reader.open(
        tester,
        screen: Screen.small,
        textScale: scale,
        state: savedTwo,
      );
      expectEverythingFits(tester, Screen.small);
      if (scale == 1.0) {
        await expectContrast(tester, atLeast: 6, floating: [Dock.shapeKey]);
      }
      await reader.turn(2);
      expectEverythingFits(tester, Screen.small);
    }
  });

  testWidgets('multi-topic Filter (13) fits on small screen across scales', (
    tester,
  ) async {
    final allTopics = ReaderState(
      filter: StoryFilter(topics: CancerTag.values.toSet()),
    );
    for (final scale in const [1.0, 1.6, 3.1]) {
      await Reader.open(
        tester,
        screen: Screen.small,
        textScale: scale,
        state: allTopics,
      );
      expectEverythingFits(tester, Screen.small);
    }
  });
}
