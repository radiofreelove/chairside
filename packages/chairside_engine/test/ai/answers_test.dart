import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/ai_answers.dart';

void main() {
  final refused = throwsA(isA<EditionFormatException>());

  group('triage', () {
    test('reads a complete answer', () {
      final answer = TriageAnswer.fromJson(JsonObject.of(triageJson()));
      expect(answer.isPatientNews, isTrue);
      expect(answer.evidenceStage, EvidenceStage.phase3Trial);
      expect(answer.approvalPathway, ApprovalPathway.none);
      expect(answer.jurisdiction, Jurisdiction.international);
      expect(answer.cancerTag, CancerTag.lung);
      expect(answer.isSupportiveCare, isTrue);
      expect(answer.reason, 'A randomized trial with results.');
    });

    test('refuses a missing field and an unknown choice', () {
      expect(
        () => TriageAnswer.fromJson(
          JsonObject.of(triageJson()..remove('cancer_tag')),
        ),
        refused,
      );
      expect(
        () => TriageAnswer.fromJson(
          JsonObject.of(triageJson()..['evidence_stage'] = 'phase4_trial'),
        ),
        refused,
      );
    });
  });

  group('draft', () {
    test('reads a complete card', () {
      final answer = DraftAnswer.fromJson(JsonObject.of(draftJson()));
      expect(answer.topic, 'Lung cancer nausea');
      expect(answer.scores.composite, 92);
      final draft = answer.toDraft(
        badge: 'Phase 3 trial · Lung cancer nausea',
        sourceUrl: 'https://doi.org/10.5555/example.1',
      );
      expect(draft.badge, 'Phase 3 trial · Lung cancer nausea');
      expect(draft.headline, draftJson()['headline']);
      expect(draft.keyTakeaways, hasLength(3));
      expect(draft.keyTakeaways.last.label, 'The catch');
      expect(draft.glossary.single.term, 'placebo');
      expect(draft.sourceUrl, 'https://doi.org/10.5555/example.1');
    });

    test('trims stray spaces around the words', () {
      final answer = DraftAnswer.fromJson(
        JsonObject.of(draftJson()..['headline'] = ' A headline.\n'),
      );
      expect(
        answer.toDraft(badge: 'b', sourceUrl: 'u').headline,
        'A headline.',
      );
    });

    test('refuses a score outside 0 to 25', () {
      for (final score in [-1, 26, 20.5, '20']) {
        final json = {
          ...draftJson(),
          'self_scores': {
            ...draftJson()['self_scores']! as Map<String, Object?>,
            'clarity': score,
          },
        };
        expect(() => DraftAnswer.fromJson(JsonObject.of(json)), refused);
      }
    });
  });

  group('quote audit', () {
    test('reads every claim', () {
      final claims = quoteAuditFromJson(JsonObject.of(quoteAuditJson()));
      expect(claims.first.field, 'headline');
      expect(claims.first.category, ClaimCategory.sourceClaim);
      expect(claims.first.supported, isTrue);
      expect(claims.last.sourceQuote, isEmpty);
    });

    test('must cover the headline and the first paragraph', () {
      for (final field in ['headline', 'why_it_matters']) {
        final json = quoteAuditJson();
        (json['claims']! as List).removeWhere(
          (claim) => (claim as Map)['field'] == field,
        );
        expect(() => quoteAuditFromJson(JsonObject.of(json)), refused);
      }
      expect(
        () => quoteAuditFromJson(JsonObject.of({'claims': <Object?>[]})),
        refused,
      );
    });

    test('refuses a field that the card does not have', () {
      final json = quoteAuditJson();
      ((json['claims']! as List).first as Map)['field'] = 'summary';
      expect(() => quoteAuditFromJson(JsonObject.of(json)), refused);
    });
  });

  group('editorial audit', () {
    test('reads the verdict', () {
      final verdict = verdictFromJson(JsonObject.of(verdictJson()));
      expect(verdict.pass, isTrue);
      expect(verdict.noMedicalAdvice, isTrue);
      expect(verdict.scores.evidenceStage, 22);
      expect(verdict.blockingIssues, isEmpty);
    });

    test('refuses a missing answer', () {
      expect(
        () => verdictFromJson(
          JsonObject.of(verdictJson()..remove('no_medical_advice')),
        ),
        refused,
      );
    });
  });
}
