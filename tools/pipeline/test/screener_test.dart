import 'package:chairside_model/chairside_model.dart' show CalendarDate;
import 'package:chairside_model/chairside_model.dart' as model;
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:chairside_rules/chairside_rules.dart' show canonicalUrlKey;
import 'package:test/test.dart';

import 'support/fake_net.dart';

const _substance =
    'In this randomized phase 3 trial, 640 adult patients receiving '
    'chemotherapy were assigned to the added medicine or placebo. The '
    'primary end point was complete response, defined as no vomiting and no '
    'rescue medication during the five days after chemotherapy. Complete '
    'response occurred in 68 percent of patients in the added-medicine group '
    'and 52 percent in the placebo group.';

CalendarDate _day(String text) => CalendarDate.tryParse(text)!;

FetchedItem _item({
  SourceConfig? source,
  String url = 'https://www.example.gov/news/a',
  String title = 'Added medicine for chemotherapy nausea: a randomized trial',
  String text = _substance,
  String published = '2026-12-12',
  String? doi,
  String? nct,
  String? pmid,
}) => FetchedItem(
  source: source ?? testSource(),
  url: url,
  title: title,
  publicText: text,
  publishedOn: published.isEmpty ? null : _day(published),
  doi: doi,
  nct: nct,
  pmid: pmid,
);

void main() {
  late FakeTransport transport;
  late Screener screener;

  setUp(() {
    transport = FakeTransport();
    screener = Screener(fetcher: fakeFetcher(transport), today: testToday);
  });

  test('keeps a fresh, substantive human study', () async {
    final report = await screener.screen([_item()]);
    final only = report.candidates.single;
    expect(only.status, CandidateStatus.awaitingTriage);
    expect(only.urlKey, canonicalUrlKey('https://www.example.gov/news/a'));
    expect(only.clusterKey, only.urlKey);
  });

  test('skips URLs the desk knows and repeats in the batch', () async {
    final known = canonicalUrlKey('https://www.example.gov/news/known')!;
    final report = await screener.screen(
      [
        _item(url: 'https://www.example.gov/news/known'),
        _item(url: 'https://www.example.gov/news/a'),
        _item(url: 'https://example.gov/news/a/?utm_source=feed'),
      ],
      knownUrlKeys: {known},
    );
    expect(report.alreadyKnown, 1);
    expect(report.repeated, 1);
    expect(report.candidates, hasLength(1));
  });

  test('requires cancer words only where the source asks', () async {
    final broad = testSource(id: 'broad', requireOncologyTerms: true);
    final report = await screener.screen([
      _item(
        source: broad,
        url: 'https://www.example.gov/1',
        title: 'Recall of a blood pressure monitor',
        text: _substance.replaceAll('chemotherapy', 'treatment'),
      ),
      _item(
        source: broad,
        url: 'https://www.example.gov/2',
        title: 'Recall of an infusion pump used for chemotherapy',
      ),
    ]);
    expect(report.candidates.first.reason, ScreenReason.notOncology);
    expect(report.candidates.last.active, isTrue);
  });

  test(
    'drops undated and stale items, with the longer review window',
    () async {
      final report = await screener.screen([
        _item(url: 'https://www.example.gov/undated', published: ''),
        _item(url: 'https://www.example.gov/old', published: '2026-11-10'),
        _item(
          url: 'https://www.example.gov/review',
          published: '2026-10-01',
          title: 'Added medicine for nausea: a systematic review',
        ),
        _item(url: 'https://www.example.gov/tomorrow', published: '2026-12-16'),
      ]);
      expect(report.candidates.map((c) => c.reason), [
        ScreenReason.undated,
        ScreenReason.stale,
        null,
        null,
      ]);
    },
  );

  test('applies the prefilter and stores its reason', () async {
    final report = await screener.screen([
      _item(title: 'Erratum: added medicine for nausea'),
    ]);
    expect(report.candidates.single.status, CandidateStatus.filteredOut);
    expect(report.candidates.single.reason, 'erratum_or_correction');
  });

  test('keeps one candidate per study, the most authoritative', () async {
    final journal = testSource(
      id: 'journal',
      authority: model.SourceAuthority.peerReviewedJournal,
    );
    final registry = testSource(
      id: 'registry',
      authority: model.SourceAuthority.secondary,
    );
    final report = await screener.screen([
      _item(
        source: registry,
        url: 'https://clinicaltrials.gov/study/NCT01234567',
        nct: 'NCT01234567',
      ),
      _item(
        source: journal,
        url: 'https://pubmed.ncbi.nlm.nih.gov/43000001/',
        pmid: '43000001',
        nct: 'NCT01234567',
      ),
      _item(
        source: journal,
        url: 'https://europepmc.org/article/MED/43000001',
        pmid: '43000001',
      ),
    ]);
    final statuses = report.candidates.map((c) => (c.item.source.id, c.reason));
    expect(statuses, [
      ('registry', ScreenReason.sameStudy),
      ('journal', null),
      ('journal', ScreenReason.sameStudy),
    ]);
    expect(report.candidates.map((c) => c.clusterKey).toSet(), {
      'nct:NCT01234567',
    });
  });

  test('drops a study the desk has already seen', () async {
    final report = await screener.screen(
      [_item(doi: '10.5555/exjo.2026.001')],
      knownClusterKeys: {'doi:10.5555/exjo.2026.001'},
    );
    expect(report.candidates.single.reason, ScreenReason.studySeenBefore);
  });

  test('drops a study seen under any shared identifier when its primary key changed', () async {
    final report = await screener.screen(
      [_item(doi: '10.1000/abc', nct: 'NCT01234567')],
      knownClusterKeys: {'nct:NCT01234567'},
    );
    expect(report.candidates.single.reason, ScreenReason.studySeenBefore);
  });

  group('item pages', () {
    final pages = testSource(id: 'pages', fetchItemPages: true);

    test('replace short summaries with the page text', () async {
      transport.on(
        'https://www.example.gov/news/a',
        FakeResponse.html(
          '<html><body><nav>Menu</nav><main><h1>Title</h1>'
          '<p>$_substance</p><p>More detail.</p></main></body></html>',
        ),
      );
      final report = await screener.screen([
        _item(source: pages, text: 'Short summary about chemotherapy.'),
      ]);
      final only = report.candidates.single;
      expect(only.active, isTrue);
      expect(only.item.publicText, startsWith('Title\n\nIn this randomized'));
      expect(only.item.publicText, isNot(contains('Menu')));
      expect(only.integrity['page'], 'fetched');
      expect(report.pagesFetched, 1);
    });

    test('are fetched only for items that survived the cheap checks', () async {
      await screener.screen([_item(source: pages, published: '2026-01-01')]);
      expect(transport.seen, isEmpty);
    });

    test('are never fetched for abstract-only sources', () async {
      final closed = testSource(
        id: 'closed',
        fetchItemPages: true,
        tier: LicenseTier.abstractOnly,
      );
      await screener.screen([_item(source: closed)]);
      expect(transport.seen, isEmpty);
    });

    test('that fail leave the summary and note the failure', () async {
      final report = await screener.screen([_item(source: pages)]);
      final only = report.candidates.single;
      expect(only.item.publicText, _substance);
      expect(only.integrity['page'], startsWith('failed'));
      expect(report.pageFailures, 1);
    });

    test('are capped per source', () async {
      final capped = Screener(
        fetcher: fakeFetcher(transport),
        today: testToday,
        maxPagesPerSource: 2,
      );
      await capped.screen([
        for (var i = 0; i < 5; i++)
          _item(source: pages, url: 'https://www.example.gov/news/$i'),
      ]);
      expect(transport.seen, hasLength(2));
    });
  });

  test('mentionsOncology matches whole words only', () {
    expect(mentionsOncology('A new leukemia treatment'), isTrue);
    expect(mentionsOncology('Metastatic disease'), isTrue);
    expect(mentionsOncology('CAR-T cell therapy'), isTrue);
    expect(mentionsOncology('Cancellation of a meeting'), isFalse);
    expect(mentionsOncology('A blood pressure monitor recall'), isFalse);
  });
}
