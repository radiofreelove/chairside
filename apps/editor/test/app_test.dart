// The Editor as a whole: signing in, moving between screens, the queue's
// filters and the spend card.
import 'package:chairside_editor/src/app.dart';
import 'package:chairside_editor/src/auth/auth.dart';
import 'package:chairside_editor/src/desk/desk.dart';
import 'package:chairside_editor/src/desk/models.dart';
import 'package:chairside_editor/src/screens/health_screen.dart';
import 'package:chairside_editor/src/screens/queue_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';
import 'support/fixtures.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

void main() {
  testWidgets('asking for a sign-in link', (tester) async {
    final backend = FakeAuthBackend();
    final auth = AuthController(backend);
    await auth.start();
    await tester.pumpWidget(
      EditorApp(config: testConfig, auth: auth, desk: FakeDesk()),
    );
    await tester.pumpAndSettle();

    await tester.enterText(_field('Email address'), 'editor@example.org');
    await _tap(tester, find.text('Send link'));
    expect(backend.calls, contains('send editor@example.org'));
    expect(
      find.textContaining('We sent a sign-in link to editor@example.org.'),
      findsOneWidget,
    );
    expect(find.text('Send another link'), findsOneWidget);

    await _tap(tester, find.text('Use a different address'));
    expect(find.text('Send link'), findsOneWidget);
  });

  testWidgets('a first sign-in from the link: authenticator setup, desk', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = FakeAuthBackend()..openedFromLink = true;
    final auth = AuthController(backend);
    await auth.start();
    await tester.pumpWidget(
      EditorApp(config: testConfig, auth: auth, desk: FakeDesk()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Finish setup'), findsOneWidget);
    expect(find.text('JBSW Y3DP EHPK 3PXP JBSW Y3DP'), findsOneWidget);
    expect(find.byTooltip('Copy the setup key'), findsOneWidget);

    await tester.enterText(_field('Authenticator code'), '654 321');
    await _tap(tester, find.text('Finish setup'));
    expect(backend.calls, contains('totp new-factor 654321'));
    expect(find.text('Queue: 0 waiting'), findsOneWidget);
    expect(find.text('editor@example.org'), findsOneWidget);
  });

  testWidgets('an expired link is explained', (tester) async {
    final backend = FakeAuthBackend()
      ..linkError = 'Email link is invalid or has expired';
    final auth = AuthController(backend);
    await auth.start();
    await tester.pumpWidget(
      EditorApp(config: testConfig, auth: auth, desk: FakeDesk()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('expired or was already used'), findsOneWidget);
    expect(find.text('Send link'), findsOneWidget);
  });

  testWidgets('someone not on the editor list sees nothing of the desk', (
    tester,
  ) async {
    final auth = AuthController(
      FakeAuthBackend(editor: false, restoredSession: true),
    );
    await auth.start();
    await tester.pumpWidget(
      EditorApp(config: testConfig, auth: auth, desk: FakeDesk()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('is not on the desk\'s editor list'), findsOne);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('a misconfigured build says what is missing', (tester) async {
    await tester.pumpWidget(
      const MisconfiguredApp(problem: 'The desk address must be https.'),
    );
    expect(find.textContaining('must be https'), findsOneWidget);
  });

  testWidgets('the rail moves between the four screens', (tester) async {
    final desk = FakeDesk(drafts: [draftDetail()]);
    await pumpSignedIn(tester, desk);
    expect(find.text('Queue: 1 waiting'), findsOneWidget);
    for (final (label, heading) in [
      ('Edition', 'In this edition: 0 of 6'),
      ('Published', 'Published'),
      ('Health', 'Recent runs'),
      ('Queue', 'Queue: 1 waiting'),
    ]) {
      await _tap(
        tester,
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(label),
        ),
      );
      expect(find.text(heading), findsWidgets, reason: label);
    }
  });

  testWidgets('signing out from the desk', (tester) async {
    final auth = await pumpSignedIn(tester, FakeDesk());
    await _tap(tester, find.text('Sign out'));
    expect(auth.step, isA<SignedOut>());
    expect(find.text('Send link'), findsOneWidget);
  });

  testWidgets('the desk refusing the session returns to sign-in', (
    tester,
  ) async {
    final desk = FakeDesk()
      ..refuseQueue = const DeskException(
        DeskFailure.signIn,
        'Session expired',
      );
    final auth = AuthController(FakeAuthBackend(restoredSession: true));
    await auth.start();
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      EditorApp(config: testConfig, auth: auth, desk: desk),
    );
    await tester.pumpAndSettle();
    expect(auth.step, isA<SignedOut>());
    expect(find.text('Session expired'), findsOneWidget);
  });

  testWidgets('queue filters', (tester) async {
    final desk = FakeDesk(
      drafts: [
        draftDetail(),
        draftDetail(
          n: 2,
          supportive: true,
          headline: 'Supportive story about easing nausea.',
        ),
        draftDetail(
          n: 3,
          gatePasses: false,
          headline: 'A draft that fails the gate.',
          factCheck: [
            {
              'field': 'why_it_matters',
              'claim': 'People lived longer.',
              'source_quote': '',
              'model_supported': false,
              'quote_found': false,
            },
          ],
        ),
      ],
    );
    await pumpScreen(tester, desk, const QueueScreen());
    expect(find.text('Queue: 3 waiting'), findsOneWidget);
    expect(find.text('All (3)'), findsOneWidget);
    expect(find.text('Supportive care (1)'), findsOneWidget);
    expect(find.text('Fact check flagged (1)'), findsOneWidget);
    expect(find.text('Passes the gate (2)'), findsOneWidget);

    await _tap(tester, find.text('Supportive care (1)'));
    expect(find.byType(DraftTile), findsOneWidget);
    expect(find.text('Supportive story about easing nausea.'), findsOneWidget);

    await _tap(tester, find.text('Fact check flagged (1)'));
    expect(find.text('A draft that fails the gate.'), findsOneWidget);
    expect(find.text('1 fact check flag'), findsOneWidget);
  });

  group('spend card', () {
    for (final (micros, words) in [
      (3200000, 'Under every line.'),
      (26000000, 'Scheduled runs are paused'),
      (31000000, 'Every Gemini call is stopped'),
    ]) {
      testWidgets('at $micros micros', (tester) async {
        final desk = FakeDesk(
          healthReport: HealthReport(
            runs: const [],
            sources: const [],
            spendMicros: micros,
          ),
        );
        await pumpScreen(tester, desk, const HealthScreen());
        expect(find.textContaining(words), findsOneWidget);
        expect(
          find.textContaining('Cloud Billing is the final word'),
          findsOne,
        );
      });
    }
  });
}
