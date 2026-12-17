// The review screen: decisions, live checks and source highlights.
import 'package:chairside_editor/src/desk/desk.dart';
import 'package:chairside_editor/src/screens/review_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/fixtures.dart';

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == label,
);

Finder _button(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

bool _enabled(WidgetTester tester, String text) =>
    tester.widget<ButtonStyleButton>(_button(text).first).enabled;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the draft column, which builds lazily, until [finder] is built.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find
        .descendant(
          of: find.byKey(const ValueKey('draft-column')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Finder _inDialog(String text) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

void main() {
  testWidgets('approving sends the row version exactly as read', (
    tester,
  ) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    expect(find.text(lungHeadline), findsWidgets);
    expect(_enabled(tester, 'Approve'), isTrue);
    await _tap(tester, _button('Approve'));
    expect(desk.calls.single.name, 'transition');
    expect(desk.calls.single.args, [
      uuid(1),
      lungUpdatedAt,
      DraftAction.approve,
      null,
    ]);
  });

  testWidgets('a banned word blocks approval until saved', (tester) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    await tester.enterText(
      _field('Headline'),
      'A cure for lung cancer that has spread to a few places.',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('1 rule finding'), findsOneWidget);
    expect(_enabled(tester, 'Approve'), isFalse);
    expect(_enabled(tester, 'Save edits'), isTrue);
    await _tap(tester, _button('Save edits'));
    final call = desk.calls.single;
    expect(call.name, 'edit');
    expect(call.args[1], lungUpdatedAt);
    final check = call.args[3]! as Map<String, Object?>;
    expect(check['gate_passes'], isFalse);
    expect(
      (check['findings']! as List).cast<Map<String, Object?>>().map(
        (f) => f['rule'],
      ),
      contains('cure'),
    );
  });

  testWidgets('discarding edits brings the stored text back', (tester) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    await tester.enterText(_field('Headline'), 'Something else entirely.');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await _tap(tester, _button('Discard edits'));
    expect(
      tester.widget<TextField>(_field('Headline')).controller!.text,
      lungHeadline,
    );
    expect(_enabled(tester, 'Approve'), isTrue);
    expect(desk.calls, isEmpty);
  });

  testWidgets('a number chip highlights the same number in the source', (
    tester,
  ) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    final chip = find.widgetWithText(ActionChip, '14.2').first;
    await _tap(tester, chip);
    expect(find.text('Highlighted: the number 14.2, 1 time.'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp(r'^14\.2, number'))),
      isNotNull,
    );
  });

  testWidgets('a purged source says so and cannot be redrafted', (
    tester,
  ) async {
    final desk = FakeDesk(drafts: [draftDetail(publicText: null)]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    expect(find.text('The source text has been purged.'), findsOneWidget);
    expect(_enabled(tester, 'Ask for a new draft'), isFalse);
  });

  testWidgets('rejecting asks for a reason', (tester) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    await _tap(tester, _button('Reject').first);
    expect(find.text('Reject this draft'), findsOneWidget);
    await _tap(tester, _inDialog('Reject'));
    expect(find.text('This is required.'), findsOneWidget);
    expect(desk.calls, isEmpty);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Not about treatment.',
    );
    await _tap(tester, _inDialog('Reject'));
    expect(desk.calls.single.args, [
      uuid(1),
      lungUpdatedAt,
      DraftAction.reject,
      'Not about treatment.',
    ]);
  });

  testWidgets('a stale row is reported, not overwritten', (tester) async {
    final desk = FakeDesk(drafts: [draftDetail()])
      ..refuseNext = const DeskException(
        DeskFailure.stale,
        'The draft changed since it was opened; reload it',
      );
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    await _tap(tester, _button('Approve'));
    expect(find.textContaining('reload it'), findsOneWidget);
  });

  testWidgets('a published story can be retracted with a reason', (
    tester,
  ) async {
    final desk = FakeDesk(
      drafts: [
        draftDetail(
          status: 'published',
          approvedAt: '2026-12-14T10:00:00+00:00',
          publishedAt: '2026-12-15T14:07:00+00:00',
          editionDate: '2026-12-15',
        ),
      ],
    );
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    expect(find.text('Approve'), findsNothing);
    await _tap(tester, _button('Retract'));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'The journal retracted the paper.',
    );
    await _tap(tester, _inDialog('Retract'));
    expect(desk.calls.single.args, [
      uuid(1),
      lungUpdatedAt,
      DraftAction.retract,
      'The journal retracted the paper.',
    ]);
  });

  testWidgets('a correction note is checked and sent', (tester) async {
    final desk = FakeDesk(
      drafts: [
        draftDetail(
          status: 'published',
          approvedAt: '2026-12-14T10:00:00+00:00',
          publishedAt: '2026-12-15T14:07:00+00:00',
          editionDate: '2026-12-15',
        ),
      ],
    );
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    await _tap(tester, _button('Correct this story'));
    expect(_enabled(tester, 'Save the correction'), isFalse);
    await _scrollTo(tester, _correctionField());
    await tester.enterText(
      _correctionField(),
      'An earlier version gave the wrong number of hospitals.',
    );
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'Save the correction'), isTrue);
    await _tap(tester, _button('Save the correction'));
    await _tap(tester, _inDialog('Save the correction'));
    final call = desk.calls.single;
    expect(call.name, 'correct');
    expect(call.args, [
      uuid(1),
      lungUpdatedAt,
      'An earlier version gave the wrong number of hospitals.',
      null,
      null,
    ]);
  });

  testWidgets('a rating is saved', (tester) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    await _scrollTo(tester, find.text('Save the rating'));
    await _tap(
      tester,
      find.descendant(
        of: find.byType(SegmentedButton<int>),
        matching: find.text('4'),
      ),
    );
    await _tap(tester, _button('Save the rating'));
    expect(desk.calls.single.args, [uuid(1), 4, null]);
  });

  testWidgets('narrow view switches to Source tab when tapping a number chip', (
    tester,
  ) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();

    expect(find.text('Highlighted: the number 14.2, 1 time.'), findsNothing);
    final chip = find.widgetWithText(ActionChip, '14.2');
    await _scrollTo(tester, chip);
    await _tap(tester, chip.first);
    expect(find.text('Highlighted: the number 14.2, 1 time.'), findsOneWidget);
  });

  testWidgets('saving immediately after editing recomputes checks first', (
    tester,
  ) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));

    // First make a passing edit so Save edits is visible.
    await tester.enterText(
      _field('Headline'),
      'Adding radiation to drug treatment slowed lung cancer in a phase 3 '
      'trial.',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'Save edits'), isTrue);

    // Now type a banned word and tap Save edits before the 150ms debounce.
    await tester.enterText(
      _field('Headline'),
      'A cure for lung cancer that has spread to a few places.',
    );
    await tester.pump();
    await tester.tap(_button('Save edits'));
    await tester.pumpAndSettle();

    final call = desk.calls.single;
    expect(call.name, 'edit');
    final check = call.args[3]! as Map<String, Object?>;
    expect(check['gate_passes'], isFalse);
    expect(
      (check['findings']! as List).cast<Map<String, Object?>>().map(
        (f) => f['rule'],
      ),
      contains('cure'),
    );
  });

  testWidgets('an unexpected error during an action unlocks buttons', (
    tester,
  ) async {
    final desk = FakeDesk(drafts: [draftDetail()])
      ..throwNext = StateError('network dropped');
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));

    await _tap(tester, _button('Approve'));
    expect(find.textContaining('network dropped'), findsOneWidget);
    expect(_enabled(tester, 'Approve'), isTrue);
  });

  testWidgets('a purged source still displays stored findings', (tester) async {
    final desk = FakeDesk(
      drafts: [
        draftDetail(
          publicText: null,
          gatePasses: false,
          findings: const [
            {
              'rule': 'cure',
              'field': 'headline',
              'message': 'Uses a banned word.',
            },
          ],
        ),
      ],
    );
    await pumpScreen(tester, desk, ReviewScreen(draftId: uuid(1)));
    expect(find.text('Headline: Uses a banned word.  (cure)'), findsOneWidget);
  });
}

Finder _correctionField() => find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      w.decoration?.hintText == 'What changed and why, in plain words',
);
