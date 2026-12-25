import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';

void main() {
  TrialRegistryRecord registered({
    List<String> phases = const [],
    String? allocation,
  }) => TrialRegistryRecord(
    nct: 'NCT05550001',
    status: 'COMPLETED',
    phases: phases,
    allocation: allocation,
  );

  group('a study counts as randomized', () {
    void expectAll(List<String> texts, {required bool isRandomized}) {
      for (final text in texts) {
        expect(
          isRandomizedStudy(record(text: text)),
          isRandomized,
          reason: text,
        );
      }
    }

    test('when its own text says so', () {
      expectAll([
        'A randomised trial.',
        'Assigned at random.',
        'In this phase 3, randomized, open-label trial, adults took drug A.',
        'After surgery, patients were randomly assigned to drug A or placebo.',
        'Adults who needed chemotherapy were randomized to drug A or placebo.',
        'We did a randomized trial. More randomized trials are needed.',
        'Adults were recruited in 3 clinics and randomized 1:1 into 2 groups.',
        'Participants were adaptively randomized to one of 4 drugs.',
        'In step 2, patients are randomized (1:1) to drug A or placebo.',
        'In all, 92 patients randomized 2:1 received drug A or placebo.',
        'An open, randomized clinical trial was conducted in 4 hospitals.',
        'ALPHA was a European multicentre, randomised controlled trial.',
        'This randomized trial studies two doses of drug A.',
        'Not every trial helps. Patients were randomly assigned to drug A.',
      ], isRandomized: true);
    });

    test('and not when it says so about other trials', () {
      expectAll([
        'Randomized trials are needed.',
        'Results should be confirmed in a randomized trial.',
        'A larger, randomized, controlled trial is under way.',
        'Earlier randomized trials had mixed results. We followed 40 adults.',
        'This supports a randomized phase 3 trial.',
        'A randomized phase 3 trial has been initiated.',
        'A randomized trial with longer follow-up is essential.',
        'In an earlier trial, patients were randomly assigned to drug A.',
        'More people should be randomly assigned to drug A.',
      ], isRandomized: false);
    });

    test('and not when it denies it or says nothing', () {
      expectAll([
        'One group of people.',
        'A non-randomized trial.',
        'A nonrandomized trial.',
        'Patients were not randomly assigned.',
        'This study was not randomized.',
        'This was not a randomized trial.',
        'The lack of randomization is a limit.',
        'It had no randomized comparison.',
        'A Mendelian randomization study of coffee and cancer.',
        'We emulated a randomized trial with the records of 9,000 people.',
        'We randomly selected 500 survivors for a survey.',
      ], isRandomized: false);
    });

    test('and not when chance decided something else', () {
      expectAll([
        'Patients were randomly assigned to a training cohort (n = 320) and a '
            'validation cohort (n = 138).',
        'The records were randomly split 7:3 into training and test sets.',
        'They were randomly divided into training (n = 133) and test (n = 57) '
            'cohorts.',
        'They were assigned dates based on randomly sampled visits.',
        'The scans were randomly assigned to 10 readers.',
        'Mice were randomly assigned to drug A or placebo.',
        'Treatment was allocated by judgment rather than at random.',
      ], isRandomized: false);
      expectAll([
        'Women were randomly assigned to strength training or usual care.',
        'We randomly assigned 90 adults to a training group or a waiting list.',
      ], isRandomized: true);
    });

    test('and not when it only knows of a randomized trial', () {
      expectAll([
        'We used the records of women from a large randomized trial.',
        'Randomized evidence on this question is missing.',
        'Only a randomized trial can answer this question.',
        'Results matched those of the randomized BETA trial.',
        'They began at the same moment, as in a randomized trial.',
        'Simulated randomization took place at the start.',
        'We studied samples from patients randomized in the BETA trial.',
      ], isRandomized: false);
    });

    test('when the index or the registry says so', () {
      expect(
        isRandomizedStudy(
          record(text: '', publicationTypes: ['Randomized Controlled Trial']),
        ),
        isTrue,
      );
      expect(
        isRandomizedStudy(
          record(
            text: '',
            registry: registered(allocation: 'RANDOMIZED'),
          ),
        ),
        isTrue,
      );
    });

    test('and never against the word of the registry', () {
      for (final allocation in ['NON_RANDOMIZED', 'NA']) {
        expect(
          isRandomizedStudy(
            record(
              text: 'Patients were randomly assigned to two doses.',
              registry: registered(allocation: allocation),
            ),
          ),
          isFalse,
        );
      }
    });
  });

  group('the phase of a trial', () {
    Set<int> phasesIn(String text, {String title = 'A study of drug A'}) =>
        trialPhases(record(title: title, text: text));

    test('comes from its title, its index labels, or the registry', () {
      expect(phasesIn('', title: 'Exercise: a phase 3b study'), {3});
      expect(phasesIn('', title: 'A phase II trial of drug A'), {2});
      expect(phasesIn('', title: 'A phase 2/3 trial of drug A'), {2, 3});
      expect(
        trialPhases(
          record(text: '', publicationTypes: ['Clinical Trial, Phase III']),
        ),
        {3},
      );
      expect(
        trialPhases(
          record(
            text: '',
            registry: registered(phases: ['PHASE2', 'PHASE3']),
          ),
        ),
        {2, 3},
      );
    });

    test('comes from what the text says about its own trial', () {
      expect(phasesIn('In this phase 3 trial, 604 adults took part.'), {3});
      expect(phasesIn('Phase 3, randomized trial at 55 centers.'), {3});
      expect(phasesIn('We did a randomized, phase III trial.'), {3});
      expect(phasesIn('We did a randomized, phase \u2162 trial.'), {3});
      expect(phasesIn('ALPHA was a double-blind, phase 3 trial.'), {3});
      expect(phasesIn('Design: Multicenter phase 2 trial.'), {2});
      expect(phasesIn('This phase 1b/2 trial had 40 people.'), {1, 2});
      expect(phasesIn('This phase 2/3 trial studies two doses.'), {2, 3});
      expect(
        phasesIn(
          'BACKGROUND: In a phase 2 trial, drug A slowed the cancer.\n'
          'METHODS: In this phase 3 trial, 604 adults took part.',
        ),
        {3},
      );
    });

    test('is left out when only the name of a trial comes with it', () {
      expect(
        phasesIn('We used the records of the phase 3 BETA trial.'),
        isEmpty,
      );
    });

    test('is never that of a trial before it or after it', () {
      for (final other in [
        'A phase 3 trial is planned.',
        'A phase 3 trial of drug A with chemotherapy is under way.',
        'These results support a phase 3 trial.',
        'This led to the phase 3 BETA trial.',
        'Drug A should be tested in a randomized phase 3 trial.',
        'Phase 3 trials are needed.',
        'An ongoing phase 3 trial will give the answer.',
      ]) {
        expect(phasesIn('In this phase 2 trial, 90 took part. $other'), {2});
        expect(phasesIn('Phase 2 trial with 90 adults. $other'), {2});
        expect(phasesIn('We followed 90 adults. $other'), isEmpty);
      }
      expect(
        phasesIn('An earlier phase 2 trial had good results. We followed 90.'),
        isEmpty,
      );
    });
  });

  group('a later trial', () {
    test('has no phase or at least phase 3', () {
      expect(isLaterTrial(record()), isTrue);
      expect(isLaterTrial(record(title: 'A phase 3 trial')), isTrue);
      expect(isLaterTrial(record(title: 'A phase 2/3 trial')), isTrue);
      expect(
        isLaterTrial(record(registry: registered(phases: ['PHASE4']))),
        isTrue,
      );
    });

    test('is not one that may be an earlier phase', () {
      expect(
        isLaterTrial(record(text: 'Results of the phase 2 BETA trial.')),
        isFalse,
      );
      expect(
        isLaterTrial(
          record(text: 'We used the records of the phase 2 BETA trial.'),
        ),
        isFalse,
      );
      expect(
        isLaterTrial(record(text: 'An earlier phase 2 trial had failed.')),
        isTrue,
      );
    });

    test('is not one that anybody calls an earlier phase', () {
      expect(isLaterTrial(record(title: 'A phase 2 trial')), isFalse);
      expect(
        isLaterTrial(
          record(
            title: 'A phase 3 trial',
            registry: registered(phases: ['PHASE1', 'PHASE2']),
          ),
        ),
        isFalse,
      );
      expect(
        isLaterTrial(
          record(
            text: 'In this randomized phase 2 trial, 90 adults took drug A.',
            registry: registered(phases: ['PHASE3']),
          ),
        ),
        isFalse,
      );
    });

    test('commentary titles and single-arm lead-ins are not phase 3 trials', () {
      final comment = record(
        title:
            'Comment on "Quenlivatinib after surgery for kidney cancer: a '
            'randomized phase 3 trial"',
        text: 'This trial had limits in follow-up and patient selection.',
      );
      expect(isRandomizedStudy(comment), isFalse);
      expect(trialPhases(comment), isEmpty);

      final leadIn = record(
        text:
            'In the first, a single-arm phase 1b/2 lead-in, all 44 adults with '
            'bile duct cancer received quenlivatinib, and no comparison group '
            'was enrolled.',
        registry: registered(
          phases: ['PHASE2', 'PHASE3'],
          allocation: 'RANDOMIZED',
        ),
      );
      expect(isRandomizedStudy(leadIn), isFalse);
      expect(trialPhases(leadIn), {1, 2});
      expect(isLaterTrial(leadIn), isFalse);
    });
  });

  group('round-3 subordinate clauses, interim, and restricted analyses', () {
    test('reads randomized phase 3 design from subordinate clauses', () {
      for (final text in [
        'At this interim analysis of the randomized phase 3 KESTREL trial, '
            '402 adults had been assigned by chance to zorvatinib or placebo.',
        'In the final analysis of the randomized phase 3 KESTREL trial, '
            '402 adults had been assigned by chance to zorvatinib or placebo.',
      ]) {
        final source = record(text: text);
        expect(isRandomizedStudy(source), isTrue, reason: text);
        expect(trialPhases(source), {3}, reason: text);
      }

      final other = record(
        text: 'We used the records of the phase 3 BETA trial.',
      );
      expect(isRandomizedStudy(other), isFalse);
      expect(trialPhases(other), isEmpty);
    });

    test('distinguishes restricted or early-cutoff analyses', () {
      for (final source in [
        record(
          title:
              'Subgroup analysis of older adults in the phase 3 KESTREL trial',
          text:
              'The KESTREL trial was a randomized phase 3 trial of 712 adults.',
        ),
        record(
          text:
              'The KESTREL trial was a randomized phase 3 trial of 712 adults. '
              'Here we report only the 118 patients aged 75 years and older.',
        ),
        record(
          text:
              'In this randomized phase 3 trial, 610 adults received '
              'zorvatinib or placebo. This analysis was post hoc and was '
              'limited to patients who remained on treatment for at least 6 '
              'months.',
        ),
        record(
          text:
              'The KESTREL trial is a randomized phase 3 trial. At this '
              'updated analysis at 40 percent of planned events, 402 adults '
              'had been assigned by chance.',
        ),
        record(
          text:
              'In this unplanned interim analysis of the randomized phase 3 '
              'KESTREL trial, 402 adults had been assigned by chance.',
        ),
      ]) {
        expect(
          isRestrictedOrExploratoryAnalysis(source),
          isTrue,
          reason: '${source.title} | ${source.text}',
        );
      }

      for (final source in [
        record(
          text:
              'At this prespecified interim analysis of the randomized phase 3 '
              'KESTREL trial, 402 adults had been assigned by chance.',
        ),
        record(
          text:
              'At this interim analysis at 65% of planned events, 402 adults '
              'had been assigned by chance.',
        ),
        record(
          text:
              'In this randomized phase 3 trial, 610 adults took zorvatinib. '
              'Results were consistent across prespecified subgroups.',
        ),
      ]) {
        expect(
          isRestrictedOrExploratoryAnalysis(source),
          isFalse,
          reason: source.text,
        );
      }
    });

    test('identifies interim analyses unless a final analysis is reported', () {
      expect(
        isInterimAnalysis(
          record(
            text:
                'At this prespecified interim analysis of the randomized '
                'phase 3 KESTREL trial, 402 adults had been assigned by chance.',
          ),
        ),
        isTrue,
      );
      expect(
        isInterimAnalysis(
          record(
            title: 'Zorvatinib in lung cancer: interim results',
            text: 'In this randomized phase 3 trial, 402 adults took part.',
          ),
        ),
        isTrue,
      );
      expect(
        isInterimAnalysis(
          record(
            text:
                'At the interim analysis, survival data were immature. At the '
                'final analysis of this randomized phase 3 trial, survival '
                'improved.',
          ),
        ),
        isFalse,
      );
      expect(
        isInterimAnalysis(
          record(
            title: 'Zorvatinib in lung cancer: final analysis',
            text: 'In this randomized phase 3 trial, 402 adults took part.',
          ),
        ),
        isFalse,
      );
    });
  });
}
