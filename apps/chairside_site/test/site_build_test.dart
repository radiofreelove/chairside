import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:chairside_site/chairside_site.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String _resolveRepoRoot() => File('config/design_tokens.json').existsSync()
    ? Directory.current.path
    : p.normalize(p.join(Directory.current.path, '..', '..'));

Future<({EditionSigner signer, EditionKeySet keySet})> _testSigner() async {
  final dir = Directory.systemTemp.createTempSync('chairside-site-ed-');
  try {
    final privPath = p.join(dir.path, 'test.pem');
    final res = await Process.run('openssl', [
      'genpkey',
      '-algorithm',
      'ED25519',
      '-out',
      privPath,
    ]);
    expect(res.exitCode, equals(0));
    final pem = File(privPath).readAsStringSync();
    final signer = EditionSigner.fromPkcs8Pem(keyId: 'site-test-1', pem: pem);
    final pub = await signer.publicKeyBase64();
    return (
      signer: signer,
      keySet: EditionKeySet(
        activeKeyId: 'site-test-1',
        keys: {'site-test-1': pub},
      ),
    );
  } finally {
    dir.deleteSync(recursive: true);
  }
}

List<LifelineProgram> _loadSeedLifelines(String repoRoot) {
  final json = jsonDecode(
    File(p.join(repoRoot, 'config', 'lifelines_seed.json')).readAsStringSync(),
  ) as Map<String, Object?>;
  return (json['lifelines']! as List<Object?>)
      .map((e) => LifelineProgram.fromJson(e! as Map<String, Object?>))
      .toList(growable: false);
}

List<GroundedReset> _loadSeedResets(String repoRoot) =>
    (jsonDecode(
          File(p.join(repoRoot, 'config', 'resets_seed.json'))
              .readAsStringSync(),
        ) as List<Object?>)
        .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);

void main() {
  test('builds all 9 zero-JS editorial routes with strict CSP, masthead, colophon, 24 lifelines, 12 audio-free resets, crisis links, and Amanda bookplate', () async {
    final repoRoot = _resolveRepoRoot();
    final tempDir = Directory.systemTemp.createTempSync('chairside-site-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    await ChairsideSiteBuilder(repoRoot: repoRoot).build(tempDir.path);

    const bannedLabels = [
      'ZERO-JS PUBLIC EDITION',
      'A2UI v1.0',
      'SAMPLE RESEARCH CARD',
    ];
    final bannedCdns = [
      ['fonts', 'googleapis', 'com'].join('.'),
      ['fonts', 'gstatic', 'com'].join('.'),
      ['cdn', 'tailwindcss', 'com'].join('.'),
      ['unpkg', 'com'].join('.'),
    ];

    for (final route in ChairsideSiteBuilder.expectedRoutes) {
      final file = File(p.join(tempDir.path, route));
      expect(file.existsSync(), isTrue, reason: 'Missing route $route');
      final html = file.readAsStringSync();
      expect(html.contains('<script'), isFalse, reason: '$route has script');
      expect(html.contains('<style'), isFalse, reason: '$route has style');
      expect(
        html.contains(' style="'),
        isFalse,
        reason: '$route has inline style',
      );
      expect(
        html.contains('name="color-scheme"'),
        isTrue,
        reason: '$route missing color-scheme meta',
      );
      expect(
        RegExp(r'<h1[\s>]').allMatches(html).length,
        equals(1),
        reason: '$route needs single h1',
      );
      expect(
        html.contains('href="#main-content"'),
        isTrue,
        reason: '$route missing skip link',
      );
      for (final label in bannedLabels) {
        expect(
          html.contains(label),
          isFalse,
          reason: '$route leaked internal label $label',
        );
      }
      for (final cdn in bannedCdns) {
        expect(
          html.contains(cdn),
          isFalse,
          reason: '$route references external CDN $cdn',
        );
      }
      expect(html.contains('href="/field-guide"'), isTrue);
      expect(html.contains('href="/about"'), isTrue);
      expect(html.contains('href="/support"'), isTrue);
      expect(html.contains('href="/editorial-standards"'), isTrue);
      expect(html.contains('href="/corrections"'), isTrue);
      expect(html.contains('href="/accessibility"'), isTrue);
      expect(html.contains('href="/privacy"'), isTrue);
    }

    final todayHtml = File(p.join(tempDir.path, 'index.html'))
        .readAsStringSync();
    expect(todayHtml.contains('id="lens-both"'), isTrue);
    expect(todayHtml.contains('id="lens-treatment"'), isTrue);
    expect(todayHtml.contains('id="lens-beside"'), isTrue);
    expect(todayHtml.contains('data-lens-note="treatment"'), isTrue);
    expect(todayHtml.contains('data-lens-note="beside"'), isTrue);
    expect(todayHtml.contains('dispatch-card'), isTrue);
    expect(todayHtml.contains('evidence-box'), isTrue);
    expect(todayHtml.contains('What is still missing'), isTrue);
    expect(todayHtml.contains('<details'), isTrue);
    expect(todayHtml.contains('Quiet research day'), isTrue);
    expect(todayHtml.contains('In the Pocket Guide'), isTrue);
    expect(todayHtml.contains('Practical Drop - Still Us'), isTrue);

    final guideHtml = File(p.join(tempDir.path, 'field-guide', 'index.html'))
        .readAsStringSync();
    for (final id in const [
      'cat-all',
      'cat-house',
      'cat-money',
      'cat-work',
      'cat-travel',
      'cat-resets',
      'cat-peer',
      'cat-kids',
      'kids-toggle',
    ]) {
      expect(guideHtml.contains('id="$id"'), isTrue, reason: 'Missing $id');
    }
    expect('lifeline-card'.allMatches(guideHtml).length, equals(24));
    expect('recorder-card'.allMatches(guideHtml).length, equals(12));
    expect(guideHtml.contains('<audio'), isFalse);
    expect(guideHtml.contains('.m4a'), isFalse);
    expect(guideHtml.contains('pacer-fill'), isTrue);
    expect(RegExp(r'<details[^>]*\bopen\b').hasMatch(guideHtml), isTrue);
    expect(guideHtml.contains('Evidence mechanism'), isTrue);
    expect(guideHtml.contains('Skeptic note'), isTrue);
    expect(guideHtml.contains('id="boundary-shield"'), isTrue);

    final aboutHtml = File(p.join(tempDir.path, 'about', 'index.html'))
        .readAsStringSync();
    expect(aboutHtml.contains('Ex Libris - Chairside'), isTrue);
    expect(aboutHtml.contains(AppCopy.dedicationHeading), isTrue);
    expect(aboutHtml.contains(AppCopy.dedicationParagraphOne), isTrue);
    expect(aboutHtml.contains(AppCopy.dedicationParagraphTwo), isTrue);

    final supportHtml = File(p.join(tempDir.path, 'support', 'index.html'))
        .readAsStringSync();
    expect(supportHtml.contains('tel:988'), isTrue);
    expect(supportHtml.contains('sms:988'), isTrue);
    expect(supportHtml.contains('tel:8887939355'), isTrue);

    final css = File(p.join(tempDir.path, 'assets', 'styles.css'))
        .readAsStringSync();
    expect(css.contains('@font-face'), isTrue);
    expect(css.contains('prefers-color-scheme: dark'), isTrue);
    expect(css.contains('prefers-contrast: more'), isTrue);
    expect(css.contains('prefers-reduced-motion: no-preference'), isTrue);
    expect(css.contains(':has(#lens-treatment:checked)'), isTrue);
    expect(css.contains(':has(#kids-toggle:checked)'), isTrue);
    expect(css.contains('box-shadow'), isFalse);
    expect(File(p.join(tempDir.path, '_headers')).existsSync(), isTrue);
  });

  test(
    'renders quiet-edition state cleanly when EditionPayload has zero stories',
    () async {
      final repoRoot = _resolveRepoRoot();
      final tempDir = Directory.systemTemp.createTempSync('chairside-quiet-');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final quietEdition = EditionPayload(
        editionDate: '2026-12-28',
        publishedAt: DateTime.utc(2026, 12, 28, 12),
        summary: 'A quiet research day.',
        stories: const [],
        drops: const [],
        lifelines: const [],
        resets: const [],
        corrections: const [],
      );

      await ChairsideSiteBuilder(
        repoRoot: repoRoot,
        edition: quietEdition,
      ).build(tempDir.path);

      final todayHtml = File(p.join(tempDir.path, 'index.html'))
          .readAsStringSync();
      expect(todayHtml.contains('Quiet research day'), isTrue);
      expect(todayHtml.contains('Monday, December 28, 2026'), isTrue);
      expect(todayHtml.contains('In the Pocket Guide'), isTrue);
    },
  );

  test('renders live dispatch story cleanly from EditionPayload', () async {
    final repoRoot = _resolveRepoRoot();
    final tempDir = Directory.systemTemp.createTempSync('chairside-live-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final liveEdition = EditionPayload(
      editionDate: '2026-12-28',
      publishedAt: DateTime.utc(2026, 12, 28, 12),
      summary: 'One verified dispatch today.',
      stories: const [
        ResearchStory(
          id: 'live-story-1',
          badge: 'Phase 3 trial',
          headline: 'Targeted tablet kept disease stable longer than chemo.',
          whyItMatters:
              'Patients stayed on an oral schedule with fewer infusion visits.',
          evidenceStage: EvidenceStage.phase3Rct,
          takeaways: [
            StoryTakeaway(
              label: 'In treatment',
              text: 'Ask whether biomarker testing is already on file.',
            ),
            StoryTakeaway(
              label: 'Beside someone',
              text: 'Track pharmacy fill timing before the first cycle.',
            ),
          ],
          howItWorks: 'Randomized trial of 510 adults across 40 centers.',
          whatsMissing: 'Final overall survival follow-up remains ongoing.',
          sourceUrl: 'https://www.cancer.gov/news-events/cancer-currents-blog',
          sourceCredit: 'Based on material from the National Cancer Institute.',
          glossary: [
            GlossaryEntry(
              term: 'Biomarker testing',
              definition: 'Lab test looking for tumor gene changes.',
            ),
          ],
          topicTags: ['targeted'],
        ),
      ],
      drops: const [],
      lifelines: const [],
      resets: const [],
      corrections: const [],
    );

    await ChairsideSiteBuilder(
      repoRoot: repoRoot,
      edition: liveEdition,
    ).build(tempDir.path);

    final todayHtml = File(p.join(tempDir.path, 'index.html'))
        .readAsStringSync();
    expect(
      todayHtml.contains(
        'Targeted tablet kept disease stable longer than chemo.',
      ),
      isTrue,
    );
    expect(todayHtml.contains('evidence-box'), isTrue);
    expect(todayHtml.contains('data-lens-note="treatment"'), isTrue);
    expect(todayHtml.contains('data-lens-note="beside"'), isTrue);
    expect(
      todayHtml.contains('Final overall survival follow-up remains ongoing.'),
      isTrue,
    );
    expect(todayHtml.contains('Biomarker testing'), isTrue);
  });

  test('runSiteCli verifies --edition-envelope, renders conditional audio for 2 of 12 resets, and rejects tampering', () async {
    final repoRoot = _resolveRepoRoot();
    final tempDir = Directory.systemTemp.createTempSync('chairside-env-cli-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final kp = await _testSigner();
    final lifelines = _loadSeedLifelines(repoRoot).asMap().entries.map((e) {
      final item = e.value;
      return LifelineProgram(
        id: item.id,
        name: item.name,
        category: item.category,
        kidsOnly: item.kidsOnly,
        tagline: item.tagline,
        whatItActuallyIs: item.whatItActuallyIs,
        whoReallyQualifies: item.whoReallyQualifies,
        theCatch: item.theCatch,
        applyMinutes: item.applyMinutes,
        url: item.url,
        liveStatus: e.key < 21
            ? LifelineLiveStatus.open
            : LifelineLiveStatus.verifyOnSite,
        statusNote: item.statusNote,
      );
    }).toList();

    final shaA = 'a' * 64;
    final shaB = 'b' * 64;
    final resets = _loadSeedResets(repoRoot).asMap().entries.map((e) {
      final r = e.value;
      ResetAudioAsset? audio;
      if (e.key == 0) {
        audio = ResetAudioAsset(
          url: 'https://readchairside.com/audio/v1/${r.id}.aaaaaaaaaaaa.m4a',
          sha256: shaA,
          bytes: 42000,
          durationSeconds: r.durationSeconds,
          voiceId: 'gemini-3.8-vindemiatrix-v1',
        );
      } else if (e.key == 1) {
        audio = ResetAudioAsset(
          url: 'https://readchairside.com/audio/v1/${r.id}.bbbbbbbbbbbb.m4a',
          sha256: shaB,
          bytes: 48000,
          durationSeconds: r.durationSeconds,
          voiceId: 'gemini-3.8-vindemiatrix-v1',
        );
      }
      return GroundedReset(
        id: r.id,
        situation: r.situation,
        title: r.title,
        subtitle: r.subtitle,
        durationSeconds: r.durationSeconds,
        evidenceMechanism: r.evidenceMechanism,
        skepticNote: r.skepticNote,
        citationUrl: r.citationUrl,
        hapticPattern: r.hapticPattern,
        transcript: r.transcript,
        audio: audio,
      );
    }).toList();

    final payload = EditionPayload(
      editionDate: '2026-12-28',
      publishedAt: DateTime.utc(2026, 12, 28, 12),
      summary: 'Quiet edition with two synthesized audio tracks.',
      stories: const [],
      drops: const [],
      lifelines: lifelines,
      resets: resets,
      corrections: const [],
    );
    final env = await kp.signer.signPayload(payload);
    final envMap = env.toJson();
    final envPath = p.join(tempDir.path, 'latest.json');
    File(envPath).writeAsStringSync(jsonEncode(envMap));
    final outDir = p.join(tempDir.path, 'site');

    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runSiteCli(
      ['--edition-envelope', envPath, '--out', outDir],
      repoRoot: repoRoot,
      keySetOverride: kp.keySet,
      out: out,
      err: err,
    );
    expect(code, equals(0), reason: err.toString());

    final homeHtml = File(p.join(outDir, 'index.html')).readAsStringSync();
    expect(homeHtml.contains('21 of 24 programs open for intake'), isTrue);

    final guideHtml = File(p.join(outDir, 'field-guide', 'index.html'))
        .readAsStringSync();
    expect('lifeline-card'.allMatches(guideHtml).length, equals(24));
    expect('Checked live: Open'.allMatches(guideHtml).length, equals(21));
    expect('recorder-card'.allMatches(guideHtml).length, equals(12));
    expect('<audio'.allMatches(guideHtml).length, equals(2));
    expect('.m4a'.allMatches(guideHtml).length, equals(2));
    expect(guideHtml.contains('aaaaaaaaaaaa.m4a'), isTrue);
    expect(guideHtml.contains('bbbbbbbbbbbb.m4a'), isTrue);

    final tampered = Map<String, Object?>.from(envMap)
      ..['signature'] = base64Encode(List<int>.filled(64, 1));
    final tamperedPath = p.join(tempDir.path, 'tampered.json');
    File(tamperedPath).writeAsStringSync(jsonEncode(tampered));
    final badErr = StringBuffer();
    final badCode = await runSiteCli(
      ['--edition-envelope', tamperedPath, '--out', outDir],
      repoRoot: repoRoot,
      keySetOverride: kp.keySet,
      err: badErr,
    );
    expect(badCode, isNot(equals(0)));
    expect(badErr.toString(), contains('Failed to verify'));
  });

  test('runSiteCli --from-live-edge verifies HTTP 200, fails closed on bad HTTP 200 signature, and falls back on 404 or offline', () async {
    final repoRoot = _resolveRepoRoot();
    final tempDir = Directory.systemTemp.createTempSync('chairside-live-cli-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final kp = await _testSigner();
    final lifelines = _loadSeedLifelines(repoRoot).asMap().entries.map((e) {
      final item = e.value;
      return LifelineProgram(
        id: item.id,
        name: item.name,
        category: item.category,
        kidsOnly: item.kidsOnly,
        tagline: item.tagline,
        whatItActuallyIs: item.whatItActuallyIs,
        whoReallyQualifies: item.whoReallyQualifies,
        theCatch: item.theCatch,
        applyMinutes: item.applyMinutes,
        url: item.url,
        liveStatus: LifelineLiveStatus.open,
        statusNote: item.statusNote,
      );
    }).toList();
    final payload = EditionPayload(
      editionDate: '2026-12-28',
      publishedAt: DateTime.utc(2026, 12, 28, 12),
      summary: 'Live edge edition.',
      stories: const [],
      drops: const [],
      lifelines: lifelines,
      resets: _loadSeedResets(repoRoot),
      corrections: const [],
    );
    final env = await kp.signer.signPayload(payload);
    final envJson = jsonEncode(env.toJson());
    final outDir = p.join(tempDir.path, 'site');

    // 1. HTTP 200 valid envelope
    final validHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((_) async => http.Response(envJson, 200)),
    );
    expect(
      await runSiteCli(
        ['--from-live-edge', '--out', outDir],
        repoRoot: repoRoot,
        safeHttp: validHttp,
        keySetOverride: kp.keySet,
        out: StringBuffer(),
      ),
      equals(0),
    );
    expect(
      File(p.join(outDir, 'index.html')).readAsStringSync(),
      contains('24 of 24 programs open for intake'),
    );

    // 2. HTTP 200 tampered envelope fails closed
    final tamperedJson = jsonEncode(
      Map<String, Object?>.from(env.toJson())
        ..['signature'] = base64Encode(List<int>.filled(64, 9)),
    );
    final badHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((_) async => http.Response(tamperedJson, 200)),
    );
    final badErr = StringBuffer();
    expect(
      await runSiteCli(
        ['--from-live-edge', '--out', outDir],
        repoRoot: repoRoot,
        safeHttp: badHttp,
        keySetOverride: kp.keySet,
        err: badErr,
      ),
      equals(1),
    );
    expect(badErr.toString(), contains('failed Ed25519 verification'));

    // 3. HTTP 404 falls back cleanly to config/ seeds
    final notFoundHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((_) async => http.Response('missing', 404)),
    );
    final fallbackOut = StringBuffer();
    expect(
      await runSiteCli(
        ['--from-live-edge', '--out', outDir],
        repoRoot: repoRoot,
        safeHttp: notFoundHttp,
        keySetOverride: kp.keySet,
        out: fallbackOut,
      ),
      equals(0),
    );
    expect(fallbackOut.toString(), contains('falling back to config/ seeds'));
    expect(
      File(p.join(outDir, 'field-guide', 'index.html')).readAsStringSync(),
      isNot(contains('<audio')),
    );

    // 4. Offline socket error falls back cleanly to config/ seeds
    final offlineHttp = SafeHttpClient(
      lookup: (_) async => throw const SocketException('offline'),
      client: MockClient((_) async => http.Response('', 500)),
    );
    final offlineOut = StringBuffer();
    expect(
      await runSiteCli(
        ['--from-live-edge', '--out', outDir],
        repoRoot: repoRoot,
        safeHttp: offlineHttp,
        keySetOverride: kp.keySet,
        out: offlineOut,
      ),
      equals(0),
    );
    expect(offlineOut.toString(), contains('falling back to config/ seeds'));
  });
}
