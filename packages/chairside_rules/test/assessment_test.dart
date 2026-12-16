import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

StoryAssessment _assess(Draft draft, {Subscores? model}) => assessStory(
  draft: draft,
  source: lungRecord,
  stage: EvidenceStage.phase3Trial,
  pathway: ApprovalPathway.none,
  jurisdiction: Jurisdiction.international,
  isSupportiveCare: false,
  modelScores: model,
);

void main() {
  group('capText', () {
    test('leaves short text alone', () {
      expect(capText('Short.'), 'Short.');
    });

    test('cuts at the last paragraph break past half the limit', () {
      final text = '${'a' * 30}\n${'b' * 30}\n${'c' * 30}';
      expect(capText(text, limit: 70), '${'a' * 30}\n${'b' * 30}');
    });

    test('falls back to the last sentence break', () {
      final text = '${'a' * 30}. ${'b' * 30}. ${'c' * 30}';
      expect(capText(text, limit: 70), '${'a' * 30}. ${'b' * 30}.');
    });

    test('cuts hard when there is no break', () {
      expect(capText('x' * 100, limit: 40), 'x' * 40);
    });
  });

  group('sourceRecordFor', () {
    test('keeps the URL and title and cuts the text', () {
      final record = sourceRecordFor(
        url: lungUrl,
        title: 'Title',
        publicText: 'y' * (maxPublicTextCharacters + 50),
      );
      expect(record.url, lungUrl);
      expect(record.title, 'Title');
      expect(record.text.length, maxPublicTextCharacters);
    });

    test('adds labeled registry metadata after the text', () {
      final record = sourceRecordFor(
        url: lungUrl,
        title: 'Title',
        publicText: 'Abstract.',
        registryMetadata: 'Status: COMPLETED',
      );
      expect(
        record.text,
        'Abstract.\n\nClinicalTrials.gov registry record:\nStatus: COMPLETED',
      );
      expect(record.groundingText, startsWith('Title\nAbstract.'));
    });
  });

  group('assessStory', () {
    test('matches running each rule and score by hand', () {
      final assessment = _assess(lungFullDraft);
      final facts = analyzeStory(
        draft: lungFullDraft.text,
        source: lungRecord.groundingText,
        stage: EvidenceStage.phase3Trial,
        pathway: ApprovalPathway.none,
        jurisdiction: Jurisdiction.international,
        isSupportiveCare: false,
      );
      final code = codeSubscores(facts, lungFullDraft.text);
      expect(assessment.findings, isEmpty);
      expect(assessment.codeScores, code);
      expect(assessment.modelScores, isNull);
      expect(assessment.finalScores, code);
      expect(assessment.gate.reasons, checkGate(code, findingCount: 0).reasons);
    });

    test('takes the lower of the code and model scores', () {
      final code = _assess(lungFullDraft).codeScores;
      final model = Subscores(
        evidenceStage: 25,
        patientRelevance: 1,
        clarity: 25,
        constructiveHope: 25,
      );
      final assessment = _assess(lungFullDraft, model: model);
      expect(assessment.modelScores, model);
      expect(assessment.finalScores, code.lowerOf(model));
      expect(assessment.finalScores.patientRelevance, 1);
      expect(assessment.finalScores.evidenceStage, code.evidenceStage);
    });

    test('blocks on any finding', () {
      final draft = lungFullDraft.copyWith(headline: 'A cure for lung cancer!');
      final assessment = _assess(draft);
      expect([
        for (final f in assessment.findings) f.rule,
      ], containsAll([RuleId.cure, RuleId.exclamationMark]));
      expect(assessment.passes, isFalse);
      expect(assessment.gate.reasons.last, endsWith('rule findings'));
    });
  });

  group('toCheckJson', () {
    test('holds exactly what the desk reads', () {
      final draft = lungFullDraft.copyWith(headline: 'A cure for lung cancer.');
      final json = _assess(draft).toCheckJson();
      expect(json.keys, [
        'findings',
        'code_scores',
        'final_scores',
        'composite',
        'gate_passes',
        'gate_reasons',
      ]);
      final findings = json['findings']! as List<Object?>;
      expect(findings.first, {
        'rule': 'cure',
        'field': 'headline',
        'message': isA<String>(),
        'excerpt': isA<String>(),
      });
      final scores = json['final_scores']! as Map<String, int>;
      expect(json['composite'], scores.values.reduce((a, b) => a + b));
      expect(json['gate_passes'], isFalse);
      expect(json['gate_reasons'], isA<List<String>>());
    });

    test('leaves out an excerpt when a finding has none', () {
      expect(
        findingToJson(
          const Finding(RuleId.placeholder, 'story', 'Needs a fix'),
        ),
        {'rule': 'placeholder', 'field': 'story', 'message': 'Needs a fix'},
      );
    });
  });

  group('stored JSON', () {
    test('glossaryFromJson reads entries and refuses bad shapes', () {
      expect(
        glossaryFromJson([
          {'term': 'Median', 'definition': 'The middle value.'},
        ]).single.term,
        'Median',
      );
      expect(() => glossaryFromJson({}), throwsFormatException);
      expect(
        () => glossaryFromJson([
          {'term': 'x'},
        ]),
        throwsFormatException,
      );
    });

    test('subscoresFromJson reads what toJson wrote', () {
      final scores = Subscores(
        evidenceStage: 1,
        patientRelevance: 2,
        clarity: 3,
        constructiveHope: 4,
      );
      expect(subscoresFromJson(scores.toJson()), scores);
      expect(
        () => subscoresFromJson({'evidence_stage_score': 30}),
        throwsFormatException,
      );
      expect(() => subscoresFromJson(null), throwsFormatException);
    });
  });
}
