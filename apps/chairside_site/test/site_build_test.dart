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
    expect(todayHtml.contains('id="lens-both"'), isFalse);
    expect(todayHtml.contains('id="lens-treatment"'), isFalse);
    expect(todayHtml.contains('id="lens-beside"'), isFalse);
    expect(todayHtml.contains('<fieldset'), isFalse);
    expect(
      todayHtml.contains('Structured walking during adjuvant chemotherapy'),
      isFalse,
    );
    expect(
      todayHtml.contains('No active research dispatches in the current window'),
      isTrue,
    );
    expect(todayHtml.contains('Quiet research day'), isFalse);
    expect(todayHtml.contains('Quiet Edition State'), isFalse);
    expect(todayHtml.contains('In the Pocket Guide'), isTrue);
    expect(todayHtml.contains('Practical Drop - Still Us'), isTrue);

    final cssLinkMatch = RegExp(r'href="(/assets/styles\.[0-9a-f]{12}\.css)"')
        .firstMatch(todayHtml);
    expect(cssLinkMatch, isNotNull, reason: 'Expected hashed stylesheet link');
    final cssRel = cssLinkMatch!.group(1)!.substring(1);
    expect(File(p.join(tempDir.path, cssRel)).existsSync(), isTrue);
    expect(File(p.join(tempDir.path, 'favicon.svg')).existsSync(), isTrue);
    expect(
      File(p.join(tempDir.path, '.well-known', 'security.txt')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(tempDir.path, 'a2ui', 'v1', 'catalog.json')).existsSync(),
      isTrue,
    );

    final guideHtml = File(p.join(tempDir.path, 'field-guide', 'index.html'))
        .readAsStringSync();
    expect(guideHtml.contains('aria-label="Field Guide sections"'), isTrue);
    expect(guideHtml.contains('href="#lifelines-heading"'), isTrue);
    expect(guideHtml.contains('Practical Lifelines (24)'), isTrue);
    expect(guideHtml.contains('href="#resets-heading"'), isTrue);
    expect(guideHtml.contains('Grounded Resets (12)'), isTrue);
    expect(guideHtml.contains('href="#boundary-heading"'), isTrue);
    expect(guideHtml.contains('Boundary Shield ('), isTrue);
    for (final id in const [
      'cat-all',
      'cat-house',
      'cat-money',
      'cat-work',
      'cat-travel',
      'cat-resets',
      'cat-peer',
      'cat-kids',
      'pause-all-pacers',
    ]) {
      expect(guideHtml.contains('id="$id"'), isTrue, reason: 'Missing $id');
    }
    expect(guideHtml.contains('id="kids-toggle"'), isFalse);
    expect('lifeline-card'.allMatches(guideHtml).length, equals(24));
    expect(guideHtml.contains('All programs (24)'), isTrue);
    expect(guideHtml.contains('Kids at home (3)'), isTrue);
    expect(
      guideHtml.contains('24 vetted US programs across all categories.'),
      isTrue,
    );
    expect(guideHtml.contains('Pause all breathing bars'), isTrue);
    expect(guideHtml.contains('Resume all breathing bars'), isTrue);
    expect(guideHtml.contains('Pause breathing bar'), isTrue);
    expect(guideHtml.contains('Resume breathing bar'), isTrue);
    expect(
      guideHtml.contains('aria-label="Pause or resume breathing bar for '),
      isTrue,
    );
    expect(
      RegExp(r'View DOI citation<span class="sr-only"> for [^<]+</span>')
          .allMatches(guideHtml)
          .length,
      equals(12),
    );
    expect(guideHtml.contains('Check fund on site'), isTrue);
    expect(guideHtml.contains('Checked live: Open'), isFalse);
    expect(guideHtml.contains('4s in, 4s hold, 8s out'), isTrue);
    expect(guideHtml.contains('3s+1s in, 8s out, 2s rest'), isTrue);
    final guideLabels = RegExp(r'Breathing guide:[^<]+')
        .allMatches(guideHtml)
        .map((m) => m.group(0)!)
        .toList();
    expect(guideLabels.length, equals(12));
    for (final label in guideLabels) {
      expect(label.contains('.'), isFalse, reason: 'Decimal in $label');
    }
    expect('recorder-card'.allMatches(guideHtml).length, equals(12));
    expect(guideHtml.contains('<audio'), isFalse);
    expect(guideHtml.contains('.m4a'), isFalse);
    expect(guideHtml.contains('pacer-fill'), isTrue);
    expect(guideHtml.contains('pacer-ticks'), isTrue);
    expect(guideHtml.contains('Breathing guide:'), isTrue);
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
    expect(supportHtml.contains('Confidential - Free - 24/7'), isFalse);
    expect(supportHtml.contains('Call 911 immediately'), isTrue);
    expect(
      supportHtml.contains('Monday through Thursday 9 a.m. to 7 p.m. ET'),
      isTrue,
    );
    expect(supportHtml.contains('tel:988'), isTrue);
    expect(supportHtml.contains('sms:988'), isTrue);
    expect(supportHtml.contains('tel:8887939355'), isTrue);

    final privacyHtml = File(p.join(tempDir.path, 'privacy', 'index.html'))
        .readAsStringSync();
    expect(privacyHtml.contains('55 days'), isTrue);
    expect(privacyHtml.contains('7-day minimum'), isTrue);

    final standardsHtml = File(
      p.join(tempDir.path, 'editorial-standards', 'index.html'),
    ).readAsStringSync();
    expect(standardsHtml.contains('17 primary oncology'), isTrue);
    expect(standardsHtml.contains('20 primary oncology'), isFalse);

    for (final route in ChairsideSiteBuilder.expectedRoutes) {
      final html = File(p.join(tempDir.path, route)).readAsStringSync();
      expect(
        RegExp(r'<main[^>]*id="main-content"[^>]*tabindex="-1"').hasMatch(html),
        isTrue,
        reason: '$route missing tabindex="-1" on main#main-content',
      );
      for (final match in RegExp(
        r'<(section|aside)\b([^>]*)>',
      ).allMatches(html)) {
        final attrs = match.group(2)!;
        expect(
          attrs.contains('aria-label=') || attrs.contains('aria-labelledby='),
          isTrue,
          reason: '$route has unlabeled <${match.group(1)} $attrs>',
        );
      }
      var prevLevel = 0;
      for (final hm in RegExp(r'<h([1-6])\b').allMatches(html)) {
        final level = int.parse(hm.group(1)!);
        expect(
          level <= prevLevel + 1,
          isTrue,
          reason: '$route skips heading level from h$prevLevel to h$level',
        );
        prevLevel = level;
      }
      for (final rawToken in const [
        'store=false',
        'retract-story',
        'correct-story',
        'retire-lifeline',
      ]) {
        expect(
          html.contains(rawToken),
          isFalse,
          reason: '$route leaks raw wire token $rawToken',
        );
      }
    }

    final css = File(p.join(tempDir.path, cssRel)).readAsStringSync();
    expect(css.contains('@font-face'), isTrue);
    expect(css.contains('prefers-color-scheme: dark'), isTrue);
    expect(css.contains('prefers-contrast: more'), isTrue);
    expect(css.contains('prefers-reduced-motion: no-preference'), isTrue);
    expect(css.contains(':has(#lens-treatment:checked)'), isTrue);
    expect(css.contains(':has(#kids-toggle:checked)'), isFalse);
    expect(css.contains(':has(#cat-all:focus-visible)'), isTrue);
    expect(css.contains('position: sticky'), isFalse);
    expect(css.contains('scroll-margin-top: 2rem'), isTrue);
    expect(css.contains('.recorder-audio:focus-visible'), isTrue);
    expect(css.contains('#pause-all-pacers:checked'), isTrue);
    expect(css.contains('.pause-text-off'), isTrue);
    expect(css.contains('.pause-text-on'), isTrue);
    expect(css.contains('pointer-events: none;'), isTrue);
    expect(css.contains('scaleX(0.74)'), isTrue);
    expect(css.contains('scaleX(0.95)'), isTrue);
    expect(css.contains('@media (max-width: 639px)'), isTrue);
    expect(
      css.contains('grid-template-columns: repeat(2, minmax(0, 1fr));'),
      isTrue,
    );
    expect(css.contains('@media (min-width: 480px)'), isTrue);
    expect(css.contains('outline: 3px solid CanvasText'), isTrue);
    expect(
      css.contains(
        '#lens-treatment:checked ~ .lens-bar label[for="lens-treatment"]',
      ),
      isTrue,
    );
    expect(css.contains('#reset-parked-car-before-clinic .pacer-fill'), isTrue);
    expect(css.contains('.pacer-ticks'), isTrue);
    expect(css.contains('min-width: 0;'), isTrue);
    expect(css.contains('overflow-wrap: anywhere;'), isTrue);
    expect(css.contains('box-shadow'), isFalse);
    expect(RegExp(r'\bp,\s*\nli,').hasMatch(css), isTrue);
    final lastBasePauseLabelIdx = css.lastIndexOf('\n.pacer-pause-label {');
    final inlineFlexPauseLabelIdx = css.lastIndexOf(
      '\n.pacer-pause-label {\n  display: inline-flex;',
    );
    final reducedMotionIdx = css.indexOf(
      '@media (prefers-reduced-motion: reduce)',
    );
    expect(lastBasePauseLabelIdx, greaterThanOrEqualTo(0));
    expect(inlineFlexPauseLabelIdx, equals(lastBasePauseLabelIdx));
    expect(reducedMotionIdx, greaterThan(lastBasePauseLabelIdx));
    expect(
      RegExp(
        r'@media \(prefers-reduced-motion: reduce\)\s*\{\s*'
        r'\.pacer-fill\s*\{\s*animation:\s*none;\s*transform:\s*scaleX\(0\.5\);\s*\}\s*'
        r'#pause-all-pacers,\s*\.pacer-pause-input,\s*\.pacer-pause-label,\s*\.master-pause-pill\s*\{\s*'
        r'display:\s*none;\s*\}\s*\}',
      ).hasMatch(css),
      isTrue,
    );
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
        // 04:00 UTC on Dec 28 is Sunday Dec 27 at 20:00 PST.
        publishedAt: DateTime.utc(2026, 12, 28, 4),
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
      expect(
        todayHtml.contains(
          'No active research dispatches in the current window',
        ),
        isTrue,
      );
      expect(todayHtml.contains('Quiet research day'), isFalse);
      expect(todayHtml.contains('id="lens-both"'), isFalse);
      expect(todayHtml.contains('Sunday, December 27, 2026'), isTrue);
      expect(todayHtml.contains('In the Pocket Guide'), isTrue);
    },
  );

  test('renders live dispatch story, hides Quiet panel when stories exist, and replaces retracted body', () async {
    final repoRoot = _resolveRepoRoot();
    final tempDir = Directory.systemTemp.createTempSync('chairside-live-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final liveEdition = EditionPayload(
      editionDate: '2026-12-28',
      publishedAt: DateTime.utc(2026, 12, 28, 18),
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
          publishedDate: '2026-12-26',
        ),
        ResearchStory(
          id: 'retracted-story-2',
          badge: 'Phase 3 trial',
          headline: 'Retracted study headline',
          whyItMatters: 'HIDDEN_RETRACTED_BODY',
          evidenceStage: EvidenceStage.phase3Rct,
          takeaways: [StoryTakeaway(label: 'Hidden', text: 'HIDDEN_TAKEAWAY')],
          howItWorks: 'HIDDEN_METHOD',
          whatsMissing: 'HIDDEN_MISSING',
          sourceUrl: 'https://www.cancer.gov/',
          sourceCredit: 'NCI',
          glossary: [],
          retracted: true,
          correctionNote: 'Retracted pending source correction.',
        ),
      ],
      drops: const [
        PracticalDrop(
          id: 'drop-1',
          badge: 'Work',
          headline: 'FMLA intermittent leave guide',
          body: 'Updated federal leave sheet.',
          skepticNote: 'Employer size limits apply.',
          sourceUrl: 'https://triagecancer.org/',
        ),
      ],
      lifelines: const [],
      resets: const [],
      corrections: const [
        CorrectionEntry(
          id: 'corr-1',
          targetId: 'retracted-story-2',
          targetTitle: 'Retracted study headline',
          actionKind: 'retract-story',
          publicNote: 'Retracted pending source correction.',
          createdAt: '2026-12-28T12:00:00Z',
        ),
      ],
    );

    await ChairsideSiteBuilder(
      repoRoot: repoRoot,
      edition: liveEdition,
    ).build(tempDir.path);

    final todayHtml = File(p.join(tempDir.path, 'index.html'))
        .readAsStringSync();
    expect(todayHtml.contains('id="lens-both"'), isTrue);
    expect(todayHtml.contains('id="lens-treatment"'), isTrue);
    expect(todayHtml.contains('id="lens-beside"'), isTrue);
    expect(todayHtml.contains('<fieldset'), isTrue);
    expect(todayHtml.contains('<legend'), isTrue);
    expect(
      todayHtml.contains(
        'Targeted tablet kept disease stable longer than chemo.',
      ),
      isTrue,
    );
    expect(todayHtml.contains('26 DEC 2026'), isTrue);
    expect(todayHtml.contains('Quiet research day'), isFalse);
    expect(todayHtml.contains('evidence-box'), isTrue);
    expect(todayHtml.contains('data-lens-note="treatment"'), isTrue);
    expect(todayHtml.contains('data-lens-note="beside"'), isTrue);
    expect(
      todayHtml.contains('Final overall survival follow-up remains ongoing.'),
      isTrue,
    );
    expect(todayHtml.contains('Biomarker testing'), isTrue);
    expect(todayHtml.contains('Retraction notice'), isTrue);
    expect(todayHtml.contains('HIDDEN_RETRACTED_BODY'), isFalse);
    expect(todayHtml.contains('HIDDEN_TAKEAWAY'), isFalse);
    expect(todayHtml.contains('FMLA intermittent leave guide'), isTrue);

    final corrHtml = File(p.join(tempDir.path, 'corrections', 'index.html'))
        .readAsStringSync();
    expect(
      corrHtml.contains('Retracted study headline (retracted-story-2)'),
      isTrue,
    );
    expect(corrHtml.contains('28 DEC 2026 - Retraction'), isTrue);
    expect(corrHtml.contains('retract-story'), isFalse);
  });

  test('runSiteCli requires explicit mode, verifies --edition-envelope, renders conditional audio for 2 of 12 resets, and rejects tampering', () async {
    final repoRoot = _resolveRepoRoot();
    final tempDir = Directory.systemTemp.createTempSync('chairside-env-cli-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final noModeErr = StringBuffer();
    expect(
      await runSiteCli(const [], repoRoot: repoRoot, err: noModeErr),
      equals(64),
    );
    expect(noModeErr.toString(), contains('--offline-seed'));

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
    expect(homeHtml.contains('21 of 24 programs active on last check'), isTrue);

    final guideHtml = File(p.join(outDir, 'field-guide', 'index.html'))
        .readAsStringSync();
    expect('lifeline-card'.allMatches(guideHtml).length, equals(24));
    expect('Site checked: Active'.allMatches(guideHtml).length, equals(21));
    expect('Check fund on site'.allMatches(guideHtml).length, equals(3));
    expect('recorder-card'.allMatches(guideHtml).length, equals(12));
    expect('<audio'.allMatches(guideHtml).length, equals(2));
    expect('.m4a'.allMatches(guideHtml).length, equals(2));
    expect(guideHtml.contains('aaaaaaaaaaaa.m4a'), isTrue);
    expect(guideHtml.contains('bbbbbbbbbbbb.m4a'), isTrue);
    expect(
      RegExp(r'<details class="disclosure-box" open>')
          .allMatches(guideHtml)
          .length,
      equals(10),
    );
    expect(
      RegExp(r'<details class="disclosure-box">').allMatches(guideHtml).length,
      equals(2),
    );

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

  test('runSiteCli --from-live-edge verifies HTTP 200 and fails closed on bad signature, 404, or offline error', () async {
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
      contains('24 of 24 programs active on last check'),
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

    // 3. HTTP 404 fails closed
    final notFoundHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((_) async => http.Response('missing', 404)),
    );
    final nfErr = StringBuffer();
    expect(
      await runSiteCli(
        ['--from-live-edge', '--out', outDir],
        repoRoot: repoRoot,
        safeHttp: notFoundHttp,
        keySetOverride: kp.keySet,
        err: nfErr,
      ),
      equals(1),
    );
    expect(nfErr.toString(), contains('HTTP 404'));

    // 4. Offline socket error fails closed
    final offlineHttp = SafeHttpClient(
      lookup: (_) async => throw const SocketException('offline'),
      client: MockClient((_) async => http.Response('', 500)),
    );
    final offlineErr = StringBuffer();
    expect(
      await runSiteCli(
        ['--from-live-edge', '--out', outDir],
        repoRoot: repoRoot,
        safeHttp: offlineHttp,
        keySetOverride: kp.keySet,
        err: offlineErr,
      ),
      equals(1),
    );
    expect(offlineErr.toString(), contains('fail-closed'));
  });

  test('renders Round 2 CSS keyframes, forced-colors, print rules, updated hours/privacy, and retracted drop', () async {
    final repoRoot = File('config/site.json').existsSync()
        ? Directory.current.path
        : p.normalize(p.join(Directory.current.path, '../..'));
    final tempDir = Directory.systemTemp.createTempSync('chairside-r2-site-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final payload = EditionPayload(
      publishedAt: DateTime.utc(2026, 12, 28, 12),
      editionDate: '2026-12-28',
      summary: 'Round 2 verification edition.',
      stories: const [],
      drops: const [
        PracticalDrop(
          id: 'drop-retracted',
          badge: 'Still Us',
          headline: 'Withdrawn practical note',
          body: 'Secret body text that must never display.',
          skepticNote: 'Old skeptic note.',
          sourceUrl: 'https://www.cancer.gov/about-cancer/coping',
          retracted: true,
          correctionNote: 'Retracted after review.',
        ),
      ],
      lifelines: _loadSeedLifelines(repoRoot),
      resets: _loadSeedResets(repoRoot),
      corrections: const [],
    );
    final builder = ChairsideSiteBuilder(repoRoot: repoRoot, edition: payload);
    await builder.build(tempDir.path);

    final indexHtml = File(p.join(tempDir.path, 'index.html'))
        .readAsStringSync();
    expect(indexHtml, contains('Withdrawn practical note'));
    expect(indexHtml, contains('Retracted after review.'));
    expect(indexHtml, isNot(contains('Secret body text')));

    final guideHtml = File(p.join(tempDir.path, 'field-guide', 'index.html'))
        .readAsStringSync();
    expect(guideHtml, contains('24 vetted US programs across all categories.'));

    final supportHtml = File(p.join(tempDir.path, 'support', 'index.html'))
        .readAsStringSync();
    expect(supportHtml, contains('Friday 9 a.m. to 6 p.m. ET'));

    final privacyHtml = File(p.join(tempDir.path, 'privacy', 'index.html'))
        .readAsStringSync();
    expect(privacyHtml, contains('Google AI Studio and Cloud project logging'));

    final cssFiles = Directory(p.join(tempDir.path, 'assets'))
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.css'))
        .toList();
    expect(cssFiles, hasLength(1));
    final css = cssFiles.single.readAsStringSync();
    expect(css, contains('@keyframes breath-parked-car-before-clinic'));
    expect(css, contains('@keyframes breath-waiting-on-scan-results'));
    expect(
      RegExp(
        r'@keyframes breath-waiting-on-scan-results\s*\{[\s\S]*?25\.0% \{ transform: scaleX\(0\.94\); \}[\s\S]*?50\.0% \{ transform: scaleX\(0\.94\); \}',
      ).hasMatch(css),
      isTrue,
    );
    expect(css, contains('@media (forced-colors: active)'));
    expect(css, contains('details::details-content'));
    expect(css, contains('attr(href)'));
  });

  test('renders Pacific check timestamp and Today Check Complete banner on carryover quiet days', () async {
    final repoRoot = _resolveRepoRoot();
    final tempDir = Directory.systemTemp.createTempSync('chairside-carryover-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final carryoverEdition = EditionPayload(
      editionDate: '2027-01-01',
      // 11:32 UTC on Jan 1 (PST) is 3:32 a.m. PT.
      publishedAt: DateTime.utc(2027, 1, 1, 11, 32),
      summary: 'Carryover check.',
      stories: const [
        ResearchStory(
          id: 'carry-story-1',
          badge: 'Phase 3 trial',
          headline: 'Carried forward trial headline.',
          whyItMatters: 'Plain summary.',
          evidenceStage: EvidenceStage.phase3Rct,
          takeaways: [],
          howItWorks: 'Randomized study.',
          whatsMissing: 'Long-term follow-up ongoing.',
          sourceUrl: 'https://www.cancer.gov/',
          sourceCredit: 'NCI',
          glossary: [],
          publishedDate: '2026-12-31',
        ),
      ],
      drops: const [
        PracticalDrop(
          id: 'carry-drop-1',
          badge: 'Bills',
          headline: 'Undated legacy drop.',
          body: 'Practical tip.',
          skepticNote: 'Limits apply.',
          sourceUrl: 'https://triagecancer.org/',
        ),
      ],
      lifelines: const [],
      resets: const [],
      corrections: const [],
    );

    await ChairsideSiteBuilder(
      repoRoot: repoRoot,
      edition: carryoverEdition,
    ).build(tempDir.path);

    final quietHtml = File(p.join(tempDir.path, 'index.html'))
        .readAsStringSync();
    expect(
      quietHtml,
      contains('Morning Edition - 1 JAN 2027 PT - Checked 3:32 a.m. PT'),
    );
    expect(
      quietHtml,
      contains("TODAY'S CHECK COMPLETE - 1 JAN 2027, 3:32 a.m. PT"),
    );
    expect(
      quietHtml,
      contains(
        'Recent verified dispatches from the past 14 days remain below.',
      ),
    );
    expect(quietHtml, isNot(contains('<script')));
    expect(quietHtml, isNot(contains('<style')));
    expect(quietHtml, isNot(contains(' style="')));

    final activeEdition = EditionPayload(
      editionDate: '2027-01-02',
      publishedAt: DateTime.utc(2027, 1, 2, 11, 31),
      summary: 'Active day.',
      stories: const [
        ResearchStory(
          id: 'fresh-story-1',
          badge: 'Phase 3 trial',
          headline: 'Fresh same-day trial headline.',
          whyItMatters: 'Plain summary.',
          evidenceStage: EvidenceStage.phase3Rct,
          takeaways: [],
          howItWorks: 'Randomized study.',
          whatsMissing: 'Long-term follow-up ongoing.',
          sourceUrl: 'https://www.cancer.gov/',
          sourceCredit: 'NCI',
          glossary: [],
          publishedDate: '2027-01-02',
        ),
      ],
      drops: const [],
      lifelines: const [],
      resets: const [],
      corrections: const [],
    );
    await ChairsideSiteBuilder(
      repoRoot: repoRoot,
      edition: activeEdition,
    ).build(tempDir.path);
    final activeHtml = File(p.join(tempDir.path, 'index.html'))
        .readAsStringSync();
    expect(
      activeHtml,
      contains('Morning Edition - 2 JAN 2027 PT - Checked 3:31 a.m. PT'),
    );
    expect(activeHtml, isNot(contains('CHECK COMPLETE')));
  });
}
