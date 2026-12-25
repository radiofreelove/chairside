import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fit.dart';
import 'support/reader.dart';

void main() {
  for (final screen in Screen.values) {
    for (final scale in const [0.8, 1.0, 1.35, 1.6, 2.0, 2.4, 3.1]) {
      testWidgets('everything fits on ${screen.name} at $scale', (
        tester,
      ) async {
        final reader = await Reader.open(
          tester,
          screen: screen,
          textScale: scale,
          state: ReaderState(
            saved: [
              SavedStory(
                story: sampleEdition.stories.first,
                savedOn: sampleEdition.editionDate,
                question: 'Is there an exercise program near me?',
              ),
            ],
          ),
        );
        // Every story with its notes open, and then rest.
        for (final story in sampleEdition.stories) {
          reader.controller.toggleNotes(story.id);
          await tester.pumpAndSettle();
          expectEverythingFits(tester, screen);
          reader.controller.next();
          await tester.pumpAndSettle();
        }
        expect(find.text(AppCopy.railEnd), findsOneWidget);
        expectEverythingFits(tester, screen);

        for (final (tool, closeLabel) in [
          (AppCopy.dockFilter, AppCopy.filterDone(6)),
          (AppCopy.dockComfort, AppCopy.sheetClose),
          (AppCopy.dockVisitPrep, AppCopy.sheetClose),
          (AppCopy.dockAbout, AppCopy.sheetClose),
        ]) {
          await reader.scroll(20000);
          await reader.press(tool);
          expect(find.byType(ReaderSheet), findsOneWidget);
          expectEverythingFits(tester, screen);
          if (tool == AppCopy.dockFilter) {
            await reader.press(AppCopy.filterCount(CancerTag.sarcoma.wire, 0));
            expectEverythingFits(tester, screen);
            await reader.press(AppCopy.filterCount(AppCopy.filterAll, 6));
          }
          await reader.press(closeLabel);
        }
      });
    }

    for (final scale in const [1.0, 3.1]) {
      testWidgets('stale notices fit on ${screen.name} at $scale', (
        tester,
      ) async {
        final reader = await Reader.open(
          tester,
          screen: screen,
          textScale: scale,
          now: sampleNow.add(const Duration(days: 2)),
        );
        Future<void> expectNoticeFits() async {
          for (
            var step = 0;
            step < 4 && find.text(AppCopy.staleOver36h).evaluate().isEmpty;
            step++
          ) {
            await reader.scroll(250);
          }
          expect(find.text(AppCopy.staleOver36h), findsOneWidget);
          expectEverythingFits(tester, screen);
        }

        await expectNoticeFits();

        reader.controller.next();
        await tester.pumpAndSettle();
        await expectNoticeFits();

        for (var i = 0; i < 5; i++) {
          reader.controller.next();
        }
        await tester.pumpAndSettle();
        expect(find.text(AppCopy.railEnd), findsOneWidget);
        await expectNoticeFits();
      });

      testWidgets('visit note trim notice fits on ${screen.name} at $scale', (
        tester,
      ) async {
        final reader = await Reader.open(
          tester,
          screen: screen,
          textScale: scale,
        );
        await reader.scroll(20000);
        await reader.press(AppCopy.dockVisitPrep);
        final field = find.descendant(
          of: find.byType(ReaderSheet),
          matching: find.byType(CupertinoTextField),
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, 'a' * (maxVisitNoteLength + 5));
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
          findsOneWidget,
        );
        expectEverythingFits(tester, screen);
      });
    }
  }
}
