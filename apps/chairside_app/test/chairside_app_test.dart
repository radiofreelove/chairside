import 'dart:convert';

import 'package:chairside_app/chairside_app.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'renders all 4 pillars and both sheets at 320x568 with 3.1x text scale without overflow',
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

      await tester.ensureVisible(find.text('About'));
      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Overflow on About sheet at 320x568@3.1x',
      );
      await tester.ensureVisible(find.text('Close'));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('988 & Support'));
      await tester.tap(find.text('988 & Support'));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Overflow on Support sheet at 320x568@3.1x',
      );
      await tester.ensureVisible(find.text('Close'));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'renders three-zone iPad workbench at 1024x1366 and updates Margin Inspector',
    (tester) async {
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
      expect(find.text('MARGIN INSPECTOR'), findsOneWidget);
      expect(find.text('WHAT IS STILL MISSING'), findsWidgets);
      expect(find.text('GLOSSARY TERMS'), findsOneWidget);
      expect(find.text('SAVED VISIT QUESTIONS (0)'), findsOneWidget);

      await tester.tap(find.text('Add question to Visit Prep').first);
      await tester.pumpAndSettle();
      expect(find.text('SAVED VISIT QUESTIONS (1)'), findsOneWidget);
    },
  );

  testWidgets(
    'supports Lifelines kids toggle, Resets voice/haptic bridge, PDF export, script copy, and Reading Comfort bookplate',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add(
              (call.arguments as Map<dynamic, dynamic>)['text'] as String,
            );
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final bridge = FakeHostBridge();
      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: bridge,
          seedBundle: ChairsideSeedBundle.builtIn(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppCopy.pillarLifelines));
      await tester.pumpAndSettle();
      expect(find.text('Kesem'), findsNothing);
      await tester.ensureVisible(find.text(AppCopy.kidsToggleLabel));
      await tester.tap(find.text(AppCopy.kidsToggleLabel));
      await tester.pumpAndSettle();
      expect(find.text('Kesem'), findsOneWidget);

      await tester.tap(find.text(AppCopy.pillarResets));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Play voice'));
      await tester.tap(find.text('Play voice'));
      await tester.pumpAndSettle();
      expect(bridge.spokenTexts, isNotEmpty);
      expect(find.text('Stop voice'), findsOneWidget);

      await tester.ensureVisible(find.text('Haptic pulse OFF'));
      await tester.tap(find.text('Haptic pulse OFF'));
      await tester.pumpAndSettle();
      expect(bridge.hapticActive, isTrue);
      expect(find.text('Haptic pulse ON'), findsOneWidget);

      await tester.tap(find.text(AppCopy.pillarPrepAndShield));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Export 1-page print PDF'));
      await tester.tap(find.text('Export 1-page print PDF'));
      await tester.pumpAndSettle();
      expect(find.textContaining('byte PDF locally'), findsOneWidget);

      await tester.ensureVisible(find.text('Copy text reply').first);
      await tester.tap(find.text('Copy text reply').first);
      await tester.pumpAndSettle();
      expect(copied, isNotEmpty);
      expect(bridge.sharedTexts, isNotEmpty);
      expect(find.text('Copied reply'), findsOneWidget);

      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(find.text('EX LIBRIS - CHAIRSIDE'), findsOneWidget);
      expect(find.text(AppCopy.dedicationHeading), findsOneWidget);
      expect(find.text(AppCopy.dedicationParagraphOne), findsOneWidget);
      expect(find.text(AppCopy.dedicationParagraphTwo), findsOneWidget);
      expect(find.text('1.0x'), findsOneWidget);
      expect(find.text('1.2x'), findsOneWidget);
      expect(find.text('1.4x'), findsOneWidget);
      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('Daylight'), findsOneWidget);
      expect(find.text('Evening'), findsOneWidget);
      expect(find.text('High Contrast'), findsOneWidget);

      await tester.ensureVisible(find.text('Close'));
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
