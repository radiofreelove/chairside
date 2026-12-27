import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_app/chairside_app.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'renders all 4 pillars at 320x568 with 3.1x text scale without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final bridge = FakeHostBridge();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(3.1),
            disableAnimations: true,
          ),
          child: ChairsideApp(
            hostBridge: bridge,
            seedBundle: ChairsideSeedBundle.builtIn(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppCopy.restingEndLine), findsOneWidget);

      for (final label in const [
        AppCopy.pillarLifelines,
        AppCopy.pillarResets,
        AppCopy.pillarPrepAndShield,
        AppCopy.pillarToday,
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow on pillar $label',
        );
      }
    },
  );

  testWidgets('renders two-pane iPad Pro workspace at 1024x1366', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 1366);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChairsideApp(
        hostBridge: FakeHostBridge(),
        seedBundle: ChairsideSeedBundle.builtIn(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Quiet Companion'), findsOneWidget);
  });

  testWidgets(
    'About sheet shows Amanda verbatim 3-part dedication and Support shows 988',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(),
          seedBundle: ChairsideSeedBundle.builtIn(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(find.text(AppCopy.dedicationHeading), findsOneWidget);
      expect(find.text(AppCopy.dedicationParagraphOne), findsOneWidget);
      expect(find.text(AppCopy.dedicationParagraphTwo), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('988 & Support'));
      await tester.pumpAndSettle();
      expect(find.textContaining('988'), findsWidgets);
      expect(find.textContaining('888-793-9355'), findsOneWidget);
    },
  );

  test('AnonymousEditionHttpClient enforces strictly 2 URL patterns and Ed25519/SHA-256 checks', () async {
    expect(
      AnonymousEditionHttpClient.isAllowedEndpoint(
        Uri.parse('https://readchairside.com/edition/v1/latest.json'),
      ),
      isTrue,
    );
    expect(
      AnonymousEditionHttpClient.isAllowedEndpoint(
        Uri.parse(
          'https://readchairside.com/audio/v1/parked-car.0123456789ab.m4a',
        ),
      ),
      isTrue,
    );
    expect(
      AnonymousEditionHttpClient.isAllowedEndpoint(
        Uri.parse('https://readchairside.com/edition/v1/latest.json?uid=1'),
      ),
      isFalse,
    );
    expect(
      AnonymousEditionHttpClient.isAllowedEndpoint(
        Uri.parse('https://example.com/analytics'),
      ),
      isFalse,
    );

    final signer = EditionSigner.fromSeed(
      keyId: '2027-01',
      seedBytes: List<int>.generate(32, (i) => i + 7),
    );
    final pub = await signer.publicKeyBase64();
    final verifier = EditionVerifier(
      keySet: EditionKeySet(activeKeyId: '2027-01', keys: {'2027-01': pub}),
    );
    final payload = EditionPayload(
      editionDate: '2026-12-27',
      publishedAt: DateTime.utc(2026, 12, 27),
      summary: 'Signed test.',
      stories: const [],
      drops: const [],
      lifelines: const [],
      resets: const [],
      corrections: const [],
    );
    final env = await signer.signPayload(payload);
    final client = AnonymousEditionHttpClient(
      verifier: verifier,
      fetchBytes: (_, _) async =>
          Uint8List.fromList(utf8.encode(jsonEncode(env.toJson()))),
    );
    final decoded = await client.fetchLatestEdition();
    expect(decoded.summary, equals('Signed test.'));

    final pdfBytes = await VisitPrepPdfBuilder().buildPdf(
      savedStories: const [],
      questions: const ['How does this compare to standard care?'],
      visitNotes: 'Ask about fatigue.',
      triage: const TwoThingsTriage(urgentItems: ['Pick up prescription']),
    );
    expect(pdfBytes.length, greaterThan(100));
  });
}
