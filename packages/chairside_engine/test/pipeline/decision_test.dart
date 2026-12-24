import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/ai_answers.dart';
import '../support/study_records.dart';

void main() {
  EditorialDecision settle(
    SourceRecord source, {
    String stage = 'phase3_trial',
    String pathway = 'none',
    String jurisdiction = 'international',
    String tag = 'Lung',
    bool isSupportiveCare = false,
    bool isPatientNews = true,
  }) => settleDecision(
    TriageAnswer.fromJson(
      JsonObject.of(
        triageJson(
          stage: stage,
          pathway: pathway,
          jurisdiction: jurisdiction,
          tag: tag,
          isSupportiveCare: isSupportiveCare,
          isPatientNews: isPatientNews,
        ),
      ),
    ),
    source,
  );

  Matcher turnsDown(StudyStatus status, String reason) => throwsA(
    isA<TurnedDown>()
        .having((it) => it.status, 'status', status)
        .having((it) => it.reason, 'reason', reason),
  );

  test('accepts a randomized trial', () {
    final decision = settle(studyRecord());
    expect(decision.stage, EvidenceStage.phase3Trial);
    expect(decision.randomized, isTrue);
    expect(decision.points, 22);
  });

  test('turns down what is not news for patients', () {
    expect(
      () => settle(studyRecord(), isPatientNews: false),
      turnsDown(StudyStatus.notNews, 'triage'),
    );
  });

  test('turns down evidence that could never be published', () {
    expect(
      () => settle(studyRecord(), stage: 'phase2_trial'),
      turnsDown(StudyStatus.rejected, 'evidence_below_20'),
    );
  });

  test('a trial without random groups is not a phase 3 trial', () {
    expect(
      () => settle(
        studyRecord(
          text: 'In this single-group study, 40 adults took zelvorafine.',
        ),
      ),
      turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
    );
  });

  test('an earlier trial is not a phase 3 trial', () {
    expect(
      () => settle(
        studyRecord(
          text:
              'In this randomized phase 2 trial, 90 adults took zelvorafine or '
              'a placebo. A phase 3 trial is planned.',
        ),
      ),
      turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
    );
  });

  test('a review of randomized trials is not a phase 3 trial', () {
    expect(
      () => settle(
        studyRecord(
          title: 'Zelvorafine for nausea: a meta-analysis',
          text: 'We included 12 randomized trials with 4,000 adults.',
        ),
      ),
      turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
    );
  });

  test('only a regulator can decide or warn', () {
    for (final stage in ['regulatory_decision', 'safety_notice']) {
      expect(
        () => settle(studyRecord(), stage: stage),
        turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
      );
      expect(settle(fdaRecord(), stage: stage).stage.wire, stage);
    }
  });

  test('a regulator does nothing but decide or warn', () {
    expect(
      () => settle(fdaRecord()),
      turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
    );
  });

  test('a guideline and a review must be labeled as one', () {
    for (final (stage, title) in [
      ('clinical_guideline', 'Nausea care: a clinical practice guideline'),
      ('systematic_review', 'Nausea care: a systematic review'),
    ]) {
      expect(
        () => settle(studyRecord(), stage: stage),
        turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
      );
      expect(settle(studyRecord(title: title), stage: stage).stage.wire, stage);
    }
  });

  group('the approval pathway', () {
    ApprovalPathway pathway(String text, {String claimed = 'none'}) => settle(
      fdaRecord(text: text),
      stage: 'regulatory_decision',
      pathway: claimed,
    ).pathway;

    const accelerated = 'The FDA granted accelerated approval to zelvorafine.';
    const traditional = 'The FDA granted traditional approval to zelvorafine.';

    test('comes from the words of the regulator', () {
      expect(pathway(accelerated), ApprovalPathway.accelerated);
      expect(
        pathway(accelerated, claimed: 'regular'),
        ApprovalPathway.accelerated,
      );
      expect(pathway(traditional), ApprovalPathway.regular);
      expect(
        pathway('The FDA approved zelvorafine.', claimed: 'regular'),
        ApprovalPathway.none,
      );
      expect(
        pathway('The EMA backs a conditional marketing authorisation.'),
        ApprovalPathway.accelerated,
      );
    });

    test('is the full one when it takes the place of an early one', () {
      for (final earlier in [
        'It had accelerated approval before.',
        'It had received accelerated approval for the same use.',
        'Zelvorafine was granted accelerated approval in 2020.',
        'In April 2021, zelvorafine received accelerated approval for adults '
            'who had already been treated with two medicines.',
        'The trial was needed to confirm the 2020 accelerated approval.',
        'The FDA previously granted accelerated approval to zelvorafine.',
        'Previously, zelvorafine received accelerated approval for adults.',
        'It originally received accelerated approval for this use.',
        'This converts the accelerated approval to traditional approval.',
      ]) {
        for (final claimed in ['regular', 'none']) {
          expect(
            pathway('$traditional $earlier', claimed: claimed),
            ApprovalPathway.regular,
            reason: '$earlier, claimed: $claimed',
          );
        }
        expect(
          pathway('$traditional $earlier', claimed: 'accelerated'),
          ApprovalPathway.accelerated,
          reason: 'the model read it another way: $earlier',
        );
      }
    });

    test('is the early one when a notice grants both', () {
      for (final other in [
        'The FDA also granted accelerated approval to zelvorafine for children.',
        'On January 8, 2027, the FDA granted accelerated approval for a second '
            'use, based on a trial that began in 2019.',
        'It received accelerated approval for adults who were previously '
            'treated with two medicines.',
        'The FDA granted accelerated approval for a second use. It had '
            'accelerated approval for a third use before.',
        'The second use has accelerated approval, and more proof is needed.',
        'The agency also granted the first accelerated approval of a marker Q '
            'medicine, for adults who have had no earlier treatment.',
        'The agency also granted accelerated approval to zanquorimab for '
            'adults who have had no earlier treatment, based on a trial that '
            'began in 2023.',
      ]) {
        expect(
          pathway('$traditional $other', claimed: 'regular'),
          ApprovalPathway.accelerated,
          reason: other,
        );
      }
    });

    test('exists only for an approval', () {
      expect(
        settle(
          fdaRecord(text: accelerated),
          stage: 'safety_notice',
          pathway: 'accelerated',
        ).pathway,
        ApprovalPathway.none,
      );
    });
  });

  test('the registry of sources decides where a regulator works', () {
    expect(
      settle(
        fdaRecord(),
        stage: 'regulatory_decision',
        jurisdiction: 'eu',
      ).jurisdiction,
      Jurisdiction.us,
    );
  });

  test('a study applies everywhere, a guideline where it was written', () {
    expect(
      settle(studyRecord(), jurisdiction: 'us').jurisdiction,
      Jurisdiction.international,
    );
    expect(
      settle(
        studyRecord(title: 'Nausea care: ASCO guideline'),
        stage: 'clinical_guideline',
        jurisdiction: 'us',
      ).jurisdiction,
      Jurisdiction.us,
    );
  });

  test('the supportive care topic is always supportive care', () {
    expect(settle(studyRecord()).isSupportiveCare, isFalse);
    expect(
      settle(studyRecord(), tag: 'Supportive Care').isSupportiveCare,
      isTrue,
    );
  });

  test('guideline-concordant cohorts and single-arm lead-ins are turned down', () {
    expect(
      () => settle(
        studyRecord(
          title:
              'Guideline-concordant chemotherapy and quality of life in older '
              'adults with colon cancer: a retrospective cohort study',
        ),
        stage: 'clinical_guideline',
      ),
      turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
    );
    expect(
      () => settle(
        studyRecord(
          text:
              'In the first, a single-arm phase 1b/2 lead-in, all 44 adults '
              'with bile duct cancer received quenlivatinib, and no comparison '
              'group was enrolled.',
          registry: const TrialRegistryRecord(
            nct: 'NCT05550099',
            status: 'ACTIVE_NOT_RECRUITING',
            phases: ['PHASE2', 'PHASE3'],
            allocation: 'RANDOMIZED',
          ),
        ),
      ),
      turnsDown(StudyStatus.rejected, 'stage_not_confirmed'),
    );
  });
}
