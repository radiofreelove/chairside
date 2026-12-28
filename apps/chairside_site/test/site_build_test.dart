import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_site/chairside_site.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

String _resolveRepoRoot() => File('config/design_tokens.json').existsSync()
    ? Directory.current.path
    : p.normalize(p.join(Directory.current.path, '..', '..'));

void main() {
  test('builds all 9 zero-JS editorial routes with strict CSP, masthead, colophon, 24 lifelines, crisis links, and Amanda bookplate', () async {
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
    expect(RegExp(r'<audio[^>]*\bcontrols\b').hasMatch(guideHtml), isTrue);
    expect(guideHtml.contains('.m4a'), isTrue);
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
}
