import 'dart:convert';

import 'package:chairside_model/chairside_model.dart' show SourceAuthority;
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

import 'support/fake_net.dart';

Map<String, Object?> _json(String name) =>
    json.decode(fixture(name)) as Map<String, Object?>;

void main() {
  group('httpsLink', () {
    final base = Uri.parse('https://www.example.gov/feed.xml');

    test('resolves relative links', () {
      expect(httpsLink('/news/a', base), 'https://www.example.gov/news/a');
    });

    test('upgrades http on the source host only', () {
      expect(
        httpsLink('http://www.example.gov/news/a', base),
        'https://www.example.gov/news/a',
      );
      expect(
        httpsLink('http://example.gov/news/a', base),
        'https://example.gov/news/a',
      );
      expect(httpsLink('http://news.example.com/a', base), isNull);
    });

    test('refuses odd ports, credentials and other schemes', () {
      expect(httpsLink('https://www.example.gov:8443/a', base), isNull);
      expect(httpsLink('http://www.example.gov:8080/a', base), isNull);
      expect(httpsLink('https://user:pw@www.example.gov/a', base), isNull);
      expect(httpsLink('ftp://www.example.gov/a', base), isNull);
      expect(httpsLink('javascript:alert(1)', base), isNull);
      expect(httpsLink('   ', base), isNull);
    });

    test('drops the fragment and keeps the query', () {
      expect(
        httpsLink('https://www.example.gov/a?id=4#top', base),
        'https://www.example.gov/a?id=4',
      );
    });
  });

  group('parseSourceDate', () {
    test('reads the date as the source wrote it', () {
      expect(
        parseSourceDate('Tue, 15 Dec 2026 23:52:27 EST').toString(),
        '2026-12-15',
      );
      expect(
        parseSourceDate('2026-12-07T12:00:11+01:00').toString(),
        '2026-12-07',
      );
      expect(parseSourceDate('12/03/2026').toString(), '2026-12-03');
      expect(parseSourceDate('5 Dec 2026').toString(), '2026-12-05');
    });

    test('returns null for nonsense and impossible dates', () {
      expect(parseSourceDate(null), isNull);
      expect(parseSourceDate('soon'), isNull);
      expect(parseSourceDate('31 Foo 2026'), isNull);
      expect(parseSourceDate('2026-02-30'), isNull);
    });
  });

  group('feeds', () {
    test('reads RSS items, upgrading same-site links', () {
      final items = parseFeed(testSource(), fixture('feed_rss.xml'));
      expect(items.map((i) => i.url), [
        'https://www.example.gov/news/approves-lung-cancer-medicine',
        'https://www.example.gov/safety/counterfeit-device',
        'https://www.example.gov/news/older-notice',
      ]);
      expect(
        items.first.publicText,
        'The agency approved a medicine for adults with advanced lung cancer.',
      );
      expect(items.first.publishedOn.toString(), '2026-12-10');
      expect(items.last.title, 'Older notice about chemotherapy shortages');
    });

    test('reads Atom entries', () {
      final items = parseFeed(testSource(), fixture('feed_atom.xml'));
      expect(items, hasLength(2));
      expect(items.first.url, 'https://www.example.gov/safety/medicine-x');
      expect(items.first.publishedOn.toString(), '2026-12-07');
      expect(items.last.url, 'https://www.example.gov/safety/second');
    });

    test('rejects documents that are not feeds', () {
      expect(
        () => parseFeed(testSource(), '<html><body/></html>'),
        throwsA(isA<AdapterException>()),
      );
      expect(
        () => parseFeed(testSource(), 'not xml'),
        throwsA(isA<AdapterException>()),
      );
    });

    test('fetches through the safe fetcher, newest first, capped', () async {
      final transport = FakeTransport()
        ..on(
          'https://www.example.gov/feed.xml',
          FakeResponse.xml(fixture('feed_rss.xml')),
        );
      final items = await const FeedAdapter().fetch(
        testSource(maxItems: 2),
        AdapterContext(
          fetcher: fakeFetcher(transport),
          contact: _contact,
          today: testToday,
        ),
      );
      expect(items.map((i) => i.publishedOn.toString()), [
        '2026-12-14',
        '2026-12-10',
      ]);
    });
  });

  test('reads the FDA approvals table', () {
    final source = testSource(
      adapter: AdapterKind.fdaApprovalsTable,
      url: 'https://www.fda.gov/drugs/cancer-approvals/notifications',
    );
    final items = parseFdaApprovals(source, fixture('fda_approvals.html'));
    expect(items, hasLength(2));
    expect(
      items.first.url,
      'https://www.fda.gov/drugs/cancer-approvals/approves-medicine-a',
    );
    expect(items.first.title, 'FDA approves medicine A for multiple myeloma');
    expect(items.first.publishedOn.toString(), '2026-12-10');
    expect(items.first.publicText, startsWith('On December 10, 2026'));
    expect(
      () => parseFdaApprovals(source, '<html><body>No table</body></html>'),
      throwsA(isA<AdapterException>()),
    );
  });

  group('PubMed', () {
    final source = testSource(
      adapter: AdapterKind.pubmed,
      url: 'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/',
      tier: LicenseTier.abstractOnly,
      authority: SourceAuthority.peerReviewedJournal,
      query: const {'term': 'nausea[tiab]', 'days': 7},
    );

    test('keeps only valid PMIDs from a search', () {
      expect(pubmedIds(source, _json('pubmed_esearch.json')), [
        '43000001',
        '43000002',
      ]);
      expect(
        () => pubmedIds(source, {'error': 'API rate limit exceeded'}),
        throwsA(isA<AdapterException>()),
      );
    });

    test('reads records: abstract, identifiers, types and dates', () {
      final items = parsePubmed(source, fixture('pubmed_efetch.xml'));
      final first = items.first;
      expect(first.url, 'https://pubmed.ncbi.nlm.nih.gov/43000001/');
      expect(
        first.title,
        'Added medicine for chemotherapy nausea: a randomized trial.',
      );
      expect(first.publicText, contains('Background: Nausea remains common'));
      expect(first.publicText, contains('Results: Complete response'));
      expect(first.publicText, isNot(contains('Copyright')));
      expect(first.doi, '10.5555/exjo.2026.001');
      expect(first.nct, 'NCT01234567');
      expect(first.pmid, '43000001');
      expect(first.publisher, 'Ex J Oncol');
      expect(first.publicationTypes, ['Randomized Controlled Trial']);
      expect(first.publishedOn.toString(), '2026-12-12');

      final second = items.last;
      expect(second.publicText, isEmpty);
      expect(second.doi, '10.5555/exjo.2026.002');
      expect(second.publishedOn.toString(), '2026-11-30');
    });

    test('searches then fetches, sending tool and email', () async {
      final transport = FakeTransport()
        ..on(
          'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi',
          FakeResponse.json(_json('pubmed_esearch.json')),
        )
        ..on(
          'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi',
          FakeResponse.xml(fixture('pubmed_efetch.xml')),
        );
      final items = await const PubmedAdapter().fetch(
        source,
        AdapterContext(
          fetcher: fakeFetcher(transport),
          contact: _contact,
          today: testToday,
        ),
      );
      expect(items, hasLength(2));
      final search = transport.seen.first.uri.queryParameters;
      expect(search['term'], 'nausea[tiab]');
      expect(search['reldate'], '7');
      expect(search['tool'], 'chairside');
      expect(search['email'], 'editorial@example.org');
      expect(
        transport.seen.last.uri.queryParameters['id'],
        '43000001,43000002',
      );
    });
  });

  test('reads Europe PMC results', () {
    final source = testSource(
      adapter: AdapterKind.europePmc,
      tier: LicenseTier.abstractOnly,
    );
    final items = parseEuropePmc(source, _json('europe_pmc.json'));
    expect(items, hasLength(2));
    expect(items.first.url, 'https://europepmc.org/article/MED/43000003');
    expect(items.first.publicText, startsWith('Purpose\nPeople with myeloma'));
    expect(items.first.publisher, 'Ex Support Care');
    expect(
      items.first.publicationTypes,
      contains('Randomized Controlled Trial'),
    );
    expect(items.last.url, 'https://europepmc.org/article/PPR/PPR123');
    expect(items.last.doi, isNull);
  });

  test('reads ClinicalTrials.gov studies', () {
    final source = testSource(
      adapter: AdapterKind.clinicalTrials,
      lane: SourceLane.trialRegistry,
      authority: SourceAuthority.secondary,
    );
    final items = parseClinicalTrials(source, _json('ct_search.json'));
    expect(items.map((i) => i.nct), ['NCT05450692', 'NCT05130866']);
    final first = items.first;
    expect(first.url, 'https://clinicaltrials.gov/study/NCT05450692');
    expect(first.publishedOn.toString(), '2026-12-11');
    expect(first.publicText, contains('Overall status: COMPLETED.'));
    expect(
      first.publicText,
      contains(
        'Overall Survival (OS) (median), time frame: Up to 5 years. '
        'Medicine D: 10.5 months (9.1 to 12.0); '
        'Docetaxel: 9.4 months (8.0 to 10.9). '
        'Analysis: Hazard Ratio (HR) 0.88, 95% CI 0.74 to 1.05, '
        'p-value 0.16.',
      ),
    );
    expect(first.publicText, isNot(contains('Progression-free')));
    expect(first.registryMetadata, contains('overall_status: COMPLETED'));
    expect(
      first.registryMetadata,
      contains('primary_outcome: Overall survival (time frame: Up to 5 years)'),
    );
  });

  test('reads GOV.UK search results', () {
    final source = testSource(
      adapter: AdapterKind.govukSearch,
      url: 'https://www.gov.uk/api/search.json',
      tier: LicenseTier.openAccess,
    );
    final items = parseGovukSearch(source, _json('govuk.json'));
    expect(items.map((i) => i.url), [
      'https://www.gov.uk/government/news/regulator-approves-medicine-c',
      'https://www.gov.uk/guidance/something-else',
    ]);
    expect(items.first.publishedOn.toString(), '2026-12-10');
  });

  test('every adapter kind has an adapter', () {
    for (final kind in AdapterKind.values) {
      expect(adapterFor(kind), isA<SourceAdapter>());
    }
  });
}

const _contact = ContactSettings(
  tool: 'chairside',
  email: 'editorial@example.org',
  userAgent: 'chairside-test/1.0',
);
