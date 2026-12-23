import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_pages.dart';
import '../support/sources.dart';

final _today = day('2027-01-15');
final _source = registry['clinicaltrials_phase3_results']!;

Map<String, Object?> _protocol({
  String nct = 'NCT05550001',
  String? posted = '2027-01-12',
}) => {
  'identificationModule': {
    'nctId': nct,
    'briefTitle': 'Drug A for Lung Cancer',
    'officialTitle': 'A Phase 3 Study of Drug A for Lung Cancer',
  },
  'statusModule': {
    'overallStatus': 'COMPLETED',
    'resultsFirstPostDateStruct': {'date': ?posted, 'type': 'ACTUAL'},
  },
  'conditionsModule': {
    'conditions': ['Lung Cancer', 'Fatigue'],
  },
  'descriptionModule': {
    'briefSummary': 'This study tests drug A.\n\nPeople aged \\>= 18 can join.',
  },
  'designModule': {
    'phases': ['PHASE3'],
    'designInfo': {
      'allocation': 'RANDOMIZED',
      'maskingInfo': {'masking': 'DOUBLE'},
    },
    'enrollmentInfo': {'count': 200, 'type': 'ACTUAL'},
  },
};

Map<String, Object?> _outcome({
  String type = 'PRIMARY',
  String title = 'Progression-free Survival (PFS)',
  String status = 'POSTED',
  String paramType = 'MEDIAN',
  String unit = 'months',
  String? dispersion = '95% Confidence Interval',
  List<Object?>? classes,
  List<Object?>? analyses,
}) => {
  'type': type,
  'title': title,
  'reportingStatus': status,
  'paramType': paramType,
  'dispersionType': ?dispersion,
  'unitOfMeasure': unit,
  'timeFrame': 'Up to 24 months',
  'groups': [
    {'id': 'OG000', 'title': 'Drug A'},
    {'id': 'OG001', 'title': 'Placebo'},
  ],
  'denoms': [
    {
      'units': 'Participants',
      'counts': [
        {'groupId': 'OG000', 'value': '101'},
        {'groupId': 'OG001', 'value': '99'},
      ],
    },
  ],
  'classes':
      classes ??
      [
        {
          'categories': [
            {
              'measurements': [
                {
                  'groupId': 'OG000',
                  'value': '18.10',
                  'lowerLimit': '14.55',
                  'upperLimit': '22.80',
                },
                {
                  'groupId': 'OG001',
                  'value': 'NA',
                  'lowerLimit': '9.1',
                  'upperLimit': 'NA',
                  'comment': 'Too few events to estimate.',
                },
              ],
            },
          ],
        },
      ],
  'analyses': ?analyses,
};

Map<String, Object?> _study(List<Object?> outcomes) => {
  'protocolSection': _protocol(),
  'resultsSection': {
    'outcomeMeasuresModule': {'outcomeMeasures': outcomes},
    'adverseEventsModule': {
      'eventGroups': [
        {
          'title': 'Drug A',
          'seriousNumAffected': 20,
          'seriousNumAtRisk': 101,
          'deathsNumAffected': 3,
          'deathsNumAtRisk': 101,
        },
        {'title': 'Placebo', 'seriousNumAffected': 11, 'seriousNumAtRisk': 99},
      ],
    },
  },
};

FakePages _pages(Object study) => FakePages(
  (url) => url.path.endsWith('/studies')
      ? fakePage({
          'studies': [
            {'protocolSection': _protocol()},
          ],
        })
      : study is FetchedPage
      ? study
      : fakePage(study, type: 'application/json'),
);

Future<SourceRecord?> _open(Object study) async {
  final reader = SourceReader(_pages(study));
  final items = await reader.list(_source, today: _today);
  return reader.open(_source, items.single);
}

void main() {
  test('is searched for new phase 3 results about cancer', () async {
    final pages = _pages(_study([]));
    await SourceReader(pages).list(_source, today: _today);
    expect(pages.asked.single.queryParameters, {
      'query.cond': 'cancer',
      'filter.advanced':
          'AREA[Phase]PHASE3 AND '
          'AREA[ResultsFirstPostDate]RANGE[2027-01-05,MAX]',
      'sort': 'ResultsFirstPostDate:desc',
      'pageSize': '20',
      'format': 'json',
      'fields':
          'IdentificationModule,StatusModule,DesignModule,ConditionsModule,'
          'DescriptionModule',
    });
  });

  test('lists what a trial is about, with its registry entry', () async {
    final items = await SourceReader(_pages(_study([])))
        .list(_source, today: _today);
    final record = items.single.record;
    expect(record.title, 'Drug A for Lung Cancer');
    expect(record.url, 'https://clinicaltrials.gov/study/NCT05550001');
    expect(record.publishedOn, day('2027-01-12'));
    expect(record.authority, SourceAuthority.secondary);
    expect(record.publisher, 'ClinicalTrials.gov');
    expect(record.identifiers, const SourceIdentifiers(nct: 'NCT05550001'));
    expect(
      record.registry,
      const TrialRegistryRecord(
        nct: 'NCT05550001',
        status: 'COMPLETED',
        phases: ['PHASE3'],
        allocation: 'RANDOMIZED',
        masking: 'DOUBLE',
        enrollment: 200,
        title: 'A Phase 3 Study of Drug A for Lung Cancer',
      ),
    );
    expect(
      record.text,
      'Conditions: Lung Cancer, Fatigue.\n'
      'This study tests drug A.\n'
      'People aged >= 18 can join.',
    );
  });

  test('skips a trial without a number or a results date', () async {
    final pages = FakePages(
      (_) => fakePage({
        'studies': [
          {'protocolSection': _protocol(nct: 'nonsense')},
          {'protocolSection': _protocol(posted: null)},
          {'protocolSection': <String, Object?>{}},
          {'protocolSection': _protocol()},
        ],
      }),
    );
    final items = await SourceReader(pages).list(_source, today: _today);
    expect(items, hasLength(1));
  });

  test('is an error when the answer has another shape', () async {
    final pages = FakePages((_) => fakePage({'message': 'no'}));
    await expectLater(
      SourceReader(pages).list(_source, today: _today),
      throwsA(isA<SourceFormatException>()),
    );
  });

  test('reads the results of one trial from the same service', () async {
    final pages = _pages(_study([_outcome()]));
    final reader = SourceReader(pages);
    final items = await reader.list(_source, today: _today);
    await reader.open(_source, items.single);
    final asked = pages.asked.last;
    expect(asked.host, 'clinicaltrials.gov');
    expect(asked.path, '/api/v2/studies/NCT05550001');
    expect(asked.queryParameters, {
      'format': 'json',
      'fields': 'OutcomeMeasuresModule,EventGroup',
    });
  });

  test('turns a result into sentences that keep every number', () async {
    final record = await _open(
      _study([
        _outcome(
          analyses: [
            {
              'paramType': 'Hazard Ratio (HR)',
              'paramValue': '0.62',
              'ciPctValue': '95',
              'ciLowerLimit': '0.48',
              'ciUpperLimit': '0.80',
              'pValue': '<0.0001',
            },
          ],
        ),
      ]),
    );
    expect(record!.text.split('\n').skip(3), [
      'Primary outcome, Progression-free Survival (PFS): Drug A, 18.10 '
          'months (95% Confidence Interval, 14.55 to 22.80); Placebo, not '
          'available (95% Confidence Interval, 9.1 to not available) (Too '
          'few events to estimate).',
      'Hazard Ratio (HR) for Progression-free Survival (PFS): 0.62 (95% '
          'CI, 0.48 to 0.80; P<0.0001).',
      'Time frame for Progression-free Survival (PFS): Up to 24 months.',
      'Serious adverse events: Drug A, 20 of 101 people; Placebo, 11 of 99 '
          'people.',
      'Deaths from any cause: Drug A, 3 of 101 people.',
    ]);
  });

  test('writes counts and percentages the way people read them', () async {
    List<Object?> values(String a, String b) => [
      {
        'categories': [
          {
            'measurements': [
              {'groupId': 'OG000', 'value': a},
              {'groupId': 'OG001', 'value': b},
            ],
          },
        ],
      },
    ];
    final record = await _open(
      _study([
        _outcome(
          title: 'Hair Kept',
          paramType: 'COUNT_OF_PARTICIPANTS',
          unit: 'Participants',
          dispersion: null,
          classes: values('48', '4'),
        ),
        _outcome(
          title: 'Response Rate',
          paramType: 'NUMBER',
          unit: 'percentage of participants',
          dispersion: null,
          classes: values('61.0', '20.5'),
        ),
      ]),
    );
    expect(
      record!.text,
      contains('Hair Kept: Drug A, 48 of 101 people; Placebo, 4 of 99 people.'),
    );
    expect(
      record.text,
      contains(
        'Response Rate: Drug A, 61.0% of participants; Placebo, 20.5% of '
        'participants.',
      ),
    );
  });

  test('counts each row of a table out of the people in that row', () async {
    Map<String, Object?> row(String title, {List<Object?>? denoms}) => {
      'title': title,
      'denoms': ?denoms,
      'categories': [
        {
          'measurements': [
            {'groupId': 'OG000', 'value': '12'},
            {'groupId': 'OG001', 'value': '9'},
          ],
        },
      ],
    };
    Map<String, Object?> size(String units, String a, String b) => {
      'units': units,
      'counts': [
        {'groupId': 'OG000', 'value': a},
        {'groupId': 'OG001', 'value': b},
      ],
    };
    final record = await _open(
      _study([
        _outcome(
          title: 'Hair Kept',
          paramType: 'COUNT_OF_PARTICIPANTS',
          unit: 'Participants',
          dispersion: null,
          classes: [
            row('All'),
            row('Women', denoms: [size('Participants', '57', '60')]),
            row(
              'Samples',
              denoms: [
                size('Scalps', '80', '90'),
                size('Participants', '17', '18'),
              ],
            ),
            row('Unknown', denoms: [size('Scalps', '80', '90')]),
          ],
        ),
      ]),
    );
    for (final line in [
      'Hair Kept, All: Drug A, 12 of 101 people; Placebo, 9 of 99 people.',
      'Hair Kept, Women: Drug A, 12 of 57 people; Placebo, 9 of 60 people.',
      'Hair Kept, Samples: Drug A, 12 of 17 people; Placebo, 9 of 18 people.',
      'Hair Kept, Unknown: Drug A, 12 Participants; Placebo, 9 Participants.',
    ]) {
      expect(record!.text, contains(line));
    }
  });

  test('keeps side effects and deaths when the results are long', () async {
    final record = await _open(
      _study([
        for (var i = 0; i < 4; i++)
          _outcome(title: 'Outcome $i, ${'with a long name, ' * 150}'),
      ]),
    );
    expect(record!.text.length, lessThanOrEqualTo(_source.maxTextCharacters));
    expect(record.text, contains('Primary outcome, Outcome 0'));
    expect(
      record.text,
      endsWith(
        'Serious adverse events: Drug A, 20 of 101 people; Placebo, 11 of 99 '
        'people.\n'
        'Deaths from any cause: Drug A, 3 of 101 people.',
      ),
    );
  });

  test('names the rows of a table', () async {
    final record = await _open(
      _study([
        _outcome(
          title: 'Fatigue Score',
          paramType: 'MEAN',
          unit: 'score on a scale',
          dispersion: 'Standard Deviation',
          classes: [
            {
              'title': 'Week 4',
              'categories': [
                {
                  'measurements': [
                    {'groupId': 'OG000', 'value': '3.2', 'spread': '1.1'},
                  ],
                },
              ],
            },
            {
              'title': 'Week 8',
              'categories': [
                {
                  'title': 'Women',
                  'measurements': [
                    {'groupId': 'OG000', 'value': '2.9', 'spread': '1.0'},
                  ],
                },
              ],
            },
          ],
        ),
      ]),
    );
    expect(
      record!.text,
      contains(
        'Primary outcome, Fatigue Score, Week 4: Drug A, 3.2 score on a scale '
        '(Standard Deviation 1.1).\n'
        'Primary outcome, Fatigue Score, Week 8, Women: Drug A, 2.9 score on '
        'a scale (Standard Deviation 1.0).',
      ),
    );
  });

  test('puts primary outcomes first and leaves out unposted ones', () async {
    final record = await _open(
      _study([
        _outcome(type: 'SECONDARY', title: 'Second'),
        _outcome(title: 'Later', status: 'NOT_POSTED'),
        _outcome(title: 'First'),
        for (var i = 0; i < 9; i++) _outcome(type: 'OTHER', title: 'Other $i'),
      ]),
    );
    final lines = [
      for (final line in record!.text.split('\n'))
        if (line.contains('outcome, ')) line.split(':').first,
    ];
    expect(lines, ['Primary outcome, First', 'Secondary outcome, Second']);
  });

  test('has nothing to tell without a posted outcome', () async {
    expect(await _open(_study([])), isNull);
    expect(await _open({'protocolSection': _protocol()}), isNull);
    expect(await _open(fakePage('gone', status: 404)), isNull);
  });
}
