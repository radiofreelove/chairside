import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

String _repoPath(String rel) => File(rel).existsSync() ? rel : '../../$rel';

void main() {
  const engine = RuleEngine();

  test(
    'all 4 design palettes pass WCAG 2.2 AAA and anti-hospital-blue invariants',
    () {
      final json = jsonDecode(
        File(_repoPath('config/design_tokens.json')).readAsStringSync(),
      ) as Map<String, Object?>;
      final tokens = DesignTokens.fromJson(json);
      expect(tokens.palettes.length, equals(4));
      for (final palette in tokens.palettes.values) {
        final result = palette.audit();
        expect(result.passed, isTrue, reason: result.violations.join('\n'));
      }
    },
  );

  test('shared WCAG contrast vectors pass', () {
    final json = jsonDecode(
      File(_repoPath('test_vectors/wcag_contrast_vectors.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    for (final raw in json['vectors']! as List<Object?>) {
      final v = raw! as Map<String, Object?>;
      final ratio = contrastRatio(
        v['foreground']! as String,
        v['background']! as String,
      );
      expect(ratio, greaterThanOrEqualTo((v['min_ratio']! as num).toDouble()));
    }
  });

  test('all seeded lifelines, resets, scripts, and site dedication pass RuleEngine', () {
    final site = jsonDecode(
      File(_repoPath('config/site.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    expect(site['dedicationHeading'], equals(AppCopy.dedicationHeading));
    expect(
      site['dedicationParagraphOne'],
      equals(AppCopy.dedicationParagraphOne),
    );
    expect(
      site['dedicationParagraphTwo'],
      equals(AppCopy.dedicationParagraphTwo),
    );

    final lifelinesJson = jsonDecode(
      File(_repoPath('config/lifelines_seed.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    final lifelines = (lifelinesJson['lifelines']! as List<Object?>)
        .map((e) => LifelineProgram.fromJson(e! as Map<String, Object?>))
        .toList();
    expect(lifelines.length, equals(24));
    for (final item in lifelines) {
      final findings = engine.evaluateLifeline(item);
      expect(findings, isEmpty, reason: '${item.id}: $findings');
    }

    final resets =
        (jsonDecode(
              File(_repoPath('config/resets_seed.json')).readAsStringSync(),
            ) as List<Object?>)
            .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
            .toList();
    expect(resets.length, equals(12));
    final dois = resets.map((r) => r.citationUrl).toSet();
    expect(dois.length, equals(7));
    final uniqueSegments = <String>{};
    for (final reset in resets) {
      final findings = engine.evaluateInput(
        RuleInput(
          text: '${reset.title} ${reset.subtitle} ${reset.skepticNote}',
          sourceUrl: reset.citationUrl,
          hapticPattern: reset.hapticPattern,
          targetDurationSeconds: reset.durationSeconds,
          transcript: reset.transcript,
        ),
      );
      expect(findings, isEmpty, reason: '${reset.id}: $findings');
      expect(reset.ttsSegments.length, inInclusiveRange(12, 26));
      expect(
        (reset.hapticPattern.totalDurationSeconds - reset.durationSeconds)
            .abs(),
        lessThanOrEqualTo(15),
        reason: '${reset.id} haptic drift',
      );
      for (final phase in [
        reset.hapticPattern.inhaleMs,
        reset.hapticPattern.topUpInhaleMs,
        reset.hapticPattern.holdMs,
        reset.hapticPattern.exhaleMs,
        reset.hapticPattern.pauseMs,
      ]) {
        expect(
          phase % 1000,
          equals(0),
          reason: '${reset.id} non-whole-second haptic phase $phase',
        );
      }
      expect(reset.transcript.contains('['), isFalse);
      expect(reset.transcript.contains(']'), isFalse);
      final joined = reset.ttsSegments.map((s) => s.text.trim()).join(' ');
      expect(joined, equals(reset.transcript), reason: '${reset.id} segments');
      for (final seg in reset.ttsSegments) {
        uniqueSegments.add(seg.text.trim());
        expect(seg.pauseMs, greaterThanOrEqualTo(0));
        expect(seg.text.contains('['), isFalse);
        expect(seg.text.contains(']'), isFalse);
      }
    }
    expect(uniqueSegments.length, lessThanOrEqualTo(80));

    final shieldJson = jsonDecode(
      File(_repoPath('config/shield_seed.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    final scripts = (shieldJson['shield_scripts']! as List<Object?>)
        .map((e) => BoundaryScript.fromJson(e! as Map<String, Object?>))
        .toList();
    expect(scripts.length, equals(12));
    for (final s in scripts) {
      final findings = engine.evaluateBoundaryScript(s);
      expect(findings, isEmpty, reason: '${s.id}: $findings');
    }
    final prompts = (shieldJson['still_us_prompts']! as List<Object?>)
        .map((e) => StillUsPrompt.fromJson(e! as Map<String, Object?>))
        .toList();
    expect(prompts.length, equals(12));
  });

  test('countSyllables exempts trial acronyms and clinical generic stems', () {
    for (final token in const [
      'KEYNOTE-522',
      'VIKTORIA-1',
      'iMMagine-1',
      'DESTINY-Breast06',
      'ORACLE',
      'FOLFIRINOX',
      'BCMA',
      'HER2',
      'anitocabtagene',
      'autoleucel',
      'gedatolisib',
      'pancreatic',
      'neoadjuvant',
      'hyperglycemia',
    ]) {
      expect(countSyllables(token), equals(1), reason: token);
    }
    expect(countSyllables('chemotherapy'), greaterThanOrEqualTo(1));
    expect(
      fleschKincaidGrade(
        'In VIKTORIA-1, people got gedatolisib and palbociclib. It slowed cancer growth.',
      ),
      lessThanOrEqualTo(9.0),
    );
  });
}
