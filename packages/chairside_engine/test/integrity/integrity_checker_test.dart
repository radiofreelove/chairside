import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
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
    test('is asked about the DOI with the contact address', () async {
      final asked = pages();
      await IntegrityChecker(asked).check(paper);
      expect(
        '${asked.asked.single}',
        'https://api.crossref.org/works/10.5555%2Fexample.1'
            '?mailto=editorial%40readchairside.com',
      );
    });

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
}
