import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:chairside_engine/src/integrity/crossref.dart';
import 'package:chairside_engine/src/integrity/trial_registry.dart';
import 'package:test/test.dart';

import '../support/fake_pages.dart';
import '../support/study_records.dart';

const _doi = '10.5555/Example.1';
const _nct = 'NCT01234567';

Map<String, Object?> _paper({
  List<String> updates = const [],
  String title = 'Zelvorafine for nausea after lung cancer surgery',
}) => {
  'status': 'ok',
  'message': {
    'DOI': _doi,
    'title': [title],
    if (updates.isNotEmpty)
      'updated-by': [
        for (final type in updates) {'DOI': '10.5555/notice', 'type': type},
      ],
  },
};

Map<String, Object?> _trial({
  String status = 'COMPLETED',
  String title = 'Zelvorafine for Nausea After Surgery for Lung Cancer',
}) => {
  'protocolSection': {
    'identificationModule': {
      'nctId': _nct,
      'briefTitle': title,
      'officialTitle': title,
    },
    'statusModule': {'overallStatus': status},
    'designModule': {
      'phases': ['PHASE3'],
      'designInfo': {
        'allocation': 'RANDOMIZED',
        'maskingInfo': {'masking': 'DOUBLE'},
      },
      'enrollmentInfo': {'count': 400},
    },
  },
};

Map<String, Object?> _links(List<String> trials) => {
  'dataLinkList': {
    'Category': [
      {
        'Name': 'Altmetric',
        'Section': [
          {
            'Linklist': {
              'Link': [
                {
                  'Target': {
                    'Identifier': {'ID': 'NCT99999999', 'IDScheme': 'URL'},
                  },
                },
              ],
            },
          },
        ],
      },
      {
        'Name': 'Clinical Trials',
        'Section': [
          {
            'Linklist': {
              'Link': [
                for (final nct in trials)
                  {
                    'Target': {
                      'Identifier': {
                        'ID': nct,
                        'IDScheme': 'ClinicalTrials.gov',
                      },
                    },
                  },
              ],
            },
          },
        ],
      },
    ],
  },
};

FetchedPage _json(Object body) => fakePage(body, type: 'application/json');

FetchedPage _notFound() => fakePage('not found', status: 404);

void main() {
  FakePages pages({
    FetchedPage Function()? crossref,
    FetchedPage Function()? trial,
    FetchedPage Function()? links,
  }) => FakePages(
    (url) => switch (url.host) {
      'api.crossref.org' => (crossref ?? () => _json(_paper()))(),
      'clinicaltrials.gov' => (trial ?? () => _json(_trial()))(),
      'www.ebi.ac.uk' => (links ?? () => _json(_links([_nct])))(),
      _ => throw StateError('Not an integrity service: $url'),
    },
  );

  final paper = studyRecord(identifiers: const SourceIdentifiers(doi: _doi));

  group('Crossref', () {
    test(
      'is asked about the DOI with field selection and contact address',
      () async {
        final asked = pages();
        await IntegrityChecker(asked).check(paper);
        expect(
          '${asked.asked.single}',
          'https://api.crossref.org/works/10.5555%2Fexample.1'
              '?select=title%2Cupdated-by&mailto=editorial%40readchairside.com',
        );
      },
    );

    test('finds nothing against a clean paper', () async {
      final report = await IntegrityChecker(pages()).check(paper);
      expect(report.signals, isEmpty);
      expect(report.registry, isNull);
      expect(report.identifiers, paper.identifiers);
    });

    for (final (type, signal) in [
      ('retraction', IntegritySignal.retraction),
      ('withdrawal', IntegritySignal.withdrawal),
      ('removal', IntegritySignal.withdrawal),
      ('expression_of_concern', IntegritySignal.expressionOfConcern),
      ('partial_retraction', IntegritySignal.partialRetraction),
      ('correction', IntegritySignal.correction),
      ('corrigendum', IntegritySignal.correction),
      ('erratum', IntegritySignal.correction),
      ('something_new', IntegritySignal.correction),
    ]) {
      test('reads "$type" as ${signal.name}', () async {
        final report = await IntegrityChecker(
          pages(crossref: () => _json(_paper(updates: [type]))),
        ).check(paper);
        expect(report.signals, {signal});
      });
    }

    test('ignores notes that change nothing', () async {
      final report = await IntegrityChecker(
        pages(
          crossref: () => _json(
            _paper(
              updates: [
                'addendum',
                'clarification',
                'new_edition',
                'new_version',
              ],
            ),
          ),
        ),
      ).check(paper);
      expect(report.signals, isEmpty);
    });

    for (final (title, signal) in [
      ('RETRACTED: Zelvorafine for nausea', IntegritySignal.retraction),
      ('Retracted Article: Zelvorafine', IntegritySignal.retraction),
      ('WITHDRAWN: Zelvorafine for nausea', IntegritySignal.withdrawal),
    ]) {
      test('believes a title that starts "$title"', () async {
        final report = await IntegrityChecker(
          pages(crossref: () => _json(_paper(title: title))),
        ).check(paper);
        expect(report.signals, {signal});
      });
    }

    for (final (name, answer) in [
      ('does not know the paper', _notFound),
      ('is down', () => fakePage('', status: 503)),
      ('cannot be reached', () => throw const PageFetchException('No.')),
      ('sends something else', () => fakePage('<html></html>')),
      ('sends another shape', () => _json({'status': 'ok'})),
    ]) {
      test('counts as unreachable when it $name', () async {
        final report = await IntegrityChecker(pages(crossref: answer))
            .check(paper);
        expect(report.signals, {IntegritySignal.unreachable});
      });
    }
  });

  group('ClinicalTrials.gov', () {
    final trial = studyRecord(identifiers: const SourceIdentifiers(nct: _nct));

    test('gives the registry entry', () async {
      final asked = pages();
      final report = await IntegrityChecker(asked).check(trial);
      expect(asked.asked.single.path, '/api/v2/studies/$_nct');
      expect(report.signals, isEmpty);
      expect(report.registry?.enrollment, 400);
      expect(report.registry?.isRandomized, isTrue);
    });

    for (final (status, signals) in [
      ('TERMINATED', {IntegritySignal.trialTerminated}),
      ('WITHDRAWN', {IntegritySignal.trialWithdrawn}),
      ('SUSPENDED', {IntegritySignal.trialSuspended}),
      ('ACTIVE_NOT_RECRUITING', <IntegritySignal>{}),
      ('UNKNOWN', <IntegritySignal>{}),
    ]) {
      test('reads the status $status', () async {
        final report = await IntegrityChecker(
          pages(trial: () => _json(_trial(status: status))),
        ).check(trial);
        expect(report.signals, signals);
      });
    }

    test('reports a number that does not exist', () async {
      final report = await IntegrityChecker(pages(trial: _notFound))
          .check(trial);
      expect(report.signals, {IntegritySignal.trialNotFound});
    });

    test('counts as unreachable when the answer is no use', () async {
      for (final answer in [
        () => fakePage('', status: 500),
        () => _json({'protocolSection': <String, Object?>{}}),
      ]) {
        final report = await IntegrityChecker(pages(trial: answer))
            .check(trial);
        expect(report.signals, {IntegritySignal.unreachable});
      }
    });

    test('is not asked again when the record came from there', () async {
      final asked = pages();
      final listed = studyRecord(
        sourceId: 'clinicaltrials_phase3_results',
        authority: SourceAuthority.secondary,
        identifiers: const SourceIdentifiers(nct: _nct),
        registry: const TrialRegistryRecord(nct: _nct, status: 'TERMINATED'),
      );
      final report = await IntegrityChecker(asked).check(listed);
      expect(asked.asked, isEmpty);
      expect(report.signals, {IntegritySignal.trialTerminated});
      expect(report.registry, listed.registry);
    });
  });

  group('Europe PMC', () {
    final indexed = studyRecord(
      identifiers: const SourceIdentifiers(doi: _doi, pmid: '40000001'),
    );

    test('links a paper to its only trial', () async {
      final asked = pages();
      final report = await IntegrityChecker(asked).check(indexed);
      expect(
        asked.asked.map((url) => url.path),
        contains('/europepmc/webservices/rest/MED/40000001/datalinks'),
      );
      expect(report.identifiers.nct, _nct);
      expect(report.identifiers.doi, _doi);
      expect(report.registry?.nct, _nct);
    });

    test('is not asked when the paper names its trial', () async {
      final asked = pages();
      await IntegrityChecker(asked).check(
        studyRecord(
          identifiers: const SourceIdentifiers(pmid: '40000001', nct: _nct),
        ),
      );
      expect(asked.asked.map((url) => url.host), ['clinicaltrials.gov']);
    });

    for (final (name, links) in [
      ('two trials', () => _json(_links([_nct, 'NCT07654321']))),
      ('no trial', () => _json(_links([]))),
      ('no links at all', () => _json({'dataLinkList': <String, Object?>{}})),
      ('an outage', () => fakePage('', status: 503)),
      ('no answer', () => throw const PageFetchException('No.')),
    ]) {
      test('adds nothing for $name', () async {
        final report = await IntegrityChecker(pages(links: links))
            .check(indexed);
        expect(report.signals, isEmpty);
        expect(report.identifiers, indexed.identifiers);
        expect(report.registry, isNull);
      });
    }

    test('a trial about something else is not attached', () async {
      final report = await IntegrityChecker(
        pages(
          trial: () => _json(
            _trial(
              status: 'TERMINATED',
              title: 'Osimertinib Versus Docetaxel in EGFR Mutated Disease',
            ),
          ),
        ),
      ).check(indexed);
      expect(report.signals, isEmpty);
      expect(report.identifiers, indexed.identifiers);
      expect(report.registry, isNull);
    });
  });

  test('collects what every service says', () async {
    final report =
        await IntegrityChecker(
          pages(
            crossref: () =>
                _json(_paper(updates: ['retraction', 'correction'])),
            trial: () => _json(_trial(status: 'WITHDRAWN')),
          ),
        ).check(
          studyRecord(
            identifiers: const SourceIdentifiers(doi: _doi, nct: _nct),
          ),
        );
    expect(report.signals, {
      IntegritySignal.retraction,
      IntegritySignal.correction,
      IntegritySignal.trialWithdrawn,
    });
  });

  test('asks nobody about a page without identifiers', () async {
    final asked = pages();
    final report = await IntegrityChecker(asked).check(fdaRecord());
    expect(report.signals, isEmpty);
    expect(asked.asked, isEmpty);
  });

  test('checks a published story by its identifiers alone', () async {
    final asked = pages(
      crossref: () => _json(_paper(updates: ['expression_of_concern'])),
    );
    expect(
      await IntegrityChecker(asked).signalsFor(
        const SourceIdentifiers(doi: _doi, pmid: '40000001', nct: _nct),
      ),
      {IntegritySignal.expressionOfConcern},
    );
    expect(asked.asked.map((url) => url.host).toSet(), {
      'api.crossref.org',
      'clinicaltrials.gov',
    });
  });

  group('batched lookups', () {
    Map<String, Object?> workItem(
      String doi, {
      List<String> updates = const [],
      String title = 'A study title',
    }) => {
      'DOI': doi,
      'title': [title],
      if (updates.isNotEmpty)
        'updated-by': [
          for (final type in updates) {'DOI': '10.5555/notice', 'type': type},
        ],
    };

    Map<String, Object?> trialItem(
      String nct, {
      String status = 'COMPLETED',
      String title = 'Zelvorafine for Nausea After Surgery for Lung Cancer',
    }) => {
      'protocolSection': {
        'identificationModule': {
          'nctId': nct,
          'briefTitle': title,
          'officialTitle': title,
        },
        'statusModule': {'overallStatus': status},
        'designModule': {
          'phases': ['PHASE3'],
          'designInfo': {
            'allocation': 'RANDOMIZED',
            'maskingInfo': {'masking': 'DOUBLE'},
          },
          'enrollmentInfo': {'count': 400},
        },
      },
    };

    test(
      'projects Crossref fields and batches ClinicalTrials fields',
      () async {
        final asked = FakePages((url) {
          if (url.host == 'api.crossref.org') {
            return _json({
              'status': 'ok',
              'message': {
                'items': [
                  workItem('10.5555/Example.1', updates: ['retraction']),
                  workItem('10.5555/example.2'),
                ],
              },
            });
          }
          if (url.host == 'clinicaltrials.gov') {
            return _json({
              'studies': [
                trialItem('NCT01234567', status: 'TERMINATED'),
                trialItem('NCT07654321'),
              ],
            });
          }
          throw StateError('Unexpected: $url');
        });

        final results = await IntegrityChecker(asked).signalsForAll(const [
          SourceIdentifiers(doi: '10.5555/Example.1', nct: 'NCT01234567'),
          SourceIdentifiers(doi: '10.5555/example.2', nct: 'NCT07654321'),
        ]);

        expect(results, [
          {IntegritySignal.retraction, IntegritySignal.trialTerminated},
          <IntegritySignal>{},
        ]);

        final crossrefUrl = asked.asked.singleWhere(
          (u) => u.host == 'api.crossref.org',
        );
        expect(crossrefUrl.path, '/works');
        expect(
          crossrefUrl.queryParameters['filter'],
          'doi:10.5555/example.1,doi:10.5555/example.2',
        );
        expect(crossrefUrl.queryParameters['select'], 'DOI,title,updated-by');
        expect(crossrefUrl.queryParameters['rows'], '2');
        expect(
          crossrefUrl.queryParameters['mailto'],
          'editorial@readchairside.com',
        );

        final trialUrl = asked.asked.singleWhere(
          (u) => u.host == 'clinicaltrials.gov',
        );
        expect(trialUrl.path, '/api/v2/studies');
        expect(
          trialUrl.queryParameters['filter.ids'],
          'NCT01234567,NCT07654321',
        );
        expect(trialUrl.queryParameters['pageSize'], '2');
        expect(trialUrl.queryParameters['format'], 'json');
        expect(
          trialUrl.queryParameters['fields'],
          'NCTId,BriefTitle,OfficialTitle,OverallStatus,Phase,'
          'DesignAllocation,DesignMasking,EnrollmentCount',
        );
      },
    );

    test('deduplicates normalized DOIs and NCTs within one call', () async {
      final asked = FakePages((url) {
        if (url.host == 'api.crossref.org') {
          return _json({
            'message': {
              'items': [
                workItem('10.5555/example.1', updates: ['correction']),
              ],
            },
          });
        }
        if (url.host == 'clinicaltrials.gov') {
          return _json({
            'studies': [trialItem('NCT01234567', status: 'SUSPENDED')],
          });
        }
        throw StateError('Unexpected: $url');
      });

      final results = await IntegrityChecker(asked).signalsForAll(const [
        SourceIdentifiers(doi: '10.5555/Example.1', nct: 'nct01234567'),
        SourceIdentifiers(
          doi: 'https://doi.org/10.5555/EXAMPLE.1',
          nct: ' NCT01234567 ',
        ),
        SourceIdentifiers(doi: 'doi: 10.5555/example.1'),
      ]);

      expect(results, [
        {IntegritySignal.correction, IntegritySignal.trialSuspended},
        {IntegritySignal.correction, IntegritySignal.trialSuspended},
        {IntegritySignal.correction},
      ]);
      final crossrefUrl = asked.asked.singleWhere(
        (u) => u.host == 'api.crossref.org',
      );
      expect(crossrefUrl.queryParameters['filter'], 'doi:10.5555/example.1');
      expect(crossrefUrl.queryParameters['rows'], '1');
      final trialUrl = asked.asked.singleWhere(
        (u) => u.host == 'clinicaltrials.gov',
      );
      expect(trialUrl.queryParameters['filter.ids'], 'NCT01234567');
      expect(trialUrl.queryParameters['pageSize'], '1');
    });

    test('maps missing IDs to unreachable for Crossref and trialNotFound for '
        'ClinicalTrials.gov', () async {
      final asked = FakePages((url) {
        if (url.host == 'api.crossref.org') {
          return _json({
            'message': {
              'items': [workItem('10.5555/example.1')],
            },
          });
        }
        if (url.host == 'clinicaltrials.gov') {
          return _json({
            'studies': [
              trialItem('NCT01234567'),
              {
                'protocolSection': {
                  'identificationModule': {'nctId': 'NCT02222222'},
                },
              },
            ],
          });
        }
        throw StateError('Unexpected: $url');
      });

      final results = await IntegrityChecker(asked).signalsForAll(const [
        SourceIdentifiers(doi: '10.5555/example.1', nct: 'NCT01234567'),
        SourceIdentifiers(doi: '10.5555/missing.2', nct: 'NCT09999999'),
        SourceIdentifiers(nct: 'NCT02222222'),
      ]);

      expect(results, [
        <IntegritySignal>{},
        {IntegritySignal.unreachable, IntegritySignal.trialNotFound},
        {IntegritySignal.unreachable},
      ]);
    });

    test('falls back to unreachable on batch errors without affecting other '
        'chunks', () async {
      final asked = FakePages((url) {
        if (url.host == 'api.crossref.org') {
          final filter = url.queryParameters['filter'] ?? '';
          if (filter.contains('example.1')) {
            throw const PageFetchException('timeout');
          }
          if (filter.contains('example.3')) {
            return fakePage('', status: 503);
          }
          return _json({
            'message': {
              'items': [
                workItem('10.5555/example.5', updates: ['withdrawal']),
              ],
            },
          });
        }
        if (url.host == 'clinicaltrials.gov') {
          final ids = url.queryParameters['filter.ids'] ?? '';
          if (ids.contains('NCT00000001')) {
            return fakePage('', status: 500);
          }
          return _json({
            'studies': [trialItem('NCT00000003', status: 'WITHDRAWN')],
          });
        }
        throw StateError('Unexpected: $url');
      });

      final crossref = await crossrefSignalsBatch(asked, const [
        '10.5555/example.1',
        '10.5555/example.2',
        '10.5555/example.3',
        '10.5555/example.4',
        '10.5555/example.5',
      ], maxBatchSize: 2);
      expect(crossref, {
        '10.5555/example.1': {IntegritySignal.unreachable},
        '10.5555/example.2': {IntegritySignal.unreachable},
        '10.5555/example.3': {IntegritySignal.unreachable},
        '10.5555/example.4': {IntegritySignal.unreachable},
        '10.5555/example.5': {IntegritySignal.withdrawal},
      });

      final trials = await readTrialsBatch(asked, const [
        'NCT00000001',
        'NCT00000002',
        'NCT00000003',
      ], maxBatchSize: 2);
      expect(trials['NCT00000001']!.signals, {IntegritySignal.unreachable});
      expect(trials['NCT00000002']!.signals, {IntegritySignal.unreachable});
      expect(trials['NCT00000003']!.signals, {IntegritySignal.trialWithdrawn});
    });

    test('chunks requests to stay within maxUrlLength', () async {
      final asked = FakePages((url) {
        if (url.host == 'api.crossref.org') {
          final dois = [
            for (final part in (url.queryParameters['filter'] ?? '').split(','))
              if (part.startsWith('doi:')) part.substring(4),
          ];
          return _json({
            'message': {
              'items': [for (final doi in dois) workItem(doi)],
            },
          });
        }
        if (url.host == 'clinicaltrials.gov') {
          final ncts = (url.queryParameters['filter.ids'] ?? '').split(',');
          return _json({
            'studies': [for (final nct in ncts) trialItem(nct)],
          });
        }
        throw StateError('Unexpected: $url');
      });

      const maxLen = 260;
      final dois = [
        for (var i = 1; i <= 12; i++) '10.5555/very-long-journal-identifier-$i',
      ];
      final crossref = await crossrefSignalsBatch(
        asked,
        dois,
        maxBatchSize: 50,
        maxUrlLength: maxLen,
      );
      expect(crossref.keys, unorderedEquals(dois));
      final crossrefUrls = asked.asked.where(
        (u) => u.host == 'api.crossref.org',
      );
      expect(crossrefUrls.length, greaterThan(1));
      for (final url in crossrefUrls) {
        expect('$url'.length, lessThanOrEqualTo(maxLen));
      }

      const maxTrialLen = 260;
      final ncts = [
        for (var i = 1; i <= 12; i++) 'NCT${i.toString().padLeft(8, '0')}',
      ];
      final trials = await readTrialsBatch(
        asked,
        ncts,
        maxBatchSize: 100,
        maxUrlLength: maxTrialLen,
      );
      expect(trials.keys, unorderedEquals(ncts));
      final trialUrls = asked.asked.where(
        (u) => u.host == 'clinicaltrials.gov',
      );
      expect(trialUrls.length, greaterThan(1));
      for (final url in trialUrls) {
        expect('$url'.length, lessThanOrEqualTo(maxTrialLen));
      }
    });

    test('checkAll preserves Europe PMC linkedTrial and isSameSubject '
        'matching while deduplicating shared trials', () async {
      final asked = FakePages((url) {
        if (url.host == 'api.crossref.org') {
          final dois = [
            for (final part in (url.queryParameters['filter'] ?? '').split(','))
              if (part.startsWith('doi:')) part.substring(4),
          ];
          return _json({
            'message': {
              'items': [for (final doi in dois) workItem(doi)],
            },
          });
        }
        if (url.host == 'www.ebi.ac.uk') {
          if (url.path.contains('/40000001/')) {
            return _json(_links(['NCT01234567']));
          }
          if (url.path.contains('/40000002/')) {
            return _json(_links(['NCT02222222']));
          }
          return _json(_links([]));
        }
        if (url.host == 'clinicaltrials.gov') {
          return _json({
            'studies': [
              trialItem(
                'NCT01234567',
                title: 'Zelvorafine for Nausea After Surgery for Lung Cancer',
              ),
              trialItem(
                'NCT02222222',
                status: 'TERMINATED',
                title: 'Osimertinib Versus Docetaxel in EGFR Mutated Disease',
              ),
            ],
          });
        }
        throw StateError('Unexpected: $url');
      });

      final matchingLinked = studyRecord(
        identifiers: const SourceIdentifiers(
          doi: '10.5555/example.1',
          pmid: '40000001',
        ),
      );
      final unrelatedLinked = studyRecord(
        identifiers: const SourceIdentifiers(
          doi: '10.5555/example.2',
          pmid: '40000002',
        ),
      );
      final explicitSameTrial = studyRecord(
        identifiers: const SourceIdentifiers(
          doi: '10.5555/example.3',
          nct: 'NCT01234567',
        ),
      );
      final preloadedRegistry = studyRecord(
        sourceId: 'clinicaltrials_phase3_results',
        authority: SourceAuthority.secondary,
        identifiers: const SourceIdentifiers(nct: 'NCT03333333'),
        registry: const TrialRegistryRecord(
          nct: 'NCT03333333',
          status: 'TERMINATED',
        ),
      );

      final reports = await IntegrityChecker(asked).checkAll([
        matchingLinked,
        unrelatedLinked,
        explicitSameTrial,
        preloadedRegistry,
      ]);

      expect(reports[0].identifiers.nct, 'NCT01234567');
      expect(reports[0].registry?.nct, 'NCT01234567');
      expect(reports[0].signals, isEmpty);

      expect(reports[1].identifiers.nct, isNull);
      expect(reports[1].registry, isNull);
      expect(reports[1].signals, isEmpty);

      expect(reports[2].identifiers.nct, 'NCT01234567');
      expect(reports[2].registry?.nct, 'NCT01234567');
      expect(reports[2].signals, isEmpty);

      expect(reports[3].signals, {IntegritySignal.trialTerminated});
      expect(reports[3].registry, preloadedRegistry.registry);

      final trialUrls = asked.asked
          .where((u) => u.host == 'clinicaltrials.gov')
          .toList();
      expect(trialUrls, hasLength(1));
      expect(
        trialUrls.single.queryParameters['filter.ids'],
        'NCT01234567,NCT02222222',
      );
    });
  });

  group('before-and-after benchmark', () {
    test('batched queries with select cut HTTP requests, spacing wait, and '
        'payload bytes by over 80 percent with identical signals', () async {
      // 120 stories across 100 unique DOIs and 80 unique NCTs (with shared IDs).
      const storyCount = 120;
      final sweep = [
        for (var i = 0; i < storyCount; i++)
          SourceIdentifiers(
            doi: '10.5555/example.${(i % 100) + 1}',
            nct: 'NCT${((i % 80) + 1).toString().padLeft(8, '0')}',
          ),
      ];
      final retractedDois = {'10.5555/example.5', '10.5555/example.42'};
      final missingDois = {'10.5555/example.77'};
      final terminatedNcts = {'NCT00000010', 'NCT00000050'};
      final missingNcts = {'NCT00000075'};

      // Realistic ~10 KB extra metadata returned by Crossref without `select`.
      final fullCrossrefFiller = {
        'abstract': 'Detailed study abstract text. ' * 80,
        'author': [
          for (var a = 0; a < 20; a++)
            {
              'given': 'Author$a',
              'family': 'Researcher$a',
              'affiliation': [
                {'name': 'Department of Oncology, Example Medical Center'},
              ],
            },
        ],
        'reference': [
          for (var r = 0; r < 60; r++)
            {'key': 'ref-$r', 'DOI': '10.5555/cited.$r', 'year': '2024'},
        ],
      };

      Map<String, Object?> crossrefWork(String doi, {required bool projected}) {
        return {
          'DOI': doi,
          'title': ['Study on $doi'],
          if (retractedDois.contains(doi))
            'updated-by': [
              {'DOI': '10.5555/retract.$doi', 'type': 'retraction'},
            ],
          if (!projected) ...fullCrossrefFiller,
        };
      }

      Map<String, Object?> trialBody(String nct) => {
        'protocolSection': {
          'identificationModule': {
            'nctId': nct,
            'briefTitle': 'Trial $nct',
            'officialTitle': 'Trial $nct',
          },
          'statusModule': {
            'overallStatus': terminatedNcts.contains(nct)
                ? 'TERMINATED'
                : 'COMPLETED',
          },
          'designModule': {
            'phases': ['PHASE3'],
            'designInfo': {
              'allocation': 'RANDOMIZED',
              'maskingInfo': {'masking': 'DOUBLE'},
            },
            'enrollmentInfo': {'count': 300},
          },
        },
      };

      ({int requests, int payloadBytes, Duration spacingDelay}) measure(
        FakePages pages,
        int payloadBytes,
      ) {
        final byHost = <String, int>{};
        for (final url in pages.asked) {
          byHost[url.host] = (byHost[url.host] ?? 0) + 1;
        }
        var totalSpacingMs = 0;
        for (final count in byHost.values) {
          if (count > 1) {
            totalSpacingMs += (count - 1) * defaultSpacing.inMilliseconds;
          }
        }
        return (
          requests: pages.asked.length,
          payloadBytes: payloadBytes,
          spacingDelay: Duration(milliseconds: totalSpacingMs),
        );
      }

      // Baseline: single-identifier unprojected requests (before).
      var beforeBytes = 0;
      final beforePages = FakePages((url) {
        final FetchedPage page;
        if (url.host == 'api.crossref.org') {
          final doi = normalizeDoi(url.pathSegments.skip(1).join('/'));
          page = missingDois.contains(doi)
              ? _notFound()
              : _json({
                  'status': 'ok',
                  'message': crossrefWork(doi, projected: false),
                });
        } else if (url.host == 'clinicaltrials.gov') {
          final nct = url.pathSegments.last;
          page = missingNcts.contains(nct)
              ? _notFound()
              : _json(trialBody(nct));
        } else {
          throw StateError('Unexpected: $url');
        }
        beforeBytes += page.bytes.length;
        return page;
      });
      final beforeChecker = IntegrityChecker(beforePages);
      final beforeSignals = [
        for (final ids in sweep) await beforeChecker.signalsFor(ids),
      ];
      final before = measure(beforePages, beforeBytes);

      // Batched + projected + deduplicated requests (after).
      var afterBytes = 0;
      final afterPages = FakePages((url) {
        final FetchedPage page;
        if (url.host == 'api.crossref.org') {
          final projected = url.queryParameters.containsKey('select');
          final dois = [
            for (final part in (url.queryParameters['filter'] ?? '').split(','))
              if (part.startsWith('doi:')) part.substring(4),
          ];
          page = _json({
            'status': 'ok',
            'message': {
              'items': [
                for (final doi in dois)
                  if (!missingDois.contains(doi))
                    crossrefWork(doi, projected: projected),
              ],
            },
          });
        } else if (url.host == 'clinicaltrials.gov') {
          final ncts = (url.queryParameters['filter.ids'] ?? '').split(',');
          page = _json({
            'studies': [
              for (final nct in ncts)
                if (!missingNcts.contains(nct)) trialBody(nct),
            ],
          });
        } else {
          throw StateError('Unexpected: $url');
        }
        afterBytes += page.bytes.length;
        return page;
      });
      final afterSignals = await IntegrityChecker(afterPages)
          .signalsForAll(sweep);
      final after = measure(afterPages, afterBytes);

      // Exact signal parity for every story in the sweep.
      expect(afterSignals, beforeSignals);

      // Over 80% reduction in HTTP requests, host spacing delay, and bytes.
      expect(before.requests, 240);
      expect(after.requests, lessThan((before.requests * 0.2).round()));
      expect(
        after.spacingDelay.inMilliseconds,
        lessThan((before.spacingDelay.inMilliseconds * 0.2).round()),
      );
      expect(after.payloadBytes, lessThan((before.payloadBytes * 0.2).round()));
    });
  });
}
