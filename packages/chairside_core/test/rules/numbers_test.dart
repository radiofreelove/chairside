import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';
import '../support/rule_sources.dart';

/// The numbers in [story] that [source] does not contain.
List<String> missing(String story, String source) => [
  for (final finding in checkNumbers(
    quietStory(howItWorks: story),
    record(title: 'A study', text: source),
  ))
    if (finding.rule == RuleId.numberNotInSource) finding.excerpt!,
];

void main() {
  void grounded(String story, String source) =>
      expect(missing(story, source), isEmpty, reason: '"$story" / "$source"');

  void ungrounded(String story, String source, [Object? excerpt]) => expect(
    missing(story, source),
    excerpt == null ? isNotEmpty : [excerpt],
    reason: '"$story" / "$source"',
  );

  test('the reference story is fully grounded', () {
    expect(checkNumbers(lungStory(), lungTrial), isEmpty);
  });

  test('counts match whatever noun follows them', () {
    grounded('It enrolled 604 adults.', '604 patients were enrolled.');
    grounded('It enrolled 1,234 adults.', '1234 patients were enrolled.');
    grounded('It enrolled 1,234 adults.', '1\u2009234 patients enrolled.');
    ungrounded('It enrolled 605 adults.', '604 patients enrolled.', '605');
    ungrounded('It enrolled about 600 adults.', '604 patients enrolled.');
  });

  test('percentages match in any notation', () {
    for (final source in [
      'Response was 74%.',
      'Response was 74.0%.',
      'Response was 74 per cent.',
      'Response was 74 %.',
      'Seventy-four percent responded.',
      'Response was 74 vs 45%.',
      'Response was 74 and 45 percent, respectively.',
      'Response was 74%-80%.',
    ]) {
      grounded('It helped 74 percent.', source);
    }
    ungrounded('It helped 74 percent.', '74 patients responded.');
    ungrounded('It helped 74 people.', 'Response was 74%.');
    ungrounded('It helped 74 percent.', 'Response was 7.4%.');
  });

  test('decimals match in any notation', () {
    grounded('The ratio was 0.49.', 'HR 0·49');
    grounded('The ratio was 0.5.', 'HR .50');
    grounded('The ratio was 0.50.', 'HR 0.5');
    ungrounded('The ratio was 0.4.', 'HR 0·49');
  });

  test('durations keep their unit', () {
    for (final source in [
      'Survival was 9.6 months.',
      'Survival was 9.6 mo.',
      'Survival was 9.6 and 5.4 months.',
      'Survival was 9.6 vs 5.4 months.',
      'Survival was 9.6 versus 5.4 months.',
      'Survival ranged from 9.6 to 12.1 months.',
    ]) {
      grounded('It lasted 9.6 months.', source);
    }
    grounded('It lasted 12 months.', 'It lasted twelve months.');
    grounded('It lasted three months.', 'It was a 3-month course.');
    grounded('Five years later, most were well.', '5-year follow-up');
    grounded('At 24 weeks, sleep improved.', 'At week 24, sleep improved.');
    grounded('It was given every 3 weeks.', 'given every three weeks');
    ungrounded('It lasted 12 weeks.', 'It lasted 12 months.', '12 weeks');
    ungrounded('It lasted 1 year.', 'It lasted 12 months.', '1 year');
    ungrounded('It lasted 19 months.', 'It lasted 19.2 months.', '19 months');
  });

  test('percentage points are not percentages', () {
    grounded(
      'The difference was 6.4 percentage points.',
      'difference, 6.4 percentage points',
    );
    ungrounded('It helped 6.4 percent.', 'difference, 6.4 percentage points');
  });

  test('phases, stages, and grades match in Roman or Arabic numerals', () {
    grounded('This was a phase 3 trial.', 'A phase III trial');
    grounded('This was a phase 3 trial.', 'A phase-3 trial');
    grounded('This was a phase 3 trial.', 'A phase 3b trial');
    grounded('This was a phase 2 trial.', 'A phase I/II trial');
    grounded('This was a phase 2 trial.', 'A phase 2/3 trial');
    grounded('They had stage 4 cancer.', 'stage IV disease');
    grounded('They had stage 3 or 4 cancer.', 'stage III-IV disease');
    grounded('They had stage 3 or 4 cancer.', 'stages IIIB and IVA');
    grounded('Grade 3 or 4 effects were rare.', 'grade 3 or 4 events');
    ungrounded('This was a phase 3 trial.', 'A phase II trial', 'phase 3');
    ungrounded('This was a phase 3 trial.', '3 patients', 'phase 3');
    ungrounded('They had stage 2 cancer.', 'stage III disease', 'stage 2');
  });

  test('confidence intervals never support a claim', () {
    const source = 'hazard ratio, 0.62; 95% CI, 0.51 to 0.76; P<0.001';
    ungrounded('It helped 95 percent.', source);
    ungrounded('The ratio was 0.51.', source);
    grounded('The ratio was 0.62.', source);
    for (final interval in [
      '95% confidence interval [CI], 0.51-0.76',
      '95% CI: 0.51, 0.76',
      '(95% CI 0·51–0·76)',
      '95% CI = 0.51 to 0.76',
      '97.5% CI, 0.51 to 0.76',
    ]) {
      ungrounded('The ratio was 0.76.', interval);
    }
  });

  test('an interval in a story must match the source interval', () {
    const source = 'hazard ratio, 0.62; 95% CI, 0.51 to 0.76';
    grounded('The ratio was 0.62 (95% CI, 0.51 to 0.76).', source);
    ungrounded('The ratio was 0.62 (95% CI, 0.51 to 0.79).', source);
  });

  test('gene, protein, and medicine names are not numbers', () {
    grounded(
      'It tested BRCA1, HER2, CDK4/6, PD-L1, 5-FU, KRAS G12C, CD19, IL-2, '
          'COVID-19, Ki-67, 177Lu, T790M, and 5-fluorouracil.',
      'No numbers here.',
    );
    ungrounded('It helped 19 people.', 'CD19 was measured.');
    ungrounded('It helped 5 people.', '5-FU was given.');
  });

  test('ordinary small words are not claims', () {
    grounded(
      'One group took two drugs. The other two groups took one. Both groups '
          'had a second visit, and one of the clinics closed for the first time.',
      'No numbers here.',
    );
  });

  test('number words are claims when they count something', () {
    grounded('Two people died.', '2 patients died.');
    ungrounded('Two people died.', '3 patients died.');
    ungrounded('It lasted two years.', 'It lasted three years.');
    ungrounded('It compared three groups.', 'No numbers here.');
    grounded(
      'It enrolled three hundred eighty people.',
      'It enrolled 380 patients.',
    );
    ungrounded('Hundreds of people took part.', 'It enrolled 380 patients.');
  });

  test('half may describe a median or a rate of 50 percent', () {
    grounded(
      'Half of the people lived at least 19.2 months.',
      'Median overall survival was 19.2 months.',
    );
    grounded('About half of patients responded.', 'Response was 50%.');
    grounded('Half of patients responded.', 'Half of patients responded.');
    ungrounded('Half of patients responded.', 'Response was 48%.');
    ungrounded(
      'Half of patients responded.',
      'Median age was 61 years. Response was 21%.',
    );
    ungrounded(
      'Half of the people who took it had tumors that shrank.',
      'Median survival was 19.2 months. Tumors shrank in 21% of patients.',
    );
    ungrounded(
      'Half of the people had less pain after 6 weeks.',
      'At 6 weeks, pain eased in 31%. Median follow-up was 12 months.',
    );
    grounded(
      'Half of the people were 61 or older.',
      'The median age was 61 years.',
    );
    ungrounded('It cut the risk in half.', 'Median survival was 19 months.');
  });

  test('half may explain what a median is', () {
    const meaning = 'The middle value: half are higher and half are lower.';
    grounded(meaning, 'Median survival was 19.2 months.');
    ungrounded(meaning, 'Survival was 19.2 months.');
  });

  test('half may describe two groups of the same size', () {
    const split = 'Patients were randomly assigned (1:1) to drug A or placebo.';
    for (final sentence in [
      'Half of the people took drug A.',
      'Half got drug A, and the other half got a placebo.',
      'Half of them were given drug A.',
      'By chance, half of the adults were assigned to drug A.',
      'Half of the women joined an exercise program.',
    ]) {
      grounded(sentence, split);
    }
    ungrounded('Half of the people felt better.', split);
    ungrounded('Tumors shrank in half of the people.', split);
    ungrounded('Half of the people had side effects.', split);
  });

  test('fractions, odds, and multiples are never worked out', () {
    ungrounded('It helped 1 in 4 people.', 'Response was 25%.');
    ungrounded('It helped 1 in 4 people.', '1 patient and 4 nurses');
    grounded('It helped 1 in 4 people.', 'One in four responded.');
    ungrounded('It helped a third of people.', 'Response was 33%.');
    grounded('It helped a third of people.', 'One third responded.');
    ungrounded('They were twice as likely to sleep.', '40% and 20% slept.');
    grounded('They were twice as likely to sleep.', 'a two-fold increase');
    grounded('It helped 48 of 95 women.', '48 of 95 women (50.5%)');
    grounded('It helped 48 of 95 women.', '48/95 (50.5%)');
    grounded('It helped 48 out of 95 women.', '48 of 95 women');
    ungrounded('It helped 47 of 95 women.', '48 of 95 women, 0 of 47');
  });

  test('a rate per thousand is a count out of a thousand', () {
    const review =
        'Where 728 per 1000 would develop sores, cooling would reduce this to '
        '444 (95% CI 379 to 524).';
    grounded('It affects 728 of 1,000 people.', review);
    grounded('It affects 728 of every 1,000 people.', review);
    grounded('It affects 728 per 1,000 people.', '728 of 1000 people');
    grounded('With cooling it would affect 444 of 1,000 people.', review);
    ungrounded('It affects 379 of 1,000 people.', review);
    ungrounded(
      'It affects 444 of 1,000 people.',
      'It affects 728 per 1000 people. We studied 444 people.',
    );
    ungrounded(
      'It affects 3.2 of 100 people.',
      'The rate was 3.2 per 100 person-years.',
    );
    ungrounded('It affects 3 of 2 people.', 'They came 3 per 2 weeks.');
  });

  test('ages match with or without the word years', () {
    grounded('It enrolled people 65 and older.', 'aged 65 years or older');
    grounded('It enrolled people aged 65 or older.', 'aged ≥65 years');
    grounded('It enrolled people 18 to 75.', 'aged 18 to 75 years');
    ungrounded('It enrolled people 70 and older.', 'aged 65 years or older');
  });

  test('the publication date and the registry record count as sources', () {
    final source = record(
      title: 'A study',
      text: 'No numbers here.',
      registry: const TrialRegistryRecord(
        nct: 'NCT05550604',
        status: 'COMPLETED',
        phases: ['PHASE3'],
        allocation: 'RANDOMIZED',
        masking: 'DOUBLE',
        enrollment: 604,
      ),
    );
    expect(
      checkNumbers(
        quietStory(
          howItWorks:
              'This phase 3 trial enrolled 604 people. It was published on '
              'January 10, 2027.',
        ),
        source,
      ),
      isEmpty,
    );
  });

  test('every field is checked', () {
    final source = record(text: 'No numbers here.');
    const wrong = 'It helped 88 people.';
    final drafts = {
      'headline': quietStory(headline: wrong),
      'why_it_matters': quietStory(whyItMatters: wrong),
      'key_takeaways[0].text': quietStory(
        keyTakeaways: const [Takeaway(label: 'The catch', text: wrong)],
      ),
      'how_it_works': quietStory(howItWorks: wrong),
      'whats_missing': quietStory(whatsMissing: wrong),
      'glossary[0].definition': quietStory(
        glossary: const [GlossaryItem(term: 'x', definition: wrong)],
      ),
      'badge': quietStory(badge: 'Phase 2 trial · Symptoms'),
    };
    drafts.forEach((field, draft) {
      expect(checkNumbers(draft, source).single.field, field, reason: field);
    });
  });

  group('round-2 adversarial number cases', () {
    test('cut in half needs a 50 percent reduction, not any 50 percent', () {
      const eligibility =
          'Patients had marker Q on at least 50% of cells. '
          'The hazard ratio for progression was 0.84.';
      ungrounded(
        'Adding zanquorimab cut the risk of the cancer growing in half.',
        eligibility,
      );
      grounded(
        'Adding zanquorimab cut the risk of the cancer growing in half.',
        'The hazard ratio for progression was 0.50.',
      );
      grounded(
        'Adding zanquorimab cut the risk of the cancer growing in half.',
        'Zanquorimab lowered the risk of progression by 50%.',
      );
      grounded(
        'Adding zanquorimab cut the risk of the cancer growing in half.',
        'Zanquorimab cut the risk of progression in half.',
      );
    });

    test('negative changes cannot turn into positive gains', () {
      const source =
          'The mean change in quality-of-life score was \u22128.4 points '
          'with quenlivatinib and \u22121.2 points with placebo.';
      ungrounded(
        'After 12 weeks, quality-of-life scores rose 8.4 points with '
        'quenlivatinib and 1.2 points with placebo.',
        source,
      );
      grounded(
        'Quality-of-life scores changed by -8.4 points with '
        'quenlivatinib and -1.2 points with placebo.',
        source,
      );
      grounded(
        'Quality-of-life scores fell by 8.4 points with '
        'quenlivatinib and 1.2 points with placebo.',
        source,
      );
      ungrounded(
        'Quality-of-life scores fell by 8.4 points with quenlivatinib and '
            'rose 1.2 points with placebo.',
        source,
        '1.2 points',
      );
    });

    test('criteria version numbers like RECIST 1.1 are not hazard ratios', () {
      const source =
          'Hazard Ratio for Progression-free Survival (PFS) Per RECIST 1.1: '
          '0.64 (95% CI, 0.50 to 0.82).';
      expect(relativeRatiosIn(source), [0.64]);
      grounded('The risk was 36 percent lower.', source);
      ungrounded('The risk was 10 percent higher.', source);
    });
  });

  group('parseQuantities scanner split parity', () {
    List<String> keys(String text) => [
      for (final q in parseQuantities(normalizeClinicalText(text))) q.key,
    ];

    test('parses compound word numbers', () {
      expect(
        keys(
          'It enrolled three hundred eighty people and a hundred and twenty '
          'thousand adults.',
        ),
        ['380|', '120000|'],
      );
      expect(
        keys('Two thousand, four hundred and fifty-six patients took part.'),
        ['2456|'],
      );
      expect(keys('Twenty-four percent responded.'), ['24|%']);
    });

    test('parses all four pair forms including word numbers', () {
      expect(keys('48 out of 95 women responded.'), ['48/95|of']);
      expect(keys('48 of 95 women responded.'), ['48/95|of']);
      expect(keys('48 of the 95 women responded.'), ['48/95|of']);
      expect(keys('Three out of every ten adults responded.'), ['3/10|of']);
      expect(keys('728 per 1000 would develop sores.'), ['728/1000|of']);
      expect(keys('Twenty per every one hundred had side effects.'), [
        '20/100|of',
      ]);
      expect(keys('1 in 4 people responded.'), ['1/4|of']);
      expect(keys('One in every twenty-five responded.'), ['1/25|of']);
      expect(keys('Nine in 100 responded.'), ['9/100|of']);
      expect(keys('Objective response was 48/95 women.'), ['48/95|of']);
    });

    test(
      'does not form pairs for negative, slash-, or hyphen-preceded numbers',
      () {
        expect(keys('-48 of 95 points changed.'), ['-48|', '95|point']);
        expect(keys('The score was (-8.4 of 10).'), ['-8.4|', '10|']);
        expect(keys('Ratio a/48 of 95 was noted.'), ['48|', '95|']);
        expect(keys('Range 12-48 of 95 was noted.'), ['12|', '48|', '95|']);
      },
    );

    test('enforces pair exclusions and in/slash bounds', () {
      expect(keys('The rate was 3.2 per 100 person-years.'), ['3.2|', '100|']);
      expect(keys('They came 3 per 2 weeks.'), ['3|', '2|week']);
      expect(keys('It happened 1 in 4 weeks.'), ['1|', '4|week']);
      expect(keys('About 10 in 20 people agreed.'), ['10|', '20|']);
      expect(keys('About 1 in 1000 people agreed.'), ['1|', '1000|']);
      expect(keys('Score was 4.5/10 and 48/95/100.'), [
        '4.5|',
        '10|',
        '48|',
        '95|',
        '100|',
      ]);
    });

    test('keeps drug names ignored and preserves single vs a hundred', () {
      expect(keys('It tested HER2, 5-FU, 177Lu, and CDK4/6.'), isEmpty);
      expect(keys('Responses lasted after a year.'), ['1|year']);
      expect(keys('Follow-up was after a hundred years.'), ['100|year']);
    });

    test('preserves unit, pair, and age inheritance', () {
      final durations = parseQuantities(
        normalizeClinicalText('Survival was 9.6 and 5.4 months.'),
      );
      expect(durations.map((q) => q.key), ['9.6|month', '5.4|month']);
      expect(durations.first.isInherited, isTrue);
      expect(durations.last.isInherited, isFalse);

      expect(
        keys(
          'Where 728 per 1000 would develop sores, cooling would reduce this '
          'to 444.',
        ),
        ['728/1000|of', '444/1000|of'],
      );

      final ages = parseQuantities(
        normalizeClinicalText('Patients were aged 18 to 75 years.'),
      );
      expect(ages.map((q) => q.key), ['18|year', '75|year']);
      expect(ages.every((q) => q.isAge), isTrue);
    });
  });
}
