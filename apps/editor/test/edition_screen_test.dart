// Building an edition: order, the supportive-care reserve, queuing and
// cancelling.
import 'package:chairside_editor/src/desk/models.dart';
import 'package:chairside_editor/src/screens/edition_screen.dart';
import 'package:chairside_model/chairside_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/fixtures.dart';

final _now = DateTime.utc(2026, 12, 16, 10);
final _today = CalendarDate(2026, 12, 16);

DraftDetail _approved(int n, {bool supportive = false}) => draftDetail(
  n: n,
  status: 'approved',
  supportive: supportive,
  headline: supportive
      ? 'Supportive story $n about easing nausea.'
      : 'Treatment story $n about lung cancer.',
  approvedAt: '2026-12-15T0$n:00:00+00:00',
);

Future<void> _pump(WidgetTester tester, FakeDesk desk) =>
    pumpScreen(tester, desk, EditionScreen(now: () => _now));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _queueButton() => find.ancestor(
  of: find.text('Queue for publishing'),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

/// The icon button with [tooltip] in the row showing [headline].
Finder _rowButton(String headline, String tooltip) => find.descendant(
  of: find.ancestor(of: find.text(headline), matching: find.byType(ListTile)),
  matching: find.byTooltip(tooltip),
);

Future<List<String>> _queueAndRead(WidgetTester tester, FakeDesk desk) async {
  await _tap(tester, _queueButton());
  await _tap(
    tester,
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Queue for publishing'),
    ),
  );
  final call = desk.calls.single;
  expect(call.name, 'queueEdition');
  expect(call.args.first, _today);
  return (call.args[1]! as List).cast<String>();
}

void main() {
  test('nextPublishRun', () {
    expect(nextPublishRun(DateTime.utc(2026, 12, 16, 10)), '14:07 UTC today');
    expect(
      nextPublishRun(DateTime.utc(2026, 12, 16, 14, 7)),
      '17:07 UTC today',
    );
    expect(
      nextPublishRun(DateTime.utc(2026, 12, 16, 23, 30)),
      '14:07 UTC tomorrow',
    );
  });

  testWidgets('queues the assembled stories for today', (tester) async {
    final desk = FakeDesk(drafts: [_approved(1), _approved(2), _approved(3)]);
    await _pump(tester, desk);
    expect(find.text('In this edition: 3 of 6'), findsOneWidget);
    final ids = await _queueAndRead(tester, desk);
    expect(ids.toSet(), {uuid(1), uuid(2), uuid(3)});
  });

  testWidgets('the editor\'s order is the order queued', (tester) async {
    final first = FakeDesk(drafts: [_approved(1), _approved(2), _approved(3)]);
    await _pump(tester, first);
    final assembled = await _queueAndRead(tester, first);
    // A fresh screen, not the first one's state.
    await tester.pumpWidget(const SizedBox());

    final desk = FakeDesk(drafts: [_approved(1), _approved(2), _approved(3)]);
    await _pump(tester, desk);
    final top = desk.drafts[assembled.first]!.summary.headline;
    await _tap(tester, _rowButton(top, 'Move down'));
    expect(await _queueAndRead(tester, desk), [
      assembled[1],
      assembled[0],
      assembled[2],
    ]);
  });

  testWidgets('the supportive-care slot cannot be given away', (tester) async {
    final desk = FakeDesk(
      drafts: [
        for (var n = 1; n <= 6; n++) _approved(n),
        _approved(7, supportive: true),
      ],
    );
    await _pump(tester, desk);
    const supportive = 'Supportive story 7 about easing nausea.';
    expect(find.text('In this edition: 6 of 6'), findsOneWidget);
    expect(find.text('Waiting: 1'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_queueButton()).enabled, isTrue);

    await _tap(tester, _rowButton(supportive, 'Take out of the edition'));
    final waitingOther = desk.drafts.values
        .map((d) => d.summary.headline)
        .firstWhere(
          (h) =>
              h != supportive &&
              tester
                  .widgetList<IconButton>(_rowButton(h, 'Add to the edition'))
                  .isNotEmpty,
        );
    await _tap(tester, _rowButton(waitingOther, 'Add to the edition'));
    expect(find.text('In this edition: 6 of 6'), findsOneWidget);
    expect(find.textContaining('edition_supportive_reserve'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_queueButton()).enabled, isFalse);
    expect(desk.calls, isEmpty);
  });

  testWidgets('an edition being published cannot be changed', (tester) async {
    final desk = FakeDesk(
      drafts: [_approved(1)],
      editionRows: [
        EditionRow(
          date: _today,
          status: 'publishing',
          storyIds: const [],
          requestedStoryIds: [uuid(1)],
          retractedIds: const [],
          requestedAt: DateTime.utc(2026, 12, 16, 9),
          publishStartedAt: DateTime.utc(2026, 12, 16, 9, 30),
        ),
      ],
    );
    await _pump(tester, desk);
    expect(find.textContaining('publishing this edition now'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(_queueButton()).enabled, isFalse);
  });

  testWidgets('a queued edition can be cancelled', (tester) async {
    final desk = FakeDesk(
      drafts: [_approved(1)],
      editionRows: [
        EditionRow(
          date: _today,
          status: 'queued',
          storyIds: const [],
          requestedStoryIds: [uuid(1)],
          retractedIds: const [],
          requestedAt: DateTime.utc(2026, 12, 16, 9),
        ),
      ],
    );
    await _pump(tester, desk);
    expect(find.text('Replace the queued edition'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Cancel'));
    await _tap(tester, find.text('Cancel it'));
    expect(desk.calls.single.name, 'cancelEdition');
    expect(desk.calls.single.args, [_today]);
  });

  testWidgets('survives midnight UTC rollover without crashing', (
    tester,
  ) async {
    var clock = DateTime.utc(2026, 12, 16, 23, 59);
    final desk = FakeDesk(drafts: [_approved(1)]);
    await pumpScreen(tester, desk, EditionScreen(now: () => clock));

    await _tap(tester, find.text('Yesterday, 2026-12-15'));
    clock = DateTime.utc(2026, 12, 17, 0, 1);
    await _tap(tester, find.byTooltip('Reload'));

    expect(find.text('Today, 2026-12-17'), findsOneWidget);
    expect(find.text('In this edition: 1 of 6'), findsOneWidget);
  });

  testWidgets('returning from a story review reloads the edition screen', (
    tester,
  ) async {
    final desk = FakeDesk(drafts: [_approved(1)]);
    await _pump(tester, desk);
    expect(find.text('In this edition: 1 of 6'), findsOneWidget);

    await _tap(tester, find.text('Treatment story 1 about lung cancer.'));
    expect(find.text('Review'), findsOneWidget);

    // Simulate the story no longer being approved when the editor returns.
    desk.drafts[uuid(1)] = draftDetail(
      n: 1,
      status: 'rejected',
      headline: 'Treatment story 1 about lung cancer.',
    );
    await _tap(tester, find.byType(BackButton));
    expect(find.text('In this edition: 0 of 6'), findsOneWidget);
  });
}
