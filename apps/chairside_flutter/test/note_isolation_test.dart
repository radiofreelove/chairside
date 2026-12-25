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

      final savedStrip = MastheadLayout.strip(
        theme,
        place: EditionPlace.story(2, 6),
        savedOnly: true,
      );
      expect(savedStrip, isNot(equals(strip)), reason: 'savedOnly differs');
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
}
