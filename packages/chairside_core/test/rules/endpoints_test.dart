import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';
import '../support/rule_sources.dart';

Set<RuleId> rulesFor(String sentence, SourceRecord source) => {
  for (final finding in checkEndpoints(
    quietStory(howItWorks: sentence),
    source,
  ))
    finding.rule,
};

void main() {
  void accepts(String sentence, SourceRecord source) =>
      expect(rulesFor(sentence, source), isEmpty, reason: sentence);

  void rejects(String sentence, SourceRecord source) => expect(
    rulesFor(sentence, source),
    contains(RuleId.endpointMismatch),
    reason: sentence,
  );

  group('endpointOf', () {
    void reads(Endpoint? endpoint, List<String> phrases) {
      for (final phrase in phrases) {
        expect(endpointOf(phrase), endpoint, reason: phrase);
      }
    }

    test('time before the cancer grew is progression-free survival', () {
      reads(Endpoint.progressionFree, [
        'progression-free survival',
        'median PFS',
        'the cancer stayed in check',
        'time before the cancer grew or spread',
        'people lived without the cancer getting worse',
        'alive without their disease progressing',
        'alive and free of disease progression',
        'free from progression',
        'the cancer had not grown or spread',
        'hazard ratio for progression or death',
        'disease progression or death from any cause',
        'hazard ratio for progression, relapse, or death',
      ]);
    });

    test('time before the cancer came back is event-free survival', () {
      reads(Endpoint.eventFree, [
        'disease-free survival',
        'invasive disease\u2013free survival',
        'event-free survival',
        'relapse-free survival',
        'recurrence-free survival',
        'metastasis-free survival',
        'alive and cancer-free',
        'alive and free of cancer',
        'alive and still free from their disease',
        'alive without cancer',
        'alive and without any sign of cancer',
        'free of cancer',
        'the cancer stayed away',
        'the cancer had not come back',
        'without the cancer returning',
        'hazard ratio for recurrence or death',
        'hazard ratio for disease recurrence, new primary cancer, or death',
        'invasive disease, a second primary cancer, or death from any cause',
        'metastasis or death',
      ]);
    });

    test('how long people lived is overall survival', () {
      reads(Endpoint.overallSurvival, [
        'overall survival',
        'median OS',
        'people lived longer',
        'were still alive',
        'hazard ratio for death',
        'the risk of dying',
        'survival was better',
        'the survival rate',
        'were still living',
        'life expectancy',
      ]);
      reads(null, ['survival without', 'still living with cancer']);
    });

    test('tumor shrinkage is response', () {
      reads(Endpoint.response, [
        'objective response rate',
        'overall remission rate',
        'tumors shrank',
        'the cancer shrank',
        'a partial response',
        'most people responded',
      ]);
    });

    test('cancer that can no longer be seen is a complete response', () {
      reads(Endpoint.completeResponse, [
        'a complete response',
        'pathological complete response',
        'the pCR rate',
        'went into remission',
        'the cancer was gone',
        'the tumors disappeared',
        'no sign of cancer on scans',
        'no detectable cancer',
      ]);
    });

    test('harms are safety', () {
      reads(Endpoint.safety, [
        'adverse events',
        'serious side effects',
        'stopped because of side effects',
      ]);
    });

    test('other text has no endpoint', () {
      reads(null, ['people slept better', 'they live in Oregon', '']);
    });
  });

  test('the reference story keeps every number with its outcome', () {
    expect(checkEndpoints(lungStory(), lungTrial), isEmpty);
  });

  test('progression numbers can never be framed as living longer', () {
    rejects('People lived 9.6 months with both drugs.', lungTrial);
    rejects('Overall survival was 9.6 months.', lungTrial);
    rejects('People lived at least 5.4 months on docetaxel.', lungTrial);
    rejects('Survival was 9.6 months with both drugs.', lungTrial);
    rejects('Life expectancy was 9.6 months.', lungTrial);
    rejects('Half of the people died after 9.6 months.', lungTrial);
    accepts('People lived 19.2 months with both drugs.', lungTrial);
    accepts('Survival overall was not compared here.', lungTrial);
  });

  test('survival numbers can never be framed as control', () {
    rejects('The cancer stayed in check for 19.2 months.', lungTrial);
    accepts('The cancer stayed in check for 9.6 months.', lungTrial);
  });

  test('shrinking is never reported as gone', () {
    final source = record(
      text:
          'An overall response was seen in 95% of adults, and a complete '
          'response in 61%.',
    );
    rejects('The cancer was gone in 95% of people.', source);
    rejects('In 95% of people, scans showed no sign of cancer.', source);
    rejects('In 95% of people, no cancer was left.', source);
    rejects('Scans found no cancer in 95% of people.', source);
    accepts('The cancer was gone in 61% of people.', source);
    accepts('The cancer shrank in 95% of people.', source);
    accepts('The cancer shrank or was gone in 61% of people.', source);
  });

  test('rates stay with their outcome', () {
    accepts('Tumors shrank in 48 percent and 29 percent.', lungTrial);
    rejects('Serious side effects reached 48 percent.', lungTrial);
    accepts('Serious side effects reached 52 percent.', lungTrial);
    rejects('Tumors shrank in 52 percent.', lungTrial);
    rejects('After one year, 48 percent were still alive.', lungTrial);
  });

  test('follow-up time is not an outcome', () {
    rejects('People lived a median of 21.4 months.', lungTrial);
    accepts('After 21.4 months, more people were still alive.', lungTrial);
    accepts('Doctors followed people for 21.4 months.', lungTrial);
  });

  test('treatment time is not an outcome', () {
    accepts(
      'People who took norvatinib for 12 months were more often cancer-free.',
      immatureTrial,
    );
    accepts('A 12-month course left more people cancer-free.', immatureTrial);
  });

  test('time points match the outcome they were measured at', () {
    accepts(
      'At 3 years, 78.1 percent were alive and cancer-free, compared with '
      '69.4 percent on placebo.',
      immatureTrial,
    );
    rejects('At 3 years, 78.1 percent were still alive.', immatureTrial);
  });

  test('alive and free of cancer is one outcome and not two', () {
    accepts(
      'At 3 years, 78.1 percent were alive and free of cancer.',
      immatureTrial,
    );
    final source = record(text: 'The 5-year overall survival was 61%.');
    rejects('After 5 years, 61 percent were alive and cancer-free.', source);
    rejects('After 5 years, 61 percent were alive and free of cancer.', source);
    rejects('After 5 years, 61 percent were alive without cancer.', source);
  });

  test('a list of outcomes shares its numbers', () {
    final source = record(
      text:
          'Median progression-free survival and overall survival were 9.6 and '
          '19.2 months. The 5-year overall survival was 61%.',
    );
    accepts('The cancer stayed in check for 9.6 months.', source);
    accepts('People lived 19.2 months.', source);
    accepts('After 5 years, 61 percent were still alive.', source);
    rejects('The cancer stayed in check in 61 percent.', source);
  });

  test('clauses in one sentence are judged one at a time', () {
    accepts(
      'The cancer stayed in check for 9.6 months, and people lived 19.2 '
      'months.',
      lungTrial,
    );
    rejects(
      'The cancer stayed in check for 19.2 months, and people lived 9.6 '
      'months.',
      lungTrial,
    );
  });

  group('round-2 adversarial endpoint cases', () {
    test('present-tense live with duration means overall survival', () {
      rejects(
        'People on both drugs live a median of 9.6 months, compared with 5.4 '
        'months on halvotaxel alone.',
        lungTrial,
      );
      expect(endpointOf('they live in Oregon'), isNull);
      expect(endpointOf('people who live alone'), isNull);
    });

    test('delayed the growth means progression-free survival', () {
      expect(
        endpointOf(
          'Quenlivatinib delayed the growth of advanced liver cancer in a '
          'large trial.',
        ),
        Endpoint.progressionFree,
      );
    });

    test('numbers in a second clause keep their own outcome', () {
      final source = record(
        text:
            'Median progression-free survival was 9.6 months with zanquorimab '
            'and 5.4 months with placebo, and 48% and 29% of patients had an '
            'objective response.',
      );
      accepts(
        'Tumors shrank in 48 percent of people on zanquorimab, compared with '
        '29 percent on placebo.',
        source,
      );
      rejects(
        'The cancer stayed in check in 48 percent of people on zanquorimab.',
        source,
      );
    });
  });

  group('sourceOutcomes', () {
    test('indexes direct quantity keys by outcome', () {
      final source = record(
        title: '',
        text:
            'Median progression-free survival was 9.6 months. '
            'An objective response was seen in 48% of patients.',
      );
      final outcomes = sourceOutcomes(source);
      expect(outcomes['9.6|month'], {Endpoint.progressionFree});
      expect(outcomes['48|%'], {Endpoint.response});
    });

    test(
      'indexes inherited quantities under both direct and unitless keys',
      () {
        final source = record(
          title: '',
          text: 'Median progression-free survival was 9.6 and 5.4 months.',
        );
        final outcomes = sourceOutcomes(source);
        expect(outcomes['9.6|month'], {Endpoint.progressionFree});
        expect(outcomes['9.6|'], {Endpoint.progressionFree});
        expect(outcomes['5.4|month'], {Endpoint.progressionFree});
        expect(outcomes.containsKey('5.4|'), isFalse);
      },
    );

    test('merges endpoint sets when a value repeats across outcomes', () {
      final source = record(
        title: '',
        text:
            'Median progression-free survival was 9.6 and 5.4 months. '
            'Median overall survival was 9.6 and 7.2 months.',
      );
      final outcomes = sourceOutcomes(source);
      expect(outcomes['9.6|month'], {
        Endpoint.progressionFree,
        Endpoint.overallSurvival,
      });
      expect(outcomes['9.6|'], {
        Endpoint.progressionFree,
        Endpoint.overallSurvival,
      });
    });

    test('records no outcomes for empty source text', () {
      final source = record(title: '', text: '');
      final outcomes = sourceOutcomes(source);
      expect(outcomes.values.every((endpoints) => endpoints.isEmpty), isTrue);
      expect(outcomes.keys, {'10|', '2027|'});
    });
  });

  group('endpointMentions optional-prefix and precedence regressions', () {
    List<(Endpoint, String)> mentionsOf(String sentence) {
      final normalized = normalizedPhrase(sentence);
      return [
        for (final mention in endpointMentions(normalized))
          (mention.endpoint, normalized.substring(mention.start, mention.end)),
      ];
    }

    test('optional prefixes keep full span and suppress death/alive overlaps', () {
      expect(
        mentionsOf('Hazard ratio for disease progression or death was 0.70.'),
        [
          (
            Endpoint.progressionFree,
            'Hazard ratio for disease progression or death',
          ),
        ],
      );
      expect(
        mentionsOf('Disease progression or death from any cause occurred.'),
        [
          (
            Endpoint.progressionFree,
            'Disease progression or death from any cause',
          ),
        ],
      );
      expect(
        mentionsOf(
          'Progression occurred in 12% and disease progression rates fell.',
        ),
        [
          (Endpoint.progressionFree, 'Progression occurred'),
          (Endpoint.progressionFree, 'disease progression rates'),
        ],
      );
      expect(mentionsOf('Patients were alive and still free of progression.'), [
        (Endpoint.progressionFree, 'alive and still free of progression'),
      ]);
      expect(
        mentionsOf('Patients were still free from progression at 2 years.'),
        [(Endpoint.progressionFree, 'still free from progression')],
      );
      expect(
        mentionsOf(
          'Hazard ratio for disease recurrence, new primary cancer, or death was 0.65.',
        ),
        [
          (
            Endpoint.eventFree,
            'Hazard ratio for disease recurrence, new primary cancer, or death',
          ),
        ],
      );
      expect(
        mentionsOf(
          'At 3 years, 81% were alive and still free of any sign of cancer.',
        ),
        [(Endpoint.eventFree, 'alive and still free of any sign of cancer')],
      );
      expect(
        mentionsOf(
          'Invasive disease-free survival and distant metastasis-free survival improved.',
        ),
        [
          (Endpoint.eventFree, 'Invasive disease-free survival'),
          (Endpoint.eventFree, 'distant metastasis-free survival'),
        ],
      );
      expect(mentionsOf('Pathological complete tumor response rate was 42%.'), [
        (
          Endpoint.completeResponse,
          'Pathological complete tumor response rate',
        ),
      ]);
      expect(mentionsOf('Complete metabolic remission was achieved in 30%.'), [
        (Endpoint.completeResponse, 'Complete metabolic remission'),
      ]);
    });

    test('preserves reading order across multiple endpoints', () {
      expect(
        mentionsOf(
          'Pathological complete response was 24%, invasive disease-free '
          'survival was 81%, and overall survival was 90%.',
        ),
        [
          (Endpoint.completeResponse, 'Pathological complete response'),
          (Endpoint.eventFree, 'invasive disease-free survival'),
          (Endpoint.overallSurvival, 'overall survival'),
        ],
      );
    });
  });
}
