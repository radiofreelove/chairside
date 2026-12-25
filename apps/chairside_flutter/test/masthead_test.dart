import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/contrast.dart';
import 'support/reader.dart';

void main() {
  Rect header(WidgetTester tester) =>
      tester.getRect(find.byKey(Masthead.shapeKey));

  testWidgets('the first story opens under the name, the day, and the notice', (
    tester,
  ) async {
    await Reader.open(tester);
    for (final words in [
      AppCopy.mastheadTitle,
      'Friday, 15 January',
      AppCopy.mastheadPresenceLine,
      AppCopy.mastheadDisclaimer,
      AppCopy.storyPosition(1, 6),
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
  });

  testWidgets('it takes less than a quarter of the smallest screen', (
    tester,
  ) async {
    await Reader.open(tester, screen: Screen.small);
    final notice = tester.getRect(find.text(AppCopy.mastheadDisclaimer));
    expect(notice.bottom - Screen.small.top, lessThan(568 / 4));
    // The story begins well above the dock.
    final dock = tester.getRect(find.byKey(Dock.shapeKey));
    final story = tester.getRect(find.byKey(StorySheet.headlineKey));
    expect(story.top, lessThan(dock.top - 60));
  });

  testWidgets('it folds into a strip of 72 points that stays', (tester) async {
    final reader = await Reader.open(tester);
    expect(header(tester).height, greaterThan(180));
    await reader.scroll(600);
    expect(header(tester).top, 0);
    expect(header(tester).height, Screen.phone.top + 72);
    expect(
      find.text(AppCopy.storyPosition(1, 6)).hitTestable(),
      findsOneWidget,
    );
    expect(find.text(AppCopy.mastheadPresenceLine).hitTestable(), findsNothing);
  });

  for (final reduceMotion in [true, false]) {
    testWidgets('its words are all there or gone wherever the reader stops, '
        '${reduceMotion ? 'without' : 'with'} motion', (tester) async {
      final reader = await Reader.open(tester, reduceMotion: reduceMotion);
      final last = find.text(AppCopy.mastheadDisclaimer);
      expect(last, findsOneWidget);
      var stops = 0;
      while (header(tester).height > Screen.phone.top + 72) {
        await reader.scroll(9);
        stops++;
        await expectContrast(tester, atLeast: 6, floating: [Dock.shapeKey]);
        final place = tester.getRect(find.byType(ProgressRail));
        for (final words in [
          'Friday, 15 January',
          AppCopy.mastheadPresenceLine,
          AppCopy.mastheadDisclaimer,
        ]) {
          if (find.text(words).evaluate().isEmpty) continue;
          final line = tester.getRect(find.text(words));
          expect(line.bottom, lessThan(place.top), reason: words);
        }
      }
      expect(stops, greaterThan(5));
      expect(last, findsNothing);
    });
  }

  testWidgets('a notice stands under a whole header', (tester) async {
    await Reader.open(
      tester,
      fetch: () async => throw const NoConnectionException(),
    );
    expect(find.text(AppCopy.offlineEmpty), findsOneWidget);
    expect(find.text(AppCopy.mastheadPresenceLine), findsOneWidget);
    expect(find.text(AppCopy.mastheadDisclaimer), findsOneWidget);
  });

  testWidgets('later stories start with the strip', (tester) async {
    final reader = await Reader.open(tester);
    await reader.turn();
    expect(header(tester).height, Screen.phone.top + 72);
    expect(find.text(AppCopy.mastheadDisclaimer), findsNothing);
    expect(find.text(AppCopy.storyPosition(2, 6)), findsOneWidget);
  });

  testWidgets('very large letters keep their distance from the panes', (
    tester,
  ) async {
    final reader = await Reader.open(
      tester,
      screen: Screen.small,
      textScale: 3.1,
    );
    await reader.turn();
    final name = tester.getRect(find.text(AppCopy.mastheadTitle));
    final rail = tester.getRect(find.byType(ProgressRail));
    expect(rail.top - name.bottom, closeTo(ChairsideTokens.spaceM, 0.01));
  });

  testWidgets('above twice the text size the strip scrolls away', (
    tester,
  ) async {
    final reader = await Reader.open(
      tester,
      screen: Screen.small,
      textScale: 2.1,
    );
    await reader.scroll(1500);
    expect(find.text(AppCopy.storyPosition(1, 6)).hitTestable(), findsNothing);
  });

  testWidgets('the rail lights the stories read so far', (tester) async {
    final reader = await Reader.open(tester);
    await reader.turn(2);
    final rail = tester.widget<ProgressRail>(find.byType(ProgressRail));
    expect((rail.current, rail.total), (3, 6));
    await reader.turn(4);
    expect(find.text(AppCopy.railEnd), findsOneWidget);
    final last = tester.widget<ProgressRail>(find.byType(ProgressRail));
    expect((last.current, last.total), (null, 6));
  });

  testWidgets('the words stand level with the panes', (tester) async {
    final reader = await Reader.open(tester);
    void expectLevel(String words) {
      final panes = tester.getRect(find.byType(ProgressRail)).top + 8.25;
      expect(tester.getRect(find.text(words)).center.dy, closeTo(panes, 0.01));
    }

    expectLevel(AppCopy.storyPosition(1, 6));
    await reader.turn();
    expectLevel(AppCopy.storyPosition(2, 6));
    await reader.turn(5);
    expectLevel(AppCopy.railEnd);
  });

  testWidgets('at larger sizes the words stand under the panes', (
    tester,
  ) async {
    await Reader.open(tester, screen: Screen.small, textScale: 1.6);
    final rail = tester.getRect(find.byType(ProgressRail));
    final words = tester.getRect(find.text(AppCopy.storyPosition(1, 6)));
    expect(words.top, greaterThan(rail.bottom));
    expect(words.left, rail.left);
  });

  testWidgets('words that scroll away never show behind the clock', (
    tester,
  ) async {
    final reader = await Reader.open(
      tester,
      screen: Screen.small,
      textScale: 3.1,
    );
    Color cover() =>
        tester.widget<ColoredBox>(find.byKey(EditionScreen.clockKey)).color;
    final canvas = ChairsidePalette.daylight.canvas;
    expect(cover().a, 0, reason: 'The light reaches the top of the screen.');
    await reader.scroll(300);
    expect(cover(), canvas);
    await reader.turn(6);
    expect(cover().a, 0);
    await reader.scroll(300);
    expect(cover(), canvas);
  });

  testWidgets('a long list of saved stories shows words without panes', (
    tester,
  ) async {
    final day = CalendarDate.parse('2027-01-15');
    final reader = await Reader.open(
      tester,
      state: ReaderState(
        filter: const StoryFilter(savedOnly: true),
        saved: [
          for (var copy = 0; copy < 8; copy++)
            SavedStory(
              story: Story.fromJson(
                sampleEdition.stories.first.toJson()
                  ..['id'] = '7d3f6f0e-0000-4000-8000-00000000000$copy',
              ),
              savedOn: day,
            ),
        ],
      ),
    );
    expect(find.text(AppCopy.storyPosition(1, 8)), findsOneWidget);
    expect(find.byType(ProgressRail), findsNothing);
    await reader.turn(7);
    expect(find.text(AppCopy.storyPosition(8, 8)), findsOneWidget);
    expect(find.text(AppCopy.mastheadSaved), findsOneWidget);
  });

  testWidgets(
    'saved later stories label Saved stories in the compact strip without overlap',
    (tester) async {
      final state = ReaderState(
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
      );
      for (final (screen, scale) in const [
        (Screen.phone, 1.0),
        (Screen.small, 3.1),
      ]) {
        final reader = await Reader.open(
          tester,
          screen: screen,
          textScale: scale,
          state: state,
        );
        await reader.turn();
        final name = tester.getRect(find.text(AppCopy.mastheadTitle));
        final mode = tester.getRect(find.text(AppCopy.mastheadSaved));
        final rail = tester.getRect(find.byType(ProgressRail));
        expect(mode.top, greaterThanOrEqualTo(name.bottom));
        expect(rail.top, greaterThanOrEqualTo(mode.bottom));
      }
    },
  );
}
