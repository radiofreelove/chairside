import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chairside_app/chairside_app.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ResearchStory _fixtureStory({
  String id = 'test-story-1',
  String headline = 'Combination therapy slowed scan growth in Phase 3 trial.',
  bool retracted = false,
  String? correctionNote,
  String? publishedDate = '2026-12-27',
}) {
  return ResearchStory(
    id: id,
    badge: 'Phase 3 trial',
    headline: headline,
    whyItMatters:
        'People lived longer before scan growth compared with standard care.',
    evidenceStage: EvidenceStage.phase3Rct,
    takeaways: const [
      StoryTakeaway(
        label: 'Main result',
        text: 'Median time before growth rose from 6.1 to 9.4 months.',
      ),
      StoryTakeaway(
        label: 'Side effects',
        text: 'Serious events happened more often in the add-on group.',
      ),
    ],
    howItWorks: 'The trial placed 420 adults into two groups by chance.',
    whatsMissing: 'Long-term overall survival data is not mature yet.',
    sourceUrl: 'https://www.cancer.gov/news-events/cancer-currents-blog',
    sourceCredit: 'Based on material from the National Cancer Institute.',
    glossary: const [
      GlossaryEntry(
        term: 'Progression-free survival',
        definition: 'Time before cancer grows on scans or worsens.',
      ),
    ],
    topicTags: const ['thoracic'],
    publishedDate: publishedDate,
    retracted: retracted,
    correctionNote: correctionNote,
  );
}

Future<AnonymousEditionHttpClient> _mockEditionClient(
  EditionPayload payload,
) async {
  final signer = EditionSigner.fromSeed(
    keyId: '2027-01',
    seedBytes: List<int>.generate(32, (i) => i + 11),
  );
  final pub = await signer.publicKeyBase64();
  final env = await signer.signPayload(payload);
  final raw = Uint8List.fromList(utf8.encode(jsonEncode(env.toJson())));
  final verifier = EditionVerifier(
    keySet: EditionKeySet(activeKeyId: '2027-01', keys: {'2027-01': pub}),
  );
  return AnonymousEditionHttpClient(
    verifier: verifier,
    fetchBytes: (uri, _) async {
      if (uri.path.contains('/audio/v1/')) {
        throw const SocketException('offline audio');
      }
      return raw;
    },
  );
}

Future<void> _settleIo(WidgetTester tester) async {
  for (var i = 0; i < 45; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets(
    'renders all 4 pillars and both sheets at 320x568 with 3.1x text scale and pinned 988 bar',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_320_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final bridge = FakeHostBridge(
        cachesDir: '${tmpDir.path}/caches',
        supportDir: '${tmpDir.path}/support',
      );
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
      await _settleIo(tester);

      // Pinned 988 & Support must stay visible without scrolling.
      expect(find.text('988 & Support'), findsOneWidget);
      expect(
        find.text('No active research dispatches in the current window.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      for (final label in const [
        AppCopy.pillarLifelines,
        AppCopy.pillarResets,
        AppCopy.pillarPrepAndShield,
        AppCopy.pillarToday,
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text('988 & Support'), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Overflow on pillar $label',
        );
      }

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
    'renders live verified edition in three-zone iPad workbench and hides retracted body',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_ipad_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      tester.view.physicalSize = const Size(1024, 1366);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final client = await _mockEditionClient(
        EditionPayload(
          editionDate: '2026-12-27',
          publishedAt: DateTime.utc(2026, 12, 27, 14),
          summary: 'Verified test edition.',
          stories: [
            _fixtureStory(id: 'active-1'),
            _fixtureStory(
              id: 'retracted-1',
              headline: 'Withdrawn phase 2 claim',
              retracted: true,
              correctionNote: 'Retracted after source erratum.',
            ),
          ],
          drops: const [],
          lifelines: ChairsideSeedBundle.builtIn().lifelines,
          resets: ChairsideSeedBundle.builtIn().resets,
          corrections: const [
            CorrectionEntry(
              id: 'corr-1',
              targetId: 'retracted-1',
              targetTitle: 'Withdrawn phase 2 claim',
              actionKind: 'retract-story',
              publicNote: 'Retracted after source erratum.',
              createdAt: '2026-12-27T14:00:00Z',
            ),
          ],
        ),
      );
      final bridge = FakeHostBridge(
        cachesDir: '${tmpDir.path}/caches',
        supportDir: '${tmpDir.path}/support',
      );

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: bridge,
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: client,
        ),
      );
      await _settleIo(tester);

      expect(find.text('Edition 2026-12-27'), findsOneWidget);
      expect(find.text('MARGIN INSPECTOR'), findsOneWidget);
      expect(find.text('WHAT IS STILL MISSING'), findsWidgets);
      expect(find.text('GLOSSARY TERMS'), findsOneWidget);
      expect(find.text('SAVED VISIT QUESTIONS (0)'), findsOneWidget);

      // Active story has Add question button; retracted story replaces body with notice.
      expect(find.text('Add question to Visit Prep'), findsOneWidget);
      expect(find.text('RETRACTION NOTICE'), findsOneWidget);
      expect(find.text('Retracted after source erratum.'), findsOneWidget);

      await tester.tap(find.text('Add question to Visit Prep'));
      await _settleIo(tester);
      expect(find.text('SAVED VISIT QUESTIONS (1)'), findsOneWidget);

      // Cached edition exists on disk after live fetch.
      expect(
        File('${tmpDir.path}/support/cached_edition.json').existsSync(),
        isTrue,
      );
    },
  );

  testWidgets(
    'downloads, SHA-256 verifies, caches, and plays reset .m4a audio on demand',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_audio_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final fakeAudioBytes = Uint8List.fromList(
        List<int>.generate(128, (i) => (i * 7) & 0xFF),
      );
      final fakeAudioSha = await sha256Hex(fakeAudioBytes);
      const audioUrl =
          'https://readchairside.com/audio/v1/parked-car-before-clinic.0123456789ab.m4a';

      final builtInResets = ChairsideSeedBundle.builtIn().resets;
      final first = builtInResets.first;
      final resetsWithAudio = <GroundedReset>[
        GroundedReset(
          id: first.id,
          situation: first.situation,
          title: first.title,
          subtitle: first.subtitle,
          durationSeconds: first.durationSeconds,
          evidenceMechanism: first.evidenceMechanism,
          skepticNote: first.skepticNote,
          citationUrl: first.citationUrl,
          hapticPattern: first.hapticPattern,
          transcript: first.transcript,
          audio: ResetAudioAsset(
            url: audioUrl,
            sha256: fakeAudioSha,
            bytes: fakeAudioBytes.length,
            durationSeconds: 93,
            voiceId: 'gemini-3.8-vindemiatrix-v1',
          ),
        ),
        ...builtInResets.skip(1),
      ];

      final signer = EditionSigner.fromSeed(
        keyId: '2027-01',
        seedBytes: List<int>.generate(32, (i) => i + 17),
      );
      final pub = await signer.publicKeyBase64();
      final env = await signer.signPayload(
        EditionPayload(
          editionDate: '2026-12-28',
          publishedAt: DateTime.utc(2026, 12, 28, 12),
          summary: 'Audio cache test edition.',
          stories: const [],
          drops: const [],
          lifelines: ChairsideSeedBundle.builtIn().lifelines,
          resets: resetsWithAudio,
          corrections: const [],
        ),
      );
      final rawEnv = Uint8List.fromList(utf8.encode(jsonEncode(env.toJson())));
      final verifier = EditionVerifier(
        keySet: EditionKeySet(activeKeyId: '2027-01', keys: {'2027-01': pub}),
      );
      final client = AnonymousEditionHttpClient(
        verifier: verifier,
        fetchBytes: (uri, _) async {
          if (uri.toString() == audioUrl) return fakeAudioBytes;
          return rawEnv;
        },
      );
      final bridge = FakeHostBridge(
        cachesDir: '${tmpDir.path}/caches',
        supportDir: '${tmpDir.path}/support',
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: bridge,
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: client,
          initialPillarIndex: 2,
        ),
      );
      await _settleIo(tester);

      await tester.ensureVisible(find.text('Play voice'));
      await tester.tap(find.text('Play voice'));
      for (var i = 0; i < 80 && bridge.playedPaths.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 50));

      expect(bridge.playedPaths.length, equals(1));
      expect(
        bridge.playedPaths.single,
        endsWith('/caches/audio/parked-car-before-clinic.0123456789ab.m4a'),
      );
      expect(File(bridge.playedPaths.single).existsSync(), isTrue);

      await tester.tap(find.text('Stop voice'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'supports VoiceOver mute guard, multi-cycle haptics, openUrl links, editable persisted Visit Prep, and Unicode PDF share',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_full_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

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

      final bridge = FakeHostBridge(
        cachesDir: '${tmpDir.path}/caches',
        supportDir: '${tmpDir.path}/support',
      );
      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: bridge,
          seedBundle: ChairsideSeedBundle.builtIn(),
        ),
      );
      await _settleIo(tester);

      // Lifelines: kids toggle + accurate All count + openUrl
      await tester.tap(find.text(AppCopy.pillarLifelines));
      await tester.pumpAndSettle();
      expect(find.text('All (21)'), findsOneWidget);
      expect(find.text('Kesem'), findsNothing);
      await tester.ensureVisible(find.text(AppCopy.kidsToggleLabel));
      await tester.tap(find.text(AppCopy.kidsToggleLabel));
      await tester.pumpAndSettle();
      expect(find.text('All (24)'), findsOneWidget);
      expect(find.text('Kesem'), findsOneWidget);

      await tester.ensureVisible(find.text('Open official program site').first);
      await tester.tap(find.text('Open official program site').first);
      await tester.pumpAndSettle();
      expect(bridge.openedUrls, isNotEmpty);

      // Resets: VoiceOver mute keeps Play voice, then normal playback + multi-cycle haptics + decimal cadence
      await tester.tap(find.text(AppCopy.pillarResets));
      await tester.pumpAndSettle();
      bridge.voiceOverRunning = true;
      await tester.ensureVisible(find.text('Play voice'));
      await tester.tap(find.text('Play voice'));
      await tester.pumpAndSettle();
      expect(find.text('Muted for VoiceOver'), findsOneWidget);
      expect(find.text('Play voice'), findsOneWidget);

      bridge.voiceOverRunning = false;
      await tester.tap(find.text('Play voice'));
      await _settleIo(tester);
      expect(bridge.spokenTexts, isNotEmpty);
      expect(find.text('Stop voice'), findsOneWidget);

      await tester.ensureVisible(find.text('Haptic pulse OFF'));
      await tester.tap(find.text('Haptic pulse OFF'));
      await tester.pump();
      expect(bridge.hapticActive, isTrue);
      expect(bridge.startedHaptics.single.cycles, greaterThanOrEqualTo(3));

      // Verify animated Horizon Pacer countdown ticks while active.
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('00:02 / '), findsOneWidget);

      // Switch to Before sleep (stops playback and cancels pacer timer) to confirm 4-4-8 cadence.
      await tester.ensureVisible(find.text('Before sleep'));
      await tester.tap(find.text('Before sleep'));
      await tester.pumpAndSettle();
      expect(find.textContaining('4s IN - 4s HOLD - 8s OUT'), findsOneWidget);

      // Prep & Shield: editable fields + PDF share + script copy + Still Us next prompt
      await tester.tap(find.text(AppCopy.pillarPrepAndShield));
      await tester.pumpAndSettle();
      final textFields = find.byType(CupertinoTextField);
      await tester.enterText(textFields.at(1), 'Mild fatigue since Tuesday.');
      await tester.enterText(textFields.at(2), 'Form signature needed.');
      await _settleIo(tester);

      await tester.ensureVisible(find.text('Export 1-page print PDF'));
      await tester.tap(find.text('Export 1-page print PDF'));
      await _settleIo(tester);
      expect(bridge.sharedPdfs.length, equals(1));
      final pdfHeader = ascii.decode(bridge.sharedPdfs.single.$2.sublist(0, 5));
      expect(pdfHeader, equals('%PDF-'));
      expect(find.textContaining('Opened '), findsOneWidget);

      await tester.ensureVisible(find.text('Copy text reply').first);
      await tester.tap(find.text('Copy text reply').first);
      await tester.pumpAndSettle();
      expect(copied, isNotEmpty);
      expect(find.text('Copied reply'), findsOneWidget);

      await tester.ensureVisible(find.text('Next prompt'));
      await tester.tap(find.text('Next prompt'));
      await tester.pumpAndSettle();
      expect(find.text('Bottom three movies'), findsOneWidget);

      // Support sheet: 911 guidance, accurate hours, and tel:/sms: bridge calls
      await tester.tap(find.text('988 & Support'));
      await tester.pumpAndSettle();
      expect(find.text(AppCopy.urgentMedicalGuidance), findsOneWidget);
      expect(find.textContaining(AppCopy.cancerHelplineHours), findsOneWidget);
      await tester.ensureVisible(find.text('Call 988'));
      await tester.tap(find.text('Call 988'));
      await tester.ensureVisible(find.text('Text 988'));
      await tester.tap(find.text('Text 988'));
      await tester.ensureVisible(find.text('Call 888-793-9355'));
      await tester.tap(find.text('Call 888-793-9355'));
      await tester.pumpAndSettle();
      expect(
        bridge.openedUrls,
        containsAll(['tel:988', 'sms:988', 'tel:8887939355']),
      );

      await tester.ensureVisible(find.text('Close'));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // About sheet dedication bookplate
      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(find.text('EX LIBRIS - CHAIRSIDE'), findsOneWidget);
      expect(find.text(AppCopy.dedicationHeading), findsOneWidget);
      expect(find.text(AppCopy.dedicationParagraphOne), findsOneWidget);
      expect(find.text(AppCopy.dedicationParagraphTwo), findsOneWidget);

      // Re-mount ChairsideApp using the same support dir and confirm persisted Visit Prep notes
      await tester.pumpWidget(const SizedBox.shrink());
      await _settleIo(tester);
      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          initialPillarIndex: 3,
        ),
      );
      await _settleIo(tester);
      expect(find.text('Mild fatigue since Tuesday.'), findsOneWidget);
      expect(find.text('Form signature needed.'), findsOneWidget);
      expect(find.text('Bottom three movies'), findsNothing);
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

    final timeoutClient = AnonymousEditionHttpClient(
      verifier: verifier,
      timeout: const Duration(milliseconds: 80),
      fetchBytes: (_, _) => Completer<Uint8List>().future,
    );
    await expectLater(
      timeoutClient.fetchLatestEdition(),
      throwsA(isA<TimeoutException>()),
    );

    final repoRoot = File('config/lifelines_seed.json').existsSync()
        ? Directory.current.path
        : '${Directory.current.path}/../..';
    final fontBytes = File(
      '$repoRoot/apps/chairside_app/assets/fonts/PlusJakartaSans-Variable.ttf',
    ).readAsBytesSync();
    final pdfBytes = await VisitPrepPdfBuilder().buildPdf(
      savedStories: const [],
      questions: const ['How does this compare to standard care?'],
      visitNotes: 'Ask about fatigue.',
      medsAndLogistics: 'Refill schedule.',
      triage: const TwoThingsTriage(urgentItems: ['Pick up prescription']),
      fontData: ByteData.sublistView(fontBytes),
    );
    expect(pdfBytes.length, greaterThan(100));
    expect(ascii.decode(pdfBytes.sublist(0, 5)), equals('%PDF-'));
  });

  test('ChairsideSeedBundle.builtIn matches all configs with zero fabricated stories', () {
    final bundle = ChairsideSeedBundle.builtIn();
    expect(bundle.stories, isEmpty);
    expect(bundle.drops, isEmpty);
    expect(bundle.lifelines.length, equals(24));
    expect(bundle.resets.length, equals(12));
    expect(bundle.scripts.length, equals(12));
    expect(bundle.stillUsPrompts.length, equals(12));

    final repoRoot = File('config/lifelines_seed.json').existsSync()
        ? Directory.current.path
        : '${Directory.current.path}/../..';

    final lifelinesJson = jsonDecode(
      File('$repoRoot/config/lifelines_seed.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final expectedLifelines = (lifelinesJson['lifelines']! as List<Object?>)
        .map((e) => LifelineProgram.fromJson(e! as Map<String, Object?>))
        .toList();
    for (var i = 0; i < expectedLifelines.length; i++) {
      expect(
        bundle.lifelines[i].toJson(),
        equals(expectedLifelines[i].toJson()),
      );
    }

    final expectedResets =
        (jsonDecode(
              File('$repoRoot/config/resets_seed.json').readAsStringSync(),
            ) as List<Object?>)
            .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
            .toList();
    const rules = RuleEngine();
    for (var i = 0; i < expectedResets.length; i++) {
      final actual = bundle.resets[i];
      final expected = expectedResets[i];
      expect(actual.id, equals(expected.id));
      expect(actual.toJson(), equals(expected.toJson()));
      expect(
        actual.hapticPattern.toJson(),
        equals(expected.hapticPattern.toJson()),
      );
      expect(
        rules.evaluateInput(
          RuleInput(
            text: '${actual.title} ${actual.subtitle} ${actual.skepticNote}',
            sourceUrl: actual.citationUrl,
            hapticPattern: actual.hapticPattern,
            targetDurationSeconds: actual.durationSeconds,
            transcript: actual.transcript,
          ),
        ),
        isEmpty,
      );
    }

    final shieldJson = jsonDecode(
      File('$repoRoot/config/shield_seed.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final expectedScripts = (shieldJson['shield_scripts']! as List<Object?>)
        .map((e) => BoundaryScript.fromJson(e! as Map<String, Object?>))
        .toList();
    for (var i = 0; i < expectedScripts.length; i++) {
      expect(bundle.scripts[i].toJson(), equals(expectedScripts[i].toJson()));
    }
    final expectedPrompts = (shieldJson['still_us_prompts']! as List<Object?>)
        .map((e) => StillUsPrompt.fromJson(e! as Map<String, Object?>))
        .toList();
    for (var i = 0; i < expectedPrompts.length; i++) {
      expect(
        bundle.stillUsPrompts[i].toJson(),
        equals(expectedPrompts[i].toJson()),
      );
    }

    final keysJson = jsonDecode(
      File('$repoRoot/config/edition_keys.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final expectedKeys = EditionKeySet.fromJson(keysJson);
    expect(
      ChairsideSeedBundle.editionKeySet.activeKeyId,
      equals(expectedKeys.activeKeyId),
    );
    expect(ChairsideSeedBundle.editionKeySet.keys, equals(expectedKeys.keys));

    final tokensJson = jsonDecode(
      File('$repoRoot/config/design_tokens.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final dl =
        (tokensJson['palettes']! as Map<String, Object?>)['daylight']!
            as Map<String, Object?>;
    expect(
      bundle.palettes['daylight']!.accentPrimary,
      equals(dl['accent_primary']),
    );
    expect(
      bundle.palettes['daylight']!.accentSecondary,
      equals(dl['accent_secondary']),
    );
    expect(bundle.palettes['daylight']!.statusOpen, equals(dl['status_open']));
    expect(
      bundle.palettes['daylight']!.statusWaitlist,
      equals(dl['status_waitlist']),
    );
  });

  test(
    'ChairsideLocalStore serializes 50 concurrent saves and recovers from .bak',
    () async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_store_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      final store = ChairsideLocalStore(
        supportDir: '${tmpDir.path}/support',
        cachesDir: '${tmpDir.path}/caches',
      );
      const baseState = ChairsideState();

      await Future.wait([
        for (var i = 0; i < 50; i++)
          store.saveState(
            PersistedChairsideSnapshot(
              state: baseState.copyWith(visitNotes: 'Note #$i'),
              checkedQuestionIndices: {i % 3},
              medsAndLogistics: 'Meds #$i',
              paletteMode: 'auto',
              savedStories: [_fixtureStory(id: 'saved-$i')],
            ),
          ),
      ]);

      final tmpLeftovers = Directory('${tmpDir.path}/support')
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(tmpLeftovers, isEmpty);

      final loaded = await store.loadState(baseState);
      expect(loaded, isNotNull);
      expect(loaded!.state.visitNotes, equals('Note #49'));
      expect(loaded.medsAndLogistics, equals('Meds #49'));
      expect(loaded.savedStories.single.id, equals('saved-49'));

      // Corrupt primary file; loadState must recover from .bak (#48).
      File('${tmpDir.path}/support/visit_prep_state.json')
          .writeAsStringSync('{corrupted json');
      final recovered = await store.loadState(baseState);
      expect(recovered, isNotNull);
      expect(recovered!.state.visitNotes, equals('Note #48'));
    },
  );

  testWidgets(
    'shows Offline seed before verification, pins 988 at 1024x768 3.1x, handles Wi-Fi dial fallback, and preserves saved story snapshots',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_r2_ipad_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final bridge = FakeHostBridge(
        cachesDir: '${tmpDir.path}/caches',
        supportDir: '${tmpDir.path}/support',
      )..openUrlResult = false;

      final seed = ChairsideSeedBundle.builtIn();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(1024, 768),
            textScaler: TextScaler.linear(3.1),
            disableAnimations: true,
          ),
          child: ChairsideApp(hostBridge: bridge, seedBundle: seed),
        ),
      );
      await _settleIo(tester);

      expect(find.text('Offline seed'), findsWidgets);
      expect(find.text('Verified offline'), findsNothing);
      expect(find.text('988 & Support'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Open 988 & Support sheet and tap Call 988 with openUrl returning false.
      await tester.tap(find.text('988 & Support').first);
      await tester.pump();
      await tester.ensureVisible(find.text('Call 988'));
      await tester.tap(find.text('Call 988'));
      await tester.pump();
      expect(
        find.text(
          'Direct dialing is unavailable on this device. Copy or dial this number:',
        ),
        findsOneWidget,
      );
      expect(find.text('Copy number'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Unmount first so the prior state's dispose() runs before the new
      // app instance registers its audioFinished listener (simulating relaunch).
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      // Now verify live audioFinished callback and ttsSpeak offline fallback.
      tester.view.physicalSize = const Size(390, 844);
      final firstReset = seed.resets.first;
      final resetsWithUncachedAudio = <GroundedReset>[
        GroundedReset(
          id: firstReset.id,
          situation: firstReset.situation,
          title: firstReset.title,
          subtitle: firstReset.subtitle,
          durationSeconds: firstReset.durationSeconds,
          evidenceMechanism: firstReset.evidenceMechanism,
          skepticNote: firstReset.skepticNote,
          citationUrl: firstReset.citationUrl,
          hapticPattern: firstReset.hapticPattern,
          transcript: firstReset.transcript,
          audio: ResetAudioAsset(
            url: 'https://readchairside.com/audio/v1/parked-car-before-clinic.0123456789ab.m4a',
            sha256: 'a' * 64,
            bytes: 1024,
            durationSeconds: 93,
            voiceId: 'gemini-3.8-vindemiatrix-v1',
          ),
        ),
        ...seed.resets.skip(1),
      ];
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.0),
            disableAnimations: true,
          ),
          child: ChairsideApp(
            key: const ValueKey('r2-live-edition-1'),
            hostBridge: bridge,
            seedBundle: seed,
            editionClient: await _mockEditionClient(
              EditionPayload(
                publishedAt: DateTime.utc(2026, 12, 28, 15),
                editionDate: '2026-12-28',
                summary: 'Live edition.',
                stories: [
                  _fixtureStory(
                    id: 'story-expire-1',
                    headline: 'Saved trial headline.',
                  ),
                ],
                drops: const [],
                lifelines: seed.lifelines,
                resets: resetsWithUncachedAudio,
                corrections: const [],
              ),
            ),
          ),
        ),
      );
      await _settleIo(tester);
      expect(find.text('Verified offline'), findsWidgets);

      // Bookmark the story, then verify Reset offline fallback & audioFinished.
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await _settleIo(tester);

      await tester.tap(find.text('Resets').last);
      await tester.pump();
      await tester.ensureVisible(find.text('Play voice').first);
      await tester.tap(find.text('Play voice').first);
      await _settleIo(tester);
      expect(bridge.spokenTexts, isNotEmpty);
      expect(find.text('Offline: reading transcript aloud.'), findsOneWidget);
      expect(find.text('Stop voice'), findsOneWidget);
      bridge.simulateAudioFinished();
      await tester.pump();
      expect(find.text('Play voice'), findsWidgets);

      // Re-mount cleanly with a newer edition omitting story-expire-1; snapshot must remain in Visit Prep.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.0),
            disableAnimations: true,
          ),
          child: ChairsideApp(
            key: const ValueKey('r2-live-edition-2'),
            hostBridge: bridge,
            seedBundle: seed,
            editionClient: await _mockEditionClient(
              EditionPayload(
                publishedAt: DateTime.utc(2026, 12, 29, 15),
                editionDate: '2026-12-29',
                summary: 'Next edition without old story.',
                stories: const [],
                drops: const [],
                lifelines: seed.lifelines,
                resets: seed.resets,
                corrections: const [],
              ),
            ),
          ),
        ),
      );
      await _settleIo(tester);
      await tester.tap(find.text(AppCopy.pillarPrepAndShield).last);
      await tester.pump();
      expect(find.text('Saved trial headline.'), findsOneWidget);
    },
  );

  testWidgets(
    'marks saved story retracted from edition corrections when omitted from stories and persists to PDF',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('chairside_r3_ret_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final support = '${tempDir.path}/support';
      final caches = '${tempDir.path}/caches';
      final bridge = FakeHostBridge(supportDir: support, cachesDir: caches);
      final seed = ChairsideSeedBundle.builtIn();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final storyToRetract = _fixtureStory(
        id: 'story-corr-ret-1',
        headline: 'Initial saved dispatch headline.',
      );
      final clientDay1 = (await tester.runAsync(
        () => _mockEditionClient(
          EditionPayload(
            publishedAt: DateTime.utc(2026, 12, 28, 15),
            editionDate: '2026-12-28',
            summary: 'Day 1 edition.',
            stories: [storyToRetract],
            drops: const [],
            lifelines: seed.lifelines,
            resets: seed.resets,
            corrections: const [],
          ),
        ),
      ))!;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.0),
            disableAnimations: true,
          ),
          child: ChairsideApp(
            key: const ValueKey('r3-ret-1'),
            hostBridge: bridge,
            seedBundle: seed,
            editionClient: clientDay1,
          ),
        ),
      );
      await _settleIo(tester);

      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await _settleIo(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final clientDay2 = (await tester.runAsync(
        () => _mockEditionClient(
          EditionPayload(
            publishedAt: DateTime.utc(2026, 12, 29, 15),
            editionDate: '2026-12-29',
            summary: 'Day 2 edition with retraction.',
            stories: const [],
            drops: const [],
            lifelines: seed.lifelines,
            resets: seed.resets,
            corrections: const [
              CorrectionEntry(
                id: 'corr-r3-1',
                targetId: 'story-corr-ret-1',
                actionKind: 'retract-story',
                publicNote: 'Retracted due to updated trial erratum.',
                createdAt: '2026-12-29T15:00:00Z',
              ),
            ],
          ),
        ),
      ))!;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.0),
            disableAnimations: true,
          ),
          child: ChairsideApp(
            key: const ValueKey('r3-ret-2'),
            hostBridge: bridge,
            seedBundle: seed,
            editionClient: clientDay2,
          ),
        ),
      );
      await _settleIo(tester);

      await tester.tap(find.text(AppCopy.pillarPrepAndShield).last);
      await tester.pump();
      expect(find.text('RETRACTED'), findsOneWidget);
      expect(
        find.text('Retracted due to updated trial erratum.'),
        findsOneWidget,
      );

      final store = ChairsideLocalStore(supportDir: support, cachesDir: caches);
      final loaded = await tester.runAsync(
        () => store.loadState(const ChairsideState()),
      );
      expect(loaded, isNotNull);
      expect(loaded!.savedStories.single.retracted, isTrue);
      expect(
        loaded.savedStories.single.correctionNote,
        equals('Retracted due to updated trial erratum.'),
      );

      final pdfBytes = (await tester.runAsync(
        () => VisitPrepPdfBuilder().buildPdf(
          savedStories: loaded.savedStories,
          questions: loaded.state.questions,
          visitNotes: loaded.state.visitNotes,
          triage: loaded.state.triage,
          medsAndLogistics: loaded.medsAndLogistics,
        ),
      ))!;
      expect(pdfBytes.length, greaterThan(100));
    },
  );

  testWidgets(
    'stops pacer on natural audio finish, supports silent pacer, preserves haptic progress, and stops on pillar switch',
    (tester) async {
      final bridge = FakeHostBridge(supportDir: '', cachesDir: '');
      final seed = ChairsideSeedBundle.builtIn();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.0),
            disableAnimations: false,
          ),
          child: ChairsideApp(
            key: const ValueKey('r3-pacer-1'),
            hostBridge: bridge,
            seedBundle: seed,
            initialPillarIndex: 2,
          ),
        ),
      );
      await tester.pump();

      await tester.ensureVisible(find.text('Play voice').first);
      await tester.tap(find.text('Play voice').first);
      await tester.pump();
      expect(find.text('Stop voice'), findsOneWidget);
      expect(find.text('Pause pacer'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('00:02 / '), findsOneWidget);

      // Natural audio finish stops pacer timer automatically.
      bridge.simulateAudioFinished();
      await tester.pump();
      expect(find.text('Play voice'), findsWidgets);
      expect(find.text('Start silent pacer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.textContaining('00:02 / '), findsOneWidget);

      // Silent pacer runs with zero audio and zero haptics.
      bridge.spokenTexts.clear();
      bridge.playedPaths.clear();
      await tester.ensureVisible(find.text('Start silent pacer'));
      await tester.tap(find.text('Start silent pacer'));
      await tester.pump();
      expect(find.text('Pause pacer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('00:04 / '), findsOneWidget);
      expect(bridge.spokenTexts, isEmpty);
      expect(bridge.playedPaths, isEmpty);
      expect(bridge.hapticActive, isFalse);

      // Toggling haptics ON and OFF mid-reset preserves elapsed progress.
      await tester.ensureVisible(find.text('Haptic pulse OFF'));
      await tester.tap(find.text('Haptic pulse OFF'));
      await tester.pump();
      expect(bridge.hapticActive, isTrue);
      expect(find.textContaining('00:04 / '), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('00:05 / '), findsOneWidget);
      await tester.tap(find.text('Haptic pulse ON'));
      await tester.pump();
      expect(bridge.hapticActive, isFalse);
      expect(find.textContaining('00:05 / '), findsOneWidget);
      expect(find.text('Pause pacer'), findsOneWidget);

      // Pause pacer holds progress without resetting.
      await tester.ensureVisible(find.text('Pause pacer'));
      await tester.tap(find.text('Pause pacer'));
      await tester.pump();
      expect(find.text('Start silent pacer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('00:05 / '), findsOneWidget);

      // Switching away from Resets stops active silent pacer cleanly.
      await tester.tap(find.text('Start silent pacer'));
      await tester.pump();
      expect(find.text('Pause pacer'), findsOneWidget);
      await tester.tap(find.text(AppCopy.pillarToday).last);
      await tester.pump();
      await tester.tap(find.text(AppCopy.pillarResets).last);
      await tester.pump();
      expect(find.text('Start silent pacer'), findsOneWidget);
      expect(find.textContaining('00:00 / '), findsOneWidget);
    },
  );

  testWidgets(
    'switching resets mid-download caches verified audio without playing over newly selected reset',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_r4_audio_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });

      final fakeAudioBytes = Uint8List.fromList(
        List<int>.generate(128, (i) => (i * 11) & 0xFF),
      );
      final fakeAudioSha = (await tester.runAsync(
        () => sha256Hex(fakeAudioBytes),
      ))!;
      const audioUrl =
          'https://readchairside.com/audio/v1/parked-car-before-clinic.abcdef123456.m4a';
      final audioCompleter = Completer<Uint8List>();

      final builtInResets = ChairsideSeedBundle.builtIn().resets;
      final first = builtInResets.first;
      final resetsWithAudio = <GroundedReset>[
        GroundedReset(
          id: first.id,
          situation: first.situation,
          title: first.title,
          subtitle: first.subtitle,
          durationSeconds: first.durationSeconds,
          evidenceMechanism: first.evidenceMechanism,
          skepticNote: first.skepticNote,
          citationUrl: first.citationUrl,
          hapticPattern: first.hapticPattern,
          transcript: first.transcript,
          audio: ResetAudioAsset(
            url: audioUrl,
            sha256: fakeAudioSha,
            bytes: fakeAudioBytes.length,
            durationSeconds: 93,
            voiceId: 'gemini-3.8-vindemiatrix-v1',
          ),
        ),
        ...builtInResets.skip(1),
      ];

      final client = (await tester.runAsync(() async {
        final signer = EditionSigner.fromSeed(
          keyId: '2027-01',
          seedBytes: List<int>.generate(32, (i) => i + 23),
        );
        final pub = await signer.publicKeyBase64();
        final env = await signer.signPayload(
          EditionPayload(
            editionDate: '2026-12-28',
            publishedAt: DateTime.utc(2026, 12, 28, 12),
            summary: 'Mid-download switch test edition.',
            stories: const [],
            drops: const [],
            lifelines: ChairsideSeedBundle.builtIn().lifelines,
            resets: resetsWithAudio,
            corrections: const [],
          ),
        );
        final rawEnv = Uint8List.fromList(
          utf8.encode(jsonEncode(env.toJson())),
        );
        final verifier = EditionVerifier(
          keySet: EditionKeySet(activeKeyId: '2027-01', keys: {'2027-01': pub}),
        );
        return AnonymousEditionHttpClient(
          verifier: verifier,
          fetchBytes: (uri, _) {
            if (uri.toString() == audioUrl) {
              return audioCompleter.future;
            }
            return Future<Uint8List>.value(rawEnv);
          },
        );
      }))!;

      final bridge = FakeHostBridge(
        cachesDir: '${tmpDir.path}/caches',
        supportDir: '${tmpDir.path}/support',
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(1.0),
            disableAnimations: true,
          ),
          child: ChairsideApp(
            key: const ValueKey('r4-audio-switch'),
            hostBridge: bridge,
            seedBundle: ChairsideSeedBundle.builtIn(),
            editionClient: client,
            initialPillarIndex: 2,
          ),
        ),
      );
      await _settleIo(tester);

      await tester.ensureVisible(find.text('Play voice'));
      await tester.tap(find.text('Play voice'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump();
        if (find.text('Downloading verified audio...').evaluate().isNotEmpty) {
          break;
        }
      }
      expect(find.text('Downloading verified audio...'), findsOneWidget);

      await tester.ensureVisible(find.text('Before sleep'));
      await tester.tap(find.text('Before sleep'));
      await tester.pump();

      await tester.runAsync(() async {
        audioCompleter.complete(fakeAudioBytes);
      });
      await _settleIo(tester);

      final cachedFile = File(
        '${tmpDir.path}/caches/audio/parked-car-before-clinic.abcdef123456.m4a',
      );
      expect(cachedFile.existsSync(), isTrue);
      expect(bridge.playedPaths, isEmpty);
      expect(bridge.spokenTexts, isEmpty);
      expect(find.text('Play voice'), findsOneWidget);
      expect(find.text('Stop voice'), findsNothing);
    },
  );

  testWidgets(
    'Boundary Shield supports Helper token, Copy without share sheet, Share button, and edit clearing Copied reply',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_wb_sh_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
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

      final bridge = FakeHostBridge(
        cachesDir: '${tmpDir.path}/caches',
        supportDir: '${tmpDir.path}/support',
      );
      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: bridge,
          seedBundle: ChairsideSeedBundle.builtIn(),
          initialPillarIndex: 3,
        ),
      );
      await _settleIo(tester);

      // Neutral defaults contain [Name] and [Helper] without pre-filled personal names.
      expect(find.textContaining('Going forward [Helper]'), findsOneWidget);
      expect(find.textContaining('Sam'), findsNothing);

      // Fill [Helper] token field and verify interpolation updates live.
      final helperField = find.widgetWithText(
        CupertinoTextField,
        'Point person',
      );
      await tester.ensureVisible(helperField);
      await tester.enterText(helperField, 'Maya');
      await tester.pump();
      expect(find.textContaining('Going forward Maya'), findsOneWidget);

      // Copy text reply uses clipboard only and never invokes share sheet.
      await tester.ensureVisible(find.text('Copy text reply').first);
      await tester.tap(find.text('Copy text reply').first);
      await tester.pump();
      expect(copied, hasLength(1));
      expect(bridge.sharedTexts, isEmpty);
      expect(find.text('Copied reply'), findsOneWidget);
      expect(find.text('Copied to clipboard.'), findsOneWidget);

      // Editing a token clears stale Copied reply feedback.
      await tester.ensureVisible(helperField);
      await tester.enterText(helperField, 'Devon');
      await tester.pump();
      expect(find.text('Copied reply'), findsNothing);
      expect(find.text('Copied to clipboard.'), findsNothing);
      expect(find.textContaining('Going forward Devon'), findsOneWidget);

      // Separate Share... button opens the native share bridge.
      await tester.ensureVisible(find.text('Share...').first);
      await tester.tap(find.text('Share...').first);
      await tester.pump();
      expect(bridge.sharedTexts, hasLength(1));
    },
  );

  testWidgets(
    'shows calm loading card during hydration, handles timeout Try again, and reports https openUrl failure',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_wb_net_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final storageCompleter = Completer<Map<String, String>>();
      final slowBridge = _DelayedStorageHostBridge(
        storageFuture: storageCompleter.future,
        openUrlResult: false,
      );

      final verifier = EditionVerifier(
        keySet: ChairsideSeedBundle.editionKeySet,
      );

      var attempts = 0;
      final retryClient = AnonymousEditionHttpClient(
        verifier: verifier,
        fetchBytes: (_, _) async {
          attempts++;
          throw TimeoutException('network hang');
        },
      );

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: slowBridge,
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: retryClient,
        ),
      );
      await tester.pump();
      expect(find.text('Loading your reading room...'), findsOneWidget);
      expect(find.text('QUIET RESEARCH DAY'), findsNothing);

      storageCompleter.complete({
        'caches': '${tmpDir.path}/caches',
        'support': '${tmpDir.path}/support',
      });
      await _settleIo(tester);

      expect(find.text('QUIET RESEARCH DAY'), findsOneWidget);
      expect(
        find.text('Connection timed out. Showing built-in field guide.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      final beforeRetry = attempts;
      await tester.tap(find.text('Try again'));
      await _settleIo(tester);
      expect(attempts, greaterThan(beforeRetry));

      // Verify https openUrl failure displays non-blocking notice banner with Copy link / Dismiss.
      await tester.tap(find.text(AppCopy.pillarLifelines));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Open official program site').first);
      await tester.tap(find.text('Open official program site').first);
      await tester.pump();
      expect(
        find.textContaining('Could not open external link on this device:'),
        findsOneWidget,
      );
      expect(find.text('Copy link'), findsOneWidget);
      await tester.ensureVisible(find.text('Dismiss'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dismiss'));
      await tester.pump();
      expect(
        find.textContaining('Could not open external link on this device:'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'persists TwoThingsTriage across restarts and Kids at home (3) pill shows all 3 kids programs immediately',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_wb_tri_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          initialPillarIndex: 1,
        ),
      );
      await _settleIo(tester);

      // Tapping Kids at home (3) directly displays all 3 kids programs even when toggle started OFF.
      expect(find.text('All (21)'), findsOneWidget);
      await tester.ensureVisible(find.text('Kids at home (3)'));
      await tester.tap(find.text('Kids at home (3)'));
      await _settleIo(tester);
      expect(find.text('Kesem'), findsOneWidget);
      expect(find.text('All (24)'), findsOneWidget);

      // Enter Two things today values on Prep & Shield and verify reload persistence.
      await tester.tap(find.text(AppCopy.pillarPrepAndShield));
      await tester.pumpAndSettle();
      final urgent1 = find.widgetWithText(
        CupertinoTextField,
        'Urgent item 1 (optional)',
      );
      final delegateField = find.widgetWithText(
        CupertinoTextField,
        'Delegate to someone else (optional)',
      );
      final undoneField = find.widgetWithText(
        CupertinoTextField,
        AppCopy.leaveUndoneLabel,
      );
      await tester.ensureVisible(urgent1);
      await tester.enterText(urgent1, 'Pick up labs printout');
      await tester.ensureVisible(delegateField);
      await tester.enterText(delegateField, 'Ask Maya to walk the dog');
      await tester.ensureVisible(undoneField);
      await tester.enterText(undoneField, 'Skip folding laundry');
      await _settleIo(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await _settleIo(tester);
      await tester.pumpWidget(
        ChairsideApp(
          key: const ValueKey('wb-triage-reload'),
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          initialPillarIndex: 3,
        ),
      );
      await _settleIo(tester);
      expect(find.text('Pick up labs printout'), findsOneWidget);
      expect(find.text('Ask Maya to walk the dog'), findsOneWidget);
      expect(find.text('Skip folding laundry'), findsOneWidget);
    },
  );

  test('LocalStore reports write errors and uses audio stat metadata index to skip repeat SHA-256 hashing', () async {
    final tmpDir = Directory.systemTemp.createTempSync('chairside_wb_idx_');
    addTearDown(() => tmpDir.deleteSync(recursive: true));

    final errors = <String>[];
    // Using a regular file path as supportDir forces directory creation failure.
    final blockingFile = File('${tmpDir.path}/blocker')..writeAsStringSync('x');
    final failingStore = ChairsideLocalStore(
      supportDir: blockingFile.path,
      cachesDir: '${tmpDir.path}/caches',
      onWriteError: (op, _) => errors.add(op),
    );
    final wrote = await failingStore.saveState(
      const PersistedChairsideSnapshot(
        state: ChairsideState(),
        checkedQuestionIndices: {},
        medsAndLogistics: '',
        paletteMode: 'auto',
      ),
    );
    expect(wrote, isFalse);
    expect(errors, contains('saveState'));

    final bytes = Uint8List.fromList(List<int>.generate(64, (i) => i + 3));
    final sha = await sha256Hex(bytes);
    final asset = ResetAudioAsset(
      url: 'https://readchairside.com/audio/v1/parked-car.0123456789ab.m4a',
      sha256: sha,
      bytes: bytes.length,
      durationSeconds: 30,
      voiceId: 'gemini-3.8-vindemiatrix-v1',
    );
    final store = ChairsideLocalStore(
      supportDir: '${tmpDir.path}/support',
      cachesDir: '${tmpDir.path}/caches',
    );
    final savedPath = await store.saveVerifiedAudio(asset: asset, bytes: bytes);
    expect(savedPath, isNotNull);
    final indexFile = File('${tmpDir.path}/caches/audio_verify_index.json');
    expect(indexFile.existsSync(), isTrue);

    final verifier = EditionVerifier(keySet: ChairsideSeedBundle.editionKeySet);
    final savedFile = File(savedPath!);
    final originalModified = savedFile.statSync().modified;
    // Overwrite with corrupt bytes of identical length and preserved mtime;
    // the stat metadata index returns the cached path without re-hashing.
    savedFile.writeAsBytesSync(List<int>.filled(bytes.length, 0xAA));
    savedFile.setLastModifiedSync(originalModified);
    final hitPath = await store.verifiedCachedAudioPath(
      asset: asset,
      verifier: verifier,
    );
    expect(hitPath, equals(savedPath));

    // Mutating file size forces SHA-256 verification and deletes corrupt bytes.
    savedFile.writeAsBytesSync([...bytes, 99, 100]);
    final invalidPath = await store.verifiedCachedAudioPath(
      asset: asset,
      verifier: verifier,
    );
    expect(invalidPath, isNull);
    expect(savedFile.existsSync(), isFalse);
  });

  testWidgets(
    'iPad Margin Inspector follows focused story on Today and shows contextual notes on other pillars',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_wb_ipad_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      tester.view.physicalSize = const Size(1024, 1366);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final client = await _mockEditionClient(
        EditionPayload(
          editionDate: '2026-12-29',
          publishedAt: DateTime.utc(2026, 12, 29, 14),
          summary: 'Two story inspector test.',
          stories: [
            _fixtureStory(
              id: 'story-first',
              headline: 'First dispatch headline.',
            ),
            const ResearchStory(
              id: 'story-second',
              badge: 'Phase 2 trial',
              headline: 'Second dispatch headline.',
              whyItMatters: 'Helpful symptom finding.',
              evidenceStage: EvidenceStage.phase2,
              takeaways: [
                StoryTakeaway(
                  label: 'Result',
                  text: 'Fatigue scores improved mildly.',
                ),
                StoryTakeaway(
                  label: 'Limit',
                  text: 'Short six-week follow-up window.',
                ),
              ],
              howItWorks: 'Two groups compared weekly.',
              whatsMissing: 'Second story missing long-term data.',
              sourceUrl: 'https://www.cancer.gov/research',
              sourceCredit: 'NCI',
              glossary: [
                GlossaryEntry(
                  term: 'Patient-reported outcome',
                  definition: 'Symptom survey filled out by the patient.',
                ),
              ],
            ),
          ],
          drops: const [],
          lifelines: ChairsideSeedBundle.builtIn().lifelines,
          resets: ChairsideSeedBundle.builtIn().resets,
          corrections: const [],
        ),
      );

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: client,
        ),
      );
      await _settleIo(tester);

      // Initially focused on Story #1.
      expect(find.text('Progression-free survival'), findsOneWidget);
      expect(find.text('Patient-reported outcome'), findsNothing);

      // Tapping Story #2 updates the 268pt Margin Inspector.
      await tester.ensureVisible(find.text('Second dispatch headline.'));
      await tester.tap(find.text('Second dispatch headline.'));
      await tester.pump();
      expect(find.text('Patient-reported outcome'), findsOneWidget);
      expect(find.text('Second story missing long-term data.'), findsWidgets);

      // Switching pillars replaces story glossary with contextual pillar guidance.
      await tester.tap(find.text(AppCopy.pillarLifelines));
      await tester.pump();
      expect(find.text('LIFELINES INDEX'), findsOneWidget);
      expect(find.text('GLOSSARY TERMS'), findsNothing);

      await tester.tap(find.text(AppCopy.pillarResets));
      await tester.pump();
      expect(find.text('QUIET CLINIC PACER'), findsOneWidget);

      await tester.tap(find.text(AppCopy.pillarPrepAndShield));
      await tester.pump();
      expect(find.text('STORED ONLY ON THIS DEVICE'), findsOneWidget);
    },
  );

  test('VisitPrepPdfBuilder renders checkboxes, story metadata, footer, and omits empty triage', () async {
    final emptyTriageBytes = await VisitPrepPdfBuilder().buildPdf(
      savedStories: [_fixtureStory(id: 'pdf-s1', publishedDate: '2026-12-27')],
      questions: const ['Ask about scan timing', 'Confirm dose schedule'],
      checkedQuestionIndices: const {1},
      visitNotes: 'Mild fatigue.',
      medsAndLogistics: 'Refill next week.',
      triage: const TwoThingsTriage(),
      generatedAt: DateTime.utc(2026, 12, 29),
      compress: false,
    );
    String extractPdfText(Uint8List bytes) {
      final raw = latin1.decode(bytes);
      final tokenPattern = RegExp(r'\[\(((?:\\.|[^\\)])*)\)\]TJ');
      final unescapePattern = RegExp(r'\\(.)');
      return tokenPattern
          .allMatches(raw)
          .map(
            (m) => m
                .group(1)!
                .replaceAllMapped(unescapePattern, (u) => u.group(1)!),
          )
          .join(' ');
    }

    final emptyText = extractPdfText(emptyTriageBytes);
    expect(emptyText, contains('[ ] Ask about scan timing'));
    expect(emptyText, contains('[x] Confirm dose schedule'));
    expect(emptyText, contains('2026-12-27 | Phase 3 RCT'));
    expect(emptyText, contains('Printed 2026-12-29'));
    expect(emptyText, contains('Page 1 of 1'));
    expect(emptyText, isNot(contains('Two things today')));

    final populatedBytes = await VisitPrepPdfBuilder().buildPdf(
      savedStories: const [],
      questions: const [],
      visitNotes: '',
      triage: const TwoThingsTriage(urgentItems: ['Call pharmacy']),
      generatedAt: DateTime.utc(2026, 12, 29),
      compress: false,
    );
    final populatedText = extractPdfText(populatedBytes);
    expect(populatedText, contains('Two things today'));
    expect(populatedText, contains('Urgent: Call pharmacy'));
  });

  testWidgets(
    'conditional If-None-Match refresh caches ETag and skips re-decode on HTTP 304',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_etag_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final clientData = (await tester.runAsync(() async {
        final signer = EditionSigner.fromSeed(
          keyId: '2027-01',
          seedBytes: List<int>.generate(32, (i) => i + 41),
        );
        final pub = await signer.publicKeyBase64();
        final env = await signer.signPayload(
          EditionPayload(
            editionDate: '2026-12-30',
            publishedAt: DateTime.utc(2026, 12, 30, 12),
            summary: 'ETag test edition.',
            stories: [
              _fixtureStory(id: 'etag-s1', publishedDate: '2026-12-30'),
            ],
            drops: const [],
            lifelines: ChairsideSeedBundle.builtIn().lifelines,
            resets: ChairsideSeedBundle.builtIn().resets,
            corrections: const [],
          ),
        );
        final rawEnv = Uint8List.fromList(
          utf8.encode(jsonEncode(env.toJson())),
        );
        final verifier = EditionVerifier(
          keySet: EditionKeySet(activeKeyId: '2027-01', keys: {'2027-01': pub}),
        );
        return (rawEnv: rawEnv, verifier: verifier);
      }))!;

      final sentIfNoneMatch = <String?>[];
      final client = AnonymousEditionHttpClient(
        verifier: clientData.verifier,
        fetchConditional: (uri, maxBytes, {ifNoneMatch}) async {
          sentIfNoneMatch.add(ifNoneMatch);
          if (ifNoneMatch == '"v1"') {
            return const RawConditionalResponse(
              statusCode: HttpStatus.notModified,
              etag: '"v1"',
            );
          }
          return RawConditionalResponse(
            statusCode: HttpStatus.ok,
            bytes: clientData.rawEnv,
            etag: '"v1"',
          );
        },
      );

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: client,
        ),
      );
      await _settleIo(tester);

      expect(sentIfNoneMatch, equals([null]));
      expect(
        File('${tmpDir.path}/support/cached_edition.etag')
            .readAsStringSync()
            .trim(),
        equals('"v1"'),
      );
      expect(find.text('Verified edition 2026-12-30.'), findsOneWidget);

      await tester.ensureVisible(find.text('Refresh edition'));
      await tester.tap(find.text('Refresh edition'));
      await _settleIo(tester);

      expect(sentIfNoneMatch, equals([null, '"v1"']));
      expect(
        find.text('Verified edition 2026-12-30 (up to date).'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'each pillar uses an isolated ScrollController starting at offset 0',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_scroll_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final client = await _mockEditionClient(
        EditionPayload(
          editionDate: '2026-12-30',
          publishedAt: DateTime.utc(2026, 12, 30, 12),
          summary: 'Scroll isolation edition.',
          stories: [
            _fixtureStory(id: 'sc-1', publishedDate: '2026-12-30'),
            _fixtureStory(id: 'sc-2', publishedDate: '2026-12-30'),
            _fixtureStory(id: 'sc-3', publishedDate: '2026-12-30'),
          ],
          drops: const [],
          lifelines: ChairsideSeedBundle.builtIn().lifelines,
          resets: ChairsideSeedBundle.builtIn().resets,
          corrections: const [],
        ),
      );

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: client,
        ),
      );
      await _settleIo(tester);

      final todayScroll = tester
          .widget<SingleChildScrollView>(
            find.byKey(const PageStorageKey<String>('pillar-scroll-0')),
          )
          .controller!;
      todayScroll.jumpTo(260);
      await tester.pump();
      expect(todayScroll.offset, greaterThan(200));

      await tester.tap(find.text(AppCopy.pillarLifelines));
      await tester.pump();
      final lifelinesScroll = tester
          .widget<SingleChildScrollView>(
            find.byKey(const PageStorageKey<String>('pillar-scroll-1')),
          )
          .controller!;
      expect(lifelinesScroll.offset, equals(0.0));

      await tester.tap(find.text(AppCopy.pillarToday));
      await tester.pump();
      expect(
        tester
            .widget<SingleChildScrollView>(
              find.byKey(const PageStorageKey<String>('pillar-scroll-0')),
            )
            .controller!
            .offset,
        greaterThan(200),
      );
    },
  );

  testWidgets(
    'High Contrast mode propagates 2.0pt borders across cards and controls',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_hc_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
        ),
      );
      await _settleIo(tester);

      await tester.tap(find.text('About'));
      await tester.pump();
      await tester.ensureVisible(find.text('High Contrast'));
      await tester.tap(find.text('High Contrast'));
      await tester.pump();

      final twoPtBorders = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) {
            final dec = c.decoration;
            if (dec is! BoxDecoration) return false;
            final b = dec.border;
            if (b is! Border) return false;
            return b.top.width == 2.0 &&
                b.bottom.width == 2.0 &&
                b.left.width == 2.0 &&
                b.right.width == 2.0;
          });
      expect(twoPtBorders, isNotEmpty);
    },
  );

  testWidgets(
    'utility sheet blocks background semantics, dismisses on backdrop tap, and ignores inside taps',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_sheet_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpDir.path}/caches',
            supportDir: '${tmpDir.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
        ),
      );
      await _settleIo(tester);

      await tester.tap(find.text('About'));
      await tester.pump();

      expect(find.text('About & Reading Comfort'), findsOneWidget);
      final excludes = tester.widgetList<ExcludeSemantics>(
        find.byType(ExcludeSemantics),
      );
      expect(excludes.any((w) => w.excluding), isTrue);
      final ignores = tester.widgetList<IgnorePointer>(
        find.byType(IgnorePointer),
      );
      expect(ignores.any((w) => w.ignoring), isTrue);
      final scopes = tester.widgetList<Semantics>(find.byType(Semantics));
      expect(scopes.any((s) => s.properties.scopesRoute == true), isTrue);

      // Tapping inside the sheet card must keep it open.
      await tester.tap(find.text('About & Reading Comfort'));
      await tester.pump();
      expect(find.text('About & Reading Comfort'), findsOneWidget);

      // Tapping the dimmed backdrop outside the sheet card closes it.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      expect(find.text('About & Reading Comfort'), findsNothing);
    },
  );

  testWidgets(
    'platformHighContrast stays active in Daylight/Evening and explicit HC Light/Dark override polarity',
    (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('chairside_hcp_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final seedBundle = ChairsideSeedBundle.builtIn();
      final dayHcBg = Color(
        int.parse(
          'FF${seedBundle.palettes['daylight_high_contrast']!.canvas.replaceFirst('#', '')}',
          radix: 16,
        ),
      );
      final eveHcBg = Color(
        int.parse(
          'FF${seedBundle.palettes['evening_high_contrast']!.canvas.replaceFirst('#', '')}',
          radix: 16,
        ),
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            highContrast: true,
            platformBrightness: Brightness.dark,
          ),
          child: ChairsideApp(
            hostBridge: FakeHostBridge(
              cachesDir: '${tmpDir.path}/caches',
              supportDir: '${tmpDir.path}/support',
            ),
            seedBundle: seedBundle,
          ),
        ),
      );
      await _settleIo(tester);

      await tester.tap(find.text('About'));
      await tester.pump();

      await tester.ensureVisible(find.text('Daylight'));
      await tester.tap(find.text('Daylight'));
      await tester.pump();
      expect(
        tester
            .widget<CupertinoApp>(find.byType(CupertinoApp))
            .theme!
            .scaffoldBackgroundColor,
        equals(dayHcBg),
      );

      await tester.ensureVisible(find.text('Evening'));
      await tester.tap(find.text('Evening'));
      await tester.pump();
      expect(
        tester
            .widget<CupertinoApp>(find.byType(CupertinoApp))
            .theme!
            .scaffoldBackgroundColor,
        equals(eveHcBg),
      );

      await tester.ensureVisible(find.text('High Contrast Light'));
      await tester.tap(find.text('High Contrast Light'));
      await tester.pump();
      expect(
        tester
            .widget<CupertinoApp>(find.byType(CupertinoApp))
            .theme!
            .scaffoldBackgroundColor,
        equals(dayHcBg),
      );

      await tester.ensureVisible(find.text('High Contrast Dark'));
      await tester.tap(find.text('High Contrast Dark'));
      await tester.pump();
      expect(
        tester
            .widget<CupertinoApp>(find.byType(CupertinoApp))
            .theme!
            .scaffoldBackgroundColor,
        equals(eveHcBg),
      );
    },
  );

  testWidgets(
    'HorizonPacerBar renders 4-stage double-inhale shelf curve for cyclic sighing resets',
    (tester) async {
      final reset = ChairsideSeedBundle.builtIn()
          .resets
          .first; // 3333 + 2083 + 8333 + 2500
      final elapsed = ValueNotifier<int>(0);
      addTearDown(elapsed.dispose);

      Widget buildBar() => CupertinoApp(
        home: Center(
          child: SizedBox(
            width: 320,
            child: HorizonPacerBar(
              reset: reset,
              elapsedMs: elapsed,
              isActive: true,
              reduceMotion: false,
              cadenceLabel: 'HORIZON PACER',
              durationLabel: '02:48',
              trackColor: const Color(0xFFFFFFFF),
              borderColor: const Color(0xFF000000),
              fillColor: const Color(0xFF285549),
              labelColor: const Color(0xFF000000),
            ),
          ),
        ),
      );

      double currentFactor() => tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .widthFactor!;

      await tester.pumpWidget(buildBar());
      expect(currentFactor(), closeTo(0.28, 0.001));

      elapsed.value = reset.hapticPattern.inhaleMs;
      await tester.pump();
      expect(currentFactor(), closeTo(0.74, 0.001));

      // Inside first 22% of top-up sip holds the 0.74 shelf.
      elapsed.value =
          reset.hapticPattern.inhaleMs +
          (reset.hapticPattern.topUpInhaleMs * 0.15).round();
      await tester.pump();
      expect(currentFactor(), closeTo(0.74, 0.001));

      elapsed.value =
          reset.hapticPattern.inhaleMs + reset.hapticPattern.topUpInhaleMs;
      await tester.pump();
      expect(currentFactor(), closeTo(0.95, 0.001));

      elapsed.value =
          reset.hapticPattern.inhaleMs +
          reset.hapticPattern.topUpInhaleMs +
          reset.hapticPattern.exhaleMs;
      await tester.pump();
      expect(currentFactor(), closeTo(0.28, 0.001));
    },
  );

  testWidgets(
    'HorizonPacerBar holds 0.94 top plateau across holdMs on 4-4-8 resets and forwards holdMs',
    (tester) async {
      final reset = ChairsideSeedBundle.builtIn()
          .resets[1]; // waiting-on-scan-results: 4000 / 4000 / 8000
      expect(reset.hapticPattern.holdMs, equals(4000));
      expect(reset.hapticPattern.pauseMs, equals(0));
      final elapsed = ValueNotifier<int>(0);
      addTearDown(elapsed.dispose);

      await tester.pumpWidget(
        CupertinoApp(
          home: Center(
            child: SizedBox(
              width: 320,
              child: HorizonPacerBar(
                reset: reset,
                elapsedMs: elapsed,
                isActive: true,
                reduceMotion: false,
                cadenceLabel: 'HORIZON PACER - 4s IN - 4s HOLD - 8s OUT',
                durationLabel: '02:36',
                trackColor: const Color(0xFFFFFFFF),
                borderColor: const Color(0xFF000000),
                fillColor: const Color(0xFF285549),
                labelColor: const Color(0xFF000000),
              ),
            ),
          ),
        ),
      );

      double currentFactor() => tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .widthFactor!;

      expect(currentFactor(), closeTo(0.28, 0.001));
      elapsed.value = 2000;
      await tester.pump();
      expect(currentFactor(), closeTo(0.61, 0.001));
      elapsed.value = 4000;
      await tester.pump();
      expect(currentFactor(), closeTo(0.94, 0.001));
      elapsed.value = 6000;
      await tester.pump();
      expect(currentFactor(), closeTo(0.94, 0.001));
      elapsed.value = 8000;
      await tester.pump();
      expect(currentFactor(), closeTo(0.94, 0.001));
      elapsed.value = 12000;
      await tester.pump();
      expect(currentFactor(), closeTo(0.61, 0.001));
      elapsed.value = 16000;
      await tester.pump();
      expect(currentFactor(), closeTo(0.28, 0.001));

      const channel = MethodChannel('com.readchairside.app/host');
      Map<Object?, Object?>? sentArgs;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'hapticStart') {
          sentArgs = call.arguments as Map<Object?, Object?>;
          return true;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ok = await const MethodChannelHostBridge().hapticStart(
        pattern: reset.hapticPattern,
      );
      expect(ok, isTrue);
      expect(sentArgs?['holdMs'], equals(4000));
      expect(sentArgs?['pauseMs'], equals(0));
    },
  );

  testWidgets(
    'renders Pacific check timestamp and Today Check Complete card on carryover quiet day',
    (tester) async {
      final tmpCarry = Directory.systemTemp.createTempSync('chairside_carry_');
      addTearDown(() => tmpCarry.deleteSync(recursive: true));

      final carryClient = await _mockEditionClient(
        EditionPayload(
          editionDate: '2027-01-01',
          publishedAt: DateTime.utc(2027, 1, 1, 11, 32),
          summary: 'Carryover check.',
          stories: const [
            ResearchStory(
              id: 'carry-1',
              badge: 'Phase 3 trial',
              headline: 'Carried forward trial headline.',
              whyItMatters: 'Plain summary.',
              evidenceStage: EvidenceStage.phase3Rct,
              takeaways: [],
              howItWorks: 'Randomized trial.',
              whatsMissing: 'Follow-up ongoing.',
              sourceUrl: 'https://www.cancer.gov/',
              sourceCredit: 'NCI',
              glossary: [],
              publishedDate: '2026-12-31',
            ),
          ],
          drops: const [],
          lifelines: const [],
          resets: const [],
          corrections: const [],
        ),
      );
      await tester.pumpWidget(
        ChairsideApp(
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpCarry.path}/caches',
            supportDir: '${tmpCarry.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: carryClient,
        ),
      );
      await _settleIo(tester);

      expect(
        find.text('Edition 2027-01-01 - Checked 3:32 a.m. PT'),
        findsOneWidget,
      );
      expect(
        find.text("TODAY'S CHECK COMPLETE - 2027-01-01, 3:32 a.m. PT"),
        findsOneWidget,
      );

      final tmpActive = Directory.systemTemp.createTempSync(
        'chairside_active_',
      );
      addTearDown(() => tmpActive.deleteSync(recursive: true));
      final activeClient = await _mockEditionClient(
        EditionPayload(
          editionDate: '2027-01-01',
          publishedAt: DateTime.utc(2027, 1, 1, 11, 35),
          summary: 'Fresh day.',
          stories: const [
            ResearchStory(
              id: 'fresh-1',
              badge: 'Phase 3 trial',
              headline: 'Fresh same-day trial headline.',
              whyItMatters: 'Plain summary.',
              evidenceStage: EvidenceStage.phase3Rct,
              takeaways: [],
              howItWorks: 'Randomized trial.',
              whatsMissing: 'Follow-up ongoing.',
              sourceUrl: 'https://www.cancer.gov/',
              sourceCredit: 'NCI',
              glossary: [],
              publishedDate: '2027-01-01',
            ),
          ],
          drops: const [],
          lifelines: const [],
          resets: const [],
          corrections: const [],
        ),
      );
      await tester.pumpWidget(
        ChairsideApp(
          key: const ValueKey('active-edition-test'),
          hostBridge: FakeHostBridge(
            cachesDir: '${tmpActive.path}/caches',
            supportDir: '${tmpActive.path}/support',
          ),
          seedBundle: ChairsideSeedBundle.builtIn(),
          editionClient: activeClient,
        ),
      );
      await _settleIo(tester);

      expect(
        find.text('Edition 2027-01-01 - Checked 3:35 a.m. PT'),
        findsOneWidget,
      );
      expect(
        find.text("TODAY'S CHECK COMPLETE - 2027-01-01, 3:35 a.m. PT"),
        findsNothing,
      );
    },
  );
}

final class _DelayedStorageHostBridge implements HostBridge {
  _DelayedStorageHostBridge({
    required this.storageFuture,
    bool openUrlResult = true,
  }) : _delegate = FakeHostBridge(openUrlResult: openUrlResult);

  final Future<Map<String, String>> storageFuture;
  final FakeHostBridge _delegate;

  @override
  Future<Map<String, String>> storagePaths() => storageFuture;

  @override
  Future<bool> audioPlay({required String path, required String title}) =>
      _delegate.audioPlay(path: path, title: title);

  @override
  Future<void> audioPause() => _delegate.audioPause();

  @override
  Future<void> audioStop() => _delegate.audioStop();

  @override
  Future<bool> ttsSpeak(String text) => _delegate.ttsSpeak(text);

  @override
  Future<void> ttsPause() => _delegate.ttsPause();

  @override
  Future<void> ttsStop() => _delegate.ttsStop();

  @override
  Future<bool> hapticStart({required HapticPattern pattern}) =>
      _delegate.hapticStart(pattern: pattern);

  @override
  Future<void> hapticStop() => _delegate.hapticStop();

  @override
  Future<bool> openUrl(String url) => _delegate.openUrl(url);

  @override
  Future<void> share(String text) => _delegate.share(text);

  @override
  Future<bool> sharePdf({required Uint8List bytes, required String filename}) =>
      _delegate.sharePdf(bytes: bytes, filename: filename);

  @override
  Future<void> printHtml(String html) => _delegate.printHtml(html);

  @override
  void setOnAudioFinished(void Function()? callback) =>
      _delegate.setOnAudioFinished(callback);
}
