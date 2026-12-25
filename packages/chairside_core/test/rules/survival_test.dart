import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';

void main() {
  bool isRefused(String sentence, String source) => checkGrounding(
    quietStory(headline: sentence),
    record(text: 'Adults took drug A or drug B. $source'),
  ).any((finding) => finding.rule == RuleId.survivalClaimUnsupported);

  void expectAllRefused(List<String> sentences, String source) {
    for (final sentence in sentences) {
      expect(isRefused(sentence, source), isTrue, reason: sentence);
    }
  }

  void expectNoneRefused(List<String> sentences, String source) {
    for (final sentence in sentences) {
      expect(isRefused(sentence, source), isFalse, reason: sentence);
    }
  }

  const lived = 'People with lung cancer lived longer with drug A.';

  group('a source proves longer survival', () {
    test('with a mature, significant result', () {
      for (final source in [
        'Drug A significantly improved overall survival.',
        'Overall survival was significantly longer with drug A.',
        'Overall survival was longer with drug A (hazard ratio for death, '
            '0.78; 95% CI, 0.64 to 0.95; P=0.01).',
        'Median OS was 19.2 months versus 14.8 months (HR 0.78 [95% CI: 0.64, '
            '0.95]; p-value 0.0140).',
        'Overall survival, a key secondary end point tested in a prespecified '
            'hierarchy, was prolonged (hazard ratio, 0.70; P<0.001).',
        'At the final analysis, overall survival improved with drug A '
            '(HR 0\u00b771, 95% CI 0\u00b758\u20130\u00b787; p=0\u00b70009).',
        'The risk of death was 22% lower with drug A (P=0.003).',
      ]) {
        expect(isRefused(lived, source), isFalse, reason: source);
      }
    });

    test('and never with anything weaker', () {
      for (final source in [
        'Progression-free survival was significantly longer (P<0.001).',
        'Overall survival data were immature (hazard ratio, 0.78; P=0.01).',
        'A preliminary look showed improved overall survival (P=0.01).',
        'There was a trend toward longer overall survival (P=0.04).',
        'In an exploratory analysis, overall survival was longer (P=0.01).',
        'In the subgroup with high PD-L1, overall survival was longer '
            '(P=0.01).',
        'In a post hoc analysis, overall survival was longer (P=0.01).',
        'Overall survival was not significantly longer (P=0.21).',
        'Overall survival did not differ significantly between groups.',
        'Drug A did not improve overall survival (P=0.04).',
        'Overall survival was longer with drug A (hazard ratio, 0.90; '
            'P=0.21).',
        'The 8-year overall survival was 90.3% versus 83.2%.',
        'Results were consistent with longer overall survival (P=0.04).',
        'Overall survival was significantly shorter with drug A.',
        'No survival results were reported.',
        'Drug A was significantly better (hazard ratio for recurrence, new '
            'primary cancer, or death, 0.72; P=0.02).',
        'Metastasis, a second cancer, or death from any cause was '
            'significantly less common, a longer time free of all three '
            '(P=0.01).',
        'Drug A lowered the risk of progression, relapse, or death (P=0.01).',
        // Survival alone could be any kind of survival.
        'Survival was significantly longer with drug A (P=0.01).',
      ]) {
        expect(isRefused(lived, source), isTrue, reason: source);
      }
    });

    test('and a significant result elsewhere does not spill over', () {
      expect(
        isRefused(
          lived,
          'Sleep improved significantly (P=0.01). Overall survival was 19.2 '
          'months with drug A and 18.8 months with drug B.',
        ),
        isTrue,
      );
    });
  });

  group('a claim of longer survival', () {
    const weak =
        'Median overall survival was 2.5 months longer, which was not '
        'statistically significant (P=0.21). Survival data were immature.';

    test('counts when it says that people lived longer', () {
      expectAllRefused([
        'Drug A helped people live longer.',
        'People are living longer with drug A.',
        'People survived longer with drug A.',
        'People lived much longer with drug A.',
        'People lived better and longer with drug A.',
        'People stayed alive longer with drug A.',
        'Drug A kept people alive longer.',
        'Drug A could mean a longer life.',
        'Drug A helps people with lung cancer live longer lives.',
        'Drug A was better than no treatment, and people lived longer.',
        'Drug A did not cause hair loss, and it helped people live longer.',
        'People lived longer than those who did not take drug A.',
        'Compared with people who did not take it, they lived longer.',
        'People on drug A outlived the others.',
        'People who took drug A lived the longest.',
        'If given early, drug A helped people live longer.',
        'Drug A did not cause hair loss and helped people live longer.',
        'Drug A lengthened the time people lived.',
        'Time to death was longer with drug A.',
      ], weak);
    });

    test('counts with an amount of any form', () {
      expectAllRefused([
        'People lived 2.5 months longer with drug A.',
        'People lived about 2.5 months longer with drug A.',
        'People lived an average of 2.5 months longer with drug A.',
        'People lived a median of 2.5 months longer with drug A.',
        'People lived, on average, 2.5 months longer with drug A.',
        'People who took it lived, at the midpoint, 2.5 months longer.',
        'People lived nearly two and a half months longer with drug A.',
        'People lived 38% longer with drug A.',
        'People survived 38 percent longer with drug A.',
        'People lived twice as long with drug A.',
        'Drug A helped people live more than 2.5 months longer.',
        'Drug A kept people alive for 2.5 months longer.',
        'Drug A added months to their lives.',
        'Drug A added 2.5 months to survival.',
        'Drug A gave people 2.5 extra months of life.',
        'Drug A gave people 2.5 more months to live.',
        'Drug A gave people an extra 2.5 months.',
        'Drug A gave them, on average, 2.5 more months.',
        'Drug A gave people more time to live.',
        'Drug A bought people more time.',
      ], weak);
    });

    test('counts when it says that survival improved', () {
      expectAllRefused([
        'Drug A improved overall survival.',
        'Drug A extended lives.',
        'Drug A extended survival.',
        'Drug A lengthened survival.',
        'Drug A doubled survival.',
        'Drug A had a survival benefit.',
        'Drug A had a survival edge.',
        'Drug A improved sleep and survival.',
        'The gain in survival was 2.5 months.',
        'Drug A extended median survival by 2.5 months.',
        'Drug A increased median overall survival.',
        'Drug A led to higher survival rates.',
        'Drug A led to a higher chance of survival.',
        'Drug A raised the chance of survival.',
        'Drug A improved the odds of long-term survival.',
        'Drug A increased life expectancy.',
        'Survival improved with drug A.',
        'Survival was better with drug A.',
        'Survival was 2.5 months longer with drug A.',
        'Survival nearly doubled with drug A.',
        'Survival rates improved with drug A.',
        'Median survival was longer with drug A.',
        'Median survival rose from 14.8 to 19.2 months with drug A.',
        'Overall survival improved with drug A.',
        'Overall survival rates were higher with drug A.',
        'Survival in the group that took drug A was longer.',
        'Survival favored drug A.',
      ], weak);
    });

    test('counts when it says that more people were alive', () {
      expectAllRefused([
        'More people were alive with drug A.',
        'More people were still living after 5 years.',
        'More people survived with drug A.',
        'More adults lived at least 5 years with drug A.',
        'More people lived past 5 years with drug A.',
        'A larger share of people were alive at 5 years with drug A.',
        'At 5 years, more of the people who took drug A were alive.',
        'People were more likely to be alive with drug A.',
        'People were more likely to survive with drug A.',
        'Drug A kept more people alive.',
        'Drug A helped more people survive.',
        'Drug A increased the share of people who were alive at 5 years.',
        'The share of people alive at 5 years rose with drug A.',
        'The share of people alive at 5 years was higher with drug A.',
        'People had a better chance of being alive after 5 years.',
        'People had better odds of living past 5 years.',
        'More people reached 5 years with drug A.',
      ], weak);
    });

    test('counts when it says that fewer people died', () {
      expectAllRefused([
        'Drug A saved lives.',
        'Fewer people died with drug A.',
        'Fewer adults with cancer died with drug A.',
        'Fewer people taking drug A died.',
        'People were less likely to die with drug A.',
        'People on drug A were 22 percent less likely to die.',
        'People died less often with drug A.',
        'Drug A lowered the risk of death.',
        'Drug A lowered the death rate.',
        'Drug A lowered mortality.',
        'Drug A reduced deaths.',
        'Drug A cut deaths by 22 percent.',
        'Drug A cut the number of cancer deaths.',
        'Drug A delayed death.',
        'There were 22 percent fewer deaths with drug A.',
        'The risk of death was lower with drug A.',
        'The risk of death was 22 percent lower with drug A.',
        'The risk of dying dropped with drug A.',
        'The risk of dying fell by 22 percent with drug A.',
        'Death rates were lower with drug A.',
        'Deaths fell with drug A.',
        'Deaths were less common with drug A.',
        'Mortality was lower with drug A.',
        'The danger of dying shrank with drug A.',
        'Death came later with drug A.',
      ], weak);
    });
  });

  group('no claim of longer survival', () {
    const weak = 'Overall survival data were immature.';

    test('is made by saying that it is unknown or did not happen', () {
      expectNoneRefused([
        'It is not yet known whether people live longer.',
        'It is too early to know if people lived longer.',
        'It is too early to say that drug A helps people live longer.',
        'It is not clear whether drug A slows the cancer, eases pain, and '
            'helps people live longer.',
        'It is not clear if survival improved.',
        'It remains unknown whether fewer people die.',
        'Researchers do not know if it extends survival.',
        'Researchers do not know if drug A lowers the risk of death.',
        'The study has not yet shown if people live 2.5 months longer.',
        'The study did not show that people lived longer.',
        'The study was too small to show longer survival.',
        'There is no proof that people live longer.',
        'There was no clear survival benefit.',
        'There was no difference in deaths.',
        'No study has shown that drug A helps people live longer.',
        'None of the trials showed that people lived longer.',
        'Drug A did not help people live longer.',
        'Drug A did not, on average, help people live longer.',
        'Drug A did not lower the risk of death.',
        'Drug A failed to improve survival.',
        'The risk of death was not lower with drug A.',
        'Overall survival was not longer with drug A.',
        'Survival did not improve with drug A.',
        'Survival rates did not differ.',
        'Death rates were the same in both groups.',
        'Overall survival was about the same in both groups.',
        'Survival was similar, and sleep was better with drug A.',
        'Survival results will take longer to collect.',
        'Survival needs a longer study.',
        'The study has only 2 years of survival data.',
        'Living longer has not been proven.',
        'The gain in survival was not significant.',
        'Drug A improved symptoms, and overall survival was about the same.',
        'Shrinking tumors do not always lead to longer survival.',
        'More research is needed to see how long people survive.',
      ], weak);
    });

    test('is made by a result for the cancer and not for the person', () {
      expectNoneRefused([
        'People lived longer without their cancer growing.',
        'People lived 2.5 months longer without their cancer growing.',
        'More people were alive and free of cancer with drug A.',
        'More people were alive without their cancer growing.',
        'Drug A gave people 2.5 more months before the cancer grew.',
        'Drug A improved progression-free survival.',
        'Drug A improved survival without the cancer growing.',
        'Progression-free survival was longer with drug A.',
        'Disease-free survival rates were higher with drug A.',
        'The risk of the cancer growing or of death was lower with drug A.',
        'Drug A lowered the risk of relapse or death.',
        'Drug A lowered the risk of death or relapse.',
      ], weak);
    });

    test('is made by a sentence about something else', () {
      expectNoneRefused([
        'More people died with drug A.',
        'The risk of death was higher with drug A.',
        'A lower dose raised the risk of death.',
        'Three people died of side effects with drug A.',
        'Fewer people stopped early, and three people died.',
        'More than half of the people were alive at 5 years.',
        'People alive at 5 years had better sleep.',
        'More people now live with this cancer for years.',
        'People lived with fewer symptoms.',
        'People living with cancer took the pill for 3 months longer.',
        'People took drug A for two more months.',
        'More people living with cancer want this.',
        'More survivors slept better with drug A.',
        'Many people who survive cancer feel tired.',
        'Symptoms improved in survivors.',
        'Drug A improved quality of life.',
        'Drug A gave people more time between hospital visits.',
        'Cancer cells died faster with drug A.',
      ], weak);
    });
  });

  group('adversarial survival cases', () {
    test('PFS significance does not spill onto OS inside one sentence', () {
      const withFollowUp =
          'Overall survival was higher, at 26.0 months with zorvatinib versus '
          '24.0 months with placebo, and progression-free survival was '
          'significantly improved (hazard ratio 0.61, p=0.001). The survival '
          'difference itself was not tested.';
      const singleSentence =
          'Overall survival was higher, at 26.0 months with zorvatinib versus '
          '24.0 months with placebo, and progression-free survival was '
          'significantly improved (hazard ratio 0.61, p=0.001).';
      expect(isRefused(lived, withFollowUp), isTrue);
      expect(isRefused(lived, singleSentence), isTrue);
      expect(
        isRefused(
          lived,
          'Both progression-free survival and overall survival were '
          'significantly longer with drug A (P<0.001).',
        ),
        isFalse,
      );
      expect(
        isRefused(
          lived,
          'Overall survival was longer with drug A, and the gain was '
          'statistically significant (P=0.004).',
        ),
        isFalse,
      );
    });

    test('a subgroup limit in the preceding sentence vetoes OS proof', () {
      const subgroup =
          'Outcomes in the subgroup of patients whose tumors carried marker Q '
          'were as follows. Overall survival improved significantly in that '
          'group (hazard ratio 0.70, p=0.02), with median overall survival of '
          '30.1 months versus 21.4 months. No survival result was reported for '
          'patients without marker Q.';
      const exploratory =
          'In an exploratory analysis, results were as follows. Overall '
          'survival improved significantly in those patients (hazard ratio '
          '0.70, p=0.02).';
      expect(isRefused(lived, subgroup), isTrue);
      expect(isRefused(lived, exploratory), isTrue);
    });

    test('landmark alive percentages need proof or a caveat', () {
      const unproven =
          'Progression-free survival was significantly longer with zorvatinib '
          '(hazard ratio 0.66, p=0.01). At 3 years, 82 percent of the '
          'zorvatinib group and 71 percent of the placebo group were alive. '
          'No survival analysis was reported, and follow-up is continuing.';
      expect(
        isRefused(
          'At 3 years, 82 percent were alive with zorvatinib, compared with '
          '71 percent with placebo.',
          unproven,
        ),
        isTrue,
      );
      expect(
        isRefused(
          'At 3 years, 82 percent were alive and free of cancer with '
          'zorvatinib, compared with 71 percent with placebo.',
          unproven,
        ),
        isFalse,
      );
      expect(
        isRefused(
          'At 3 years, 82 percent were alive with zorvatinib and 71 percent '
          'with placebo, though it is not yet known whether people live '
          'longer.',
          unproven,
        ),
        isFalse,
      );
      expect(
        isRefused(
          'At 2 years, 42 percent were alive with drug A versus 28 percent '
              'with drug B.',
          'Overall survival was significantly longer with drug A (P=0.01).',
        ),
        isFalse,
      );
    });

    test('fewer deaths than placebo need proof, harms stay allowed', () {
      const unproven =
          'Deaths occurred in 12 of 210 patients on zorvatinib and 19 of 205 '
          'patients on placebo during the treatment period. The trial was not '
          'powered for mortality, and no survival analysis was reported.';
      expect(
        isRefused(
          '12 people died on zorvatinib, and 19 died on placebo.',
          unproven,
        ),
        isTrue,
      );
      expect(
        isRefused(
          '19 people died on zorvatinib, and 12 died on placebo.',
          unproven,
        ),
        isFalse,
      );
      expect(isRefused('12 people died during treatment.', unproven), isFalse);
      expect(
        isRefused(
          '12 people died on zorvatinib and 19 on placebo, though the trial '
          'was not powered to compare deaths.',
          unproven,
        ),
        isFalse,
      );
    });

    test('life-extension euphemisms in glossary definitions are refused', () {
      final findings = checkGrounding(
        quietStory(
          glossary: const [
            GlossaryItem(
              term: 'Zorvatinib',
              definition:
                  'A study medicine that gives people more birthdays and more '
                  'family milestones after treatment.',
            ),
          ],
        ),
        record(),
      );
      expect(
        findings.map((finding) => finding.rule),
        contains(RuleId.survivalClaimUnsupported),
      );
    });

    test('a 95 percent CI below one proves overall survival', () {
      expect(
        isRefused(
          lived,
          'Overall survival was longer with zorvatinib, with a median of 31.2 '
          'months versus 24.6 months (hazard ratio 0.71, 95 percent confidence '
          'interval 0.56 to 0.90). Follow-up was complete, with a median of '
          '48 months.',
        ),
        isFalse,
      );
      expect(
        isRefused(
          lived,
          'Overall survival was longer with zorvatinib (hazard ratio 0.71, 90 '
          'percent confidence interval 0.56 to 0.90).',
        ),
        isTrue,
      );
      expect(
        isRefused(
          lived,
          'Overall survival was longer with zorvatinib (hazard ratio 0.85, 95 '
          'percent confidence interval 0.60 to 1.04).',
        ),
        isTrue,
      );
    });

    test('an earlier immature look does not veto a final analysis', () {
      expect(
        isRefused(
          lived,
          'Overall survival data were immature at the first planned look, in '
          '2024. At the final analysis, overall survival was significantly '
          'longer with zorvatinib (hazard ratio 0.72, p=0.003), with a median '
          'of 33.0 months versus 25.1 months and a median follow-up of 52 '
          'months.',
        ),
        isFalse,
      );
      expect(
        isRefused(
          lived,
          'Overall survival was significantly longer with zorvatinib (hazard '
          'ratio 0.72, p=0.003). However, overall survival data were immature.',
        ),
        isTrue,
      );
      expect(
        isRefused(
          lived,
          'At the first planned look, overall survival data were immature '
          '(hazard ratio 0.72, p=0.003).',
        ),
        isTrue,
      );
    });

    test('noninferiority and worse survival are never proof of longer life', () {
      expect(
        isRefused(
          'People with lung cancer lived longer when they got zanquorimab as '
              'an injection.',
          'The injection was noninferior to the infusion for overall survival '
              '(hazard ratio for death, 0.97; 95% CI, 0.84 to 1.12; P<0.001 for '
              'noninferiority).',
        ),
        isTrue,
      );
      expect(
        isRefused(
          'People with ovarian cancer lived longer when they took brindoparib '
              'after chemotherapy.',
          'Overall survival at 3 years was significantly lower with '
              'brindoparib than with placebo (61% versus 72%; P=0.02).',
        ),
        isTrue,
      );
      expect(
        isRefused(
          lived,
          'Mortality was significantly higher with brindoparib (P=0.02).',
        ),
        isTrue,
      );
    });

    test('shared-verb PFS CI cannot prove a crossing OS CI', () {
      expect(
        isRefused(
          'People with advanced kidney cancer lived longer with quenlivatinib.',
          'Overall survival data were immature at the first planned analysis '
              'in 2024. At the final analysis, hazard ratios favored quenlivatinib '
              'for progression-free survival (0.61; 95% CI, 0.50 to 0.75) and '
              'overall survival (0.93; 95% CI, 0.78 to 1.11).',
        ),
        isTrue,
      );
    });

    test('a failed full population blocks a positive marker subset', () {
      expect(
        isRefused(
          'People with advanced lung cancer lived longer when zanquorimab was '
              'added to halvotaxel.',
          'In the full trial population, overall survival did not differ '
              'significantly between the groups (hazard ratio for death, 0.94; '
              '95% CI, 0.80 to 1.10; P=0.44). Among the 118 patients whose tumors '
              'carried marker Q, overall survival was significantly longer with '
              'zanquorimab (hazard ratio for death, 0.68; P=0.01).',
        ),
        isTrue,
      );
      expect(
        isRefused(
          lived,
          'In the full trial population, overall survival was significantly '
          'longer with zanquorimab (hazard ratio, 0.70; P=0.002), though it '
          'did not differ in the marker-negative subgroup (P=0.60).',
        ),
        isFalse,
      );
    });

    test('unrelated no-difference phrases and count pairs still trigger', () {
      const immature =
          'At 3 years, 82% of the quenlivatinib group and 71% of the placebo '
          'group were alive. Deaths occurred in 12 of 210 patients on '
          'quenlivatinib and 19 of 205 on placebo. Overall survival data were '
          'immature.';
      expect(
        isRefused(
          'At 3 years, 82 percent of people on quenlivatinib and 71 percent '
          'on placebo were alive, with no difference in serious side effects.',
          immature,
        ),
        isTrue,
      );
      expect(
        isRefused(
          'During treatment, 12 of 210 people on quenlivatinib died, compared '
          'with 19 of 205 on placebo.',
          immature,
        ),
        isTrue,
      );
    });

    test('a leading concession does not excuse a survival claim', () {
      expect(
        isRefused(
          'Although it is not yet known who benefits most, people lived '
              'longer with zanquorimab.',
          'Overall survival data were immature.',
        ),
        isTrue,
      );
    });

    test(
      'clause-boundary mention slicing isolates endpoints across breaks',
      () {
        expect(
          isRefused(
            lived,
            'Progression-free survival was significantly longer (P<0.001); '
            'overall survival data were immature.',
          ),
          isTrue,
        );
        expect(
          isRefused(
            lived,
            'Progression-free survival did not differ significantly (P=0.40); '
            'overall survival was significantly longer (P=0.01).',
          ),
          isFalse,
        );
        expect(
          isRefused(
            lived,
            'Median progression-free survival was 12.1 months (P<0.001) and '
            'median overall survival was 24.0 months (P=0.35).',
          ),
          isTrue,
        );
        expect(
          isRefused(
            lived,
            'At 3 years, 84% of patients were alive and cancer-free (P=0.002).',
          ),
          isTrue,
        );
      },
    );

    test('provesLongerSurvival ignores registry metadata', () {
      final withRegistry =
          record(
            title: 'Zelvorafine in colon cancer',
            text: 'Median progression-free survival was 19.2 months (P=0.01).',
          ).withRegistry(
            const TrialRegistryRecord(
              nct: 'NCT01234567',
              status: 'COMPLETED',
              phases: ['PHASE3'],
              allocation: 'RANDOMIZED',
              enrollment: 400,
              title: 'Overall survival significantly improved (P=0.001)',
            ),
          );
      expect(provesLongerSurvival(withRegistry), isFalse);
      expect(
        checkDraft(
          quietStory(headline: lived),
          withRegistry,
        ).any((f) => f.rule == RuleId.survivalClaimUnsupported),
        isTrue,
      );
    });
  });
}
