// The source re-check, the weekly retraction sweep, and the publish job's
// look at each source just before signing.
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

import 'support/fake_net.dart';
import 'support/publish_fixtures.dart';

const _doi = '10.5555/x';
const _doiUrl = 'https://api.crossref.org/v1/works/10.5555%2Fx';
const _nct = 'NCT01234567';
const _nctUrl = 'https://clinicaltrials.gov/api/v2/studies/$_nct';

Map<String, Object?> _work({List<String> updatedBy = const []}) => {
  'message': {
    'DOI': _doi,
    'updated-by': [
      for (final type in updatedBy) {'type': type, 'DOI': '10.5555/notice'},
    ],
  },
};

final class _FakeSweepDesk implements SweepDesk {
  _FakeSweepDesk(this.stories, {this.alreadyFlagged = const {}});

  final List<SweepStory> stories;
  final Set<String> alreadyFlagged;
  final flags = <String, String>{};
  ({RunStatus status, Map<String, Object?> counts, String? reason})? finished;
  DateTime? since;

  @override
  Future<int> startSweepRun({String? githubRunId}) async => 7;

  @override
  Future<List<SweepStory>> storiesToSweep(DateTime since) async {
    this.since = since;
    return stories;
  }

  @override
  Future<bool> flagStory(String draftId, String reason) async {
    if (alreadyFlagged.contains(draftId)) return false;
    flags[draftId] = reason;
    return true;
  }

  @override
  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  }) async {
    finished = (status: status, counts: counts, reason: stopReason);
  }
}

SweepStory _story(int n, {String? doi, String? nct}) => SweepStory(
  id: uuid(n),
  headline: 'Story $n',
  publishedAt: DateTime.utc(2026, 12, 1),
  doi: doi,
  nct: nct,
);

void main() {
  late FakeTransport transport;
  late SourceRechecker rechecker;

  setUp(() {
    transport = FakeTransport();
    final fetcher = fakeFetcher(transport);
    rechecker = SourceRechecker(
      crossref: CrossrefClient(fetcher, mailto: 'editorial@example.org'),
      trials: ClinicalTrialsLookup(fetcher),
    );
  });

  void crossref(Map<String, Object?> work, {int status = 200}) =>
      transport.on(_doiUrl, FakeResponse.json(work, statusCode: status));

  void trial({String fixtureName = 'ct_study_terminated.json'}) => transport.on(
    _nctUrl,
    FakeResponse(
      200,
      body: fixture(fixtureName),
      headers: const {'content-type': 'application/json'},
    ),
  );

  group('SourceRechecker', () {
    test('finds retractions, withdrawals, removals and concerns', () async {
      for (final (type, words) in [
        ('retraction', 'a retraction'),
        ('withdrawal', 'a withdrawal'),
        ('removal', 'a removal'),
        ('expression_of_concern', 'an expression of concern'),
      ]) {
        transport.routes.clear();
        crossref(_work(updatedBy: [type]));
        final result = await rechecker.check(doi: _doi);
        expect(result.clear, isFalse, reason: type);
        expect(result.reasons.single, 'Crossref lists $words for DOI $_doi');
      }
    });

    test('ignores a correction or a new version', () async {
      crossref(_work(updatedBy: ['correction', 'new_version']));
      final result = await rechecker.check(doi: _doi);
      expect(result.clear, isTrue);
      expect(result.unavailable, isEmpty);
    });

    test('finds a trial that stopped', () async {
      trial();
      final result = await rechecker.check(nct: _nct);
      expect(result.reasons.single, contains('$_nct as terminated'));
    });

    test('finds a trial record that is gone', () async {
      final result = await rechecker.check(nct: _nct);
      expect(result.reasons.single, contains('no longer has record $_nct'));
    });

    test('a DOI Crossref does not know is not a finding', () async {
      crossref(const {}, status: 404);
      expect((await rechecker.check(doi: _doi)).clear, isTrue);
    });

    test('notes a service it could not reach', () async {
      crossref(const {}, status: 503);
      final result = await rechecker.check(doi: _doi);
      expect(result.clear, isTrue);
      expect(result.unavailable.single, startsWith('Crossref'));
    });
  });

  group('RetractionSweep', () {
    test('flags what changed and counts the rest', () async {
      crossref(_work(updatedBy: ['retraction']));
      trial();
      final desk = _FakeSweepDesk(
        [
          _story(1, doi: _doi),
          _story(2, nct: _nct),
          _story(3),
          _story(4, doi: _doi),
        ],
        alreadyFlagged: {uuid(4)},
      );
      final report = await RetractionSweep(
        desk: desk,
        rechecker: rechecker,
        now: () => DateTime.utc(2026, 12, 21, 9, 23),
      ).run();
      expect(report.runId, 7);
      expect(report.checked, 3);
      expect(report.flagged, [uuid(1), uuid(2)]);
      expect(report.withoutIdentifiers, 1);
      expect(desk.flags[uuid(1)], startsWith('Weekly sweep: Crossref lists'));
      expect(desk.flags[uuid(2)], contains('terminated'));
      expect(desk.since, DateTime.utc(2025, 12, 21, 9, 23));
      expect(desk.finished?.status, RunStatus.succeeded);
      expect(desk.finished?.counts, {
        'checked': 3,
        'flagged': 2,
        'unavailable': 0,
        'without_identifiers': 1,
      });
    });

    test('an outage flags nothing and is counted', () async {
      crossref(const {}, status: 503);
      final desk = _FakeSweepDesk([_story(1, doi: _doi)]);
      final report = await RetractionSweep(
        desk: desk,
        rechecker: rechecker,
      ).run();
      expect(report.flagged, isEmpty);
      expect(report.unavailable, 1);
      expect(desk.finished?.status, RunStatus.succeeded);
    });
  });

  group('the publish job looks again before signing', () {
    final log = <String>[];

    test('stops on a retraction found since drafting', () async {
      crossref(_work(updatedBy: ['retraction']));
      final story = goodStory(1);
      final problems = await recheckSources(
        [_withDoi(story)],
        rechecker,
        log.add,
      );
      expect(problems.single, contains('Crossref lists a retraction'));
      expect(problems.single, contains(uuid(1)));
    });

    test('lets a short outage pass a source checked at intake', () async {
      crossref(const {}, status: 503);
      final problems = await recheckSources(
        [
          _withDoi(
            goodStory(1),
            integrity: {
              'crossref': {'found': true},
            },
          ),
        ],
        rechecker,
        log.add,
      );
      expect(problems, isEmpty);
      expect(log.last, contains('passed at intake'));
    });

    test('stops when a source was never checked and still cannot be', () async {
      crossref(const {}, status: 503);
      final problems = await recheckSources(
        [
          _withDoi(
            goodStory(1),
            integrity: {'crossref': 'unavailable: HTTP 503'},
          ),
        ],
        rechecker,
        log.add,
      );
      expect(problems.single, contains('never checked there'));
    });

    test('a clean source passes', () async {
      crossref(_work());
      expect(
        await recheckSources([_withDoi(goodStory(1))], rechecker, log.add),
        isEmpty,
      );
    });
  });
}

/// [story] with a DOI on its source and the given intake results.
StoryForPublish _withDoi(
  StoryForPublish story, {
  Map<String, Object?> integrity = const {},
}) => StoryForPublish(
  id: story.id,
  status: story.status,
  retraction: story.retraction,
  gatePasses: story.gatePasses,
  editionDate: story.editionDate,
  approvedAt: story.approvedAt,
  composite: story.composite,
  cancerTag: story.cancerTag,
  evidenceStage: story.evidenceStage,
  jurisdiction: story.jurisdiction,
  approvalPathway: story.approvalPathway,
  isSupportiveCare: story.isSupportiveCare,
  badge: story.badge,
  headline: story.headline,
  whyItMatters: story.whyItMatters,
  layerTwoBody: story.layerTwoBody,
  studyContext: story.studyContext,
  glossary: story.glossary,
  primarySource: story.primarySource,
  correctionNote: story.correctionNote,
  modelScores: story.modelScores,
  textChangedAt: story.textChangedAt,
  candidate: DeskCandidate(
    id: story.candidate.id,
    sourceId: story.candidate.sourceId,
    url: story.candidate.url,
    title: story.candidate.title,
    licenseTier: story.candidate.licenseTier,
    status: story.candidate.status,
    attempts: story.candidate.attempts,
    publicText: story.candidate.publicText,
    publisher: story.candidate.publisher,
    publishedOn: story.candidate.publishedOn,
    doi: _doi,
    pmid: story.candidate.pmid,
  ),
  fetchedAt: story.fetchedAt,
  integrity: integrity,
);
