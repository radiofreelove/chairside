import 'dart:convert';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

import 'support/fake_net.dart';

ScreenedCandidate _candidate({String? doi, String? pmid, String? nct}) =>
    ScreenedCandidate(
      FetchedItem(
        source: testSource(),
        url: 'https://pubmed.ncbi.nlm.nih.gov/43000001/',
        title: 'A trial',
        publicText: 'Text.',
        publishedOn: CalendarDate.tryParse('2026-12-12'),
        doi: doi,
        pmid: pmid,
        nct: nct,
      ),
      'url:${'0' * 64}',
    );

Map<String, Object?> _work({
  List<String> updatedBy = const [],
  List<String> updates = const [],
}) => {
  'message': {
    'DOI': '10.5555/x',
    'updated-by': [
      for (final type in updatedBy) {'type': type, 'DOI': '10.5555/notice'},
    ],
    'update-to': [
      for (final type in updates) {'type': type, 'DOI': '10.5555/other'},
    ],
  },
};

void main() {
  late FakeTransport transport;
  late IntegrityChecker checker;

  setUp(() {
    transport = FakeTransport();
    final fetcher = fakeFetcher(transport);
    checker = IntegrityChecker(
      crossref: CrossrefClient(fetcher, mailto: 'editorial@example.org'),
      links: EuropePmcLinks(fetcher),
      trials: ClinicalTrialsLookup(fetcher),
    );
  });

  void crossref(Map<String, Object?> work, {int status = 200}) => transport.on(
    'https://api.crossref.org/v1/works/10.5555%2Fx',
    FakeResponse.json(work, statusCode: status),
  );

  group('Crossref', () {
    test('drops retracted and withdrawn papers', () async {
      for (final type in ['retraction', 'withdrawal', 'removal']) {
        transport.routes.clear();
        crossref(_work(updatedBy: [type]));
        final candidate = _candidate(doi: '10.5555/x');
        await checker.check([candidate]);
        expect(candidate.status, CandidateStatus.filteredOut, reason: type);
        expect(candidate.reason, 'retracted_or_withdrawn');
      }
    });

    test('quarantines an expression of concern', () async {
      crossref(_work(updatedBy: ['expression_of_concern']));
      final candidate = _candidate(doi: '10.5555/x');
      await checker.check([candidate]);
      expect(candidate.status, CandidateStatus.quarantined);
      expect(candidate.reason, 'expression_of_concern');
    });

    test('drops a work that is itself a notice', () async {
      crossref(_work(updates: ['correction']));
      final candidate = _candidate(doi: '10.5555/x');
      await checker.check([candidate]);
      expect(candidate.reason, 'erratum_or_correction');
    });

    test('keeps a new version of a review and a corrected paper', () async {
      crossref(_work(updates: ['new_version'], updatedBy: ['correction']));
      final candidate = _candidate(doi: '10.5555/x');
      await checker.check([candidate]);
      expect(candidate.active, isTrue);
      expect(candidate.integrity['crossref'], {
        'found': true,
        'updated_by': ['correction'],
        'updates': ['new_version'],
      });
    });

    test('notes a DOI Crossref does not know and carries on', () async {
      crossref({}, status: 404);
      final candidate = _candidate(doi: '10.5555/x');
      await checker.check([candidate]);
      expect(candidate.active, isTrue);
      expect(candidate.integrity['crossref'], {'found': false});
    });

    test('notes an outage and leaves the candidate active', () async {
      crossref({}, status: 500);
      final candidate = _candidate(doi: '10.5555/x');
      await checker.check([candidate]);
      expect(candidate.active, isTrue);
      expect(candidate.integrity['crossref'], startsWith('unavailable'));
    });

    test('sends the contact address', () async {
      crossref(_work());
      await checker.check([_candidate(doi: '10.5555/x')]);
      expect(
        transport.seen.single.uri.queryParameters['mailto'],
        'editorial@example.org',
      );
    });
  });

  group('trial links and registry', () {
    void annotations(List<String> exact) => transport.on(
      'https://www.ebi.ac.uk/europepmc/annotations_api/annotationsByArticleIds',
      FakeResponse(
        200,
        body: json.encode([
          {
            'source': 'MED',
            'extId': '43000001',
            'annotations': [
              for (final value in exact)
                {'exact': value, 'type': 'Accession Numbers'},
            ],
          },
        ]),
        headers: const {'content-type': 'application/json'},
      ),
    );

    test('adds a single linked trial and its registry summary', () async {
      annotations(['NCT01234567', 'GSE12345']);
      transport.on(
        'https://clinicaltrials.gov/api/v2/studies/NCT01234567',
        FakeResponse(
          200,
          body: fixture('ct_study_terminated.json'),
          headers: const {'content-type': 'application/json'},
        ),
      );
      final candidate = _candidate(pmid: '43000001');
      await checker.check([candidate]);
      expect(candidate.item.nct, 'NCT01234567');
      expect(candidate.integrity['europe_pmc_trials'], ['NCT01234567']);
      expect(candidate.status, CandidateStatus.quarantined);
      expect(candidate.reason, 'trial_terminated');
      expect(
        candidate.item.registryMetadata,
        contains('why_stopped: Slow accrual'),
      );
    });

    test('does not guess when a paper links several trials', () async {
      annotations(['NCT01234567', 'NCT07654321']);
      final candidate = _candidate(pmid: '43000001');
      await checker.check([candidate]);
      expect(candidate.item.nct, isNull);
      expect(candidate.active, isTrue);
    });

    test('notes a trial number the registry does not have', () async {
      final candidate = _candidate(nct: 'NCT09999999');
      await checker.check([candidate]);
      expect(candidate.integrity['registry'], {
        'nct': 'NCT09999999',
        'found': false,
      });
      expect(candidate.active, isTrue);
      expect(candidate.item.nct, isNull);
    });

    test(
      'quarantines a clinical_trials candidate whose NCT does not exist',
      () async {
        final registrySource = testSource(
          id: 'clinical_trials_gov',
          adapter: AdapterKind.clinicalTrials,
          lane: SourceLane.trialRegistry,
          authority: SourceAuthority.secondary,
        );
        final candidate = ScreenedCandidate(
          FetchedItem(
            source: registrySource,
            url: 'https://clinicaltrials.gov/study/NCT09999999',
            title: 'A phase 3 trial',
            publicText: 'Text.',
            publishedOn: testToday,
            nct: 'NCT09999999',
          ),
          'url:${'1' * 64}',
        );
        await checker.check([candidate]);
        expect(candidate.status, CandidateStatus.quarantined);
        expect(candidate.reason, 'trial_not_found');
      },
    );

    test('drops partial_retraction in Crossref and SourceRechecker', () async {
      crossref(_work(updatedBy: ['partial_retraction']));
      final candidate = _candidate(doi: '10.5555/x');
      await checker.check([candidate]);
      expect(candidate.status, CandidateStatus.filteredOut);
      expect(candidate.reason, 'retracted_or_withdrawn');

      final rechecker = SourceRechecker(
        crossref: CrossrefClient(
          fakeFetcher(transport),
          mailto: 'editorial@example.org',
        ),
        trials: ClinicalTrialsLookup(fakeFetcher(transport)),
      );
      final recheck = await rechecker.check(doi: '10.5555/x');
      expect(recheck.clear, isFalse);
      expect(recheck.reasons.single, contains('partial retraction'));
    });
  });

  test('skips candidates that are no longer active', () async {
    final candidate = _candidate(doi: '10.5555/x')..drop('stale');
    await checker.check([candidate]);
    expect(transport.seen, isEmpty);
  });

  test('Intake re-clusters after Europe PMC trial enrichment and drops seen trials', () async {
    final sources = SourceList.parse(
      fixture('../../../../config/sources.json').toString(),
    );
    final pubmed = sources.byId('pubmed_major_journals')!;
    transport
      ..on(
        'https://www.ebi.ac.uk/europepmc/annotations_api/annotationsByArticleIds',
        FakeResponse.json([
          {
            'source': 'MED',
            'extId': '43000001',
            'annotations': [
              {'exact': 'NCT01234567', 'type': 'Accession Numbers'},
            ],
          },
        ]),
      )
      ..on(
        'https://clinicaltrials.gov/api/v2/studies/NCT01234567',
        FakeResponse(
          200,
          body: fixture('ct_study_terminated.json')
              .replaceFirst('"TERMINATED"', '"COMPLETED"'),
          headers: const {'content-type': 'application/json'},
        ),
      );
    final intake = Intake(
      sources: sources,
      fetcher: fakeFetcher(transport),
      today: testToday,
      adapters: (_) => _FixedAdapter([
        FetchedItem(
          source: pubmed,
          url: 'https://pubmed.ncbi.nlm.nih.gov/43000001/',
          title: 'Added medicine for nausea: a randomized phase 3 trial',
          publicText:
              'In this randomized phase 3 trial, 640 adult patients receiving '
              'chemotherapy were assigned to the added medicine or placebo. The '
              'primary end point was complete response, defined as no vomiting and no '
              'rescue medication during the five days after chemotherapy. Complete '
              'response occurred in 68 percent of patients in the added-medicine group '
              'and 52 percent in the placebo group. Side effects were mild; the most '
              'common was constipation.',
          publishedOn: testToday,
          pmid: '43000001',
        ),
      ]),
    );
    final result = await intake.run(
      knownClusterKeys: const {'nct:NCT01234567'},
      onlySources: const {'pubmed_major_journals'},
    );
    expect(
      result.report.candidates.single.reason,
      ScreenReason.studySeenBefore,
    );
  });
}

final class _FixedAdapter implements SourceAdapter {
  const _FixedAdapter(this.items);

  final List<FetchedItem> items;

  @override
  Future<List<FetchedItem>> fetch(
    SourceConfig source,
    AdapterContext context,
  ) async => items;
}
