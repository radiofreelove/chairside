import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';

import 'fake_pages.dart';
import 'sources.dart';
import 'study_records.dart';

/// Every public site that the committed sources and checks read, with only
/// invented items on it.
final class FakeWeb {
  /// The numbers of the journal papers that PubMed lists.
  final List<int> papers = [];

  /// The numbers of the approvals that the FDA lists.
  final List<int> approvals = [];

  /// Kinds of notices that Crossref lists for a DOI.
  final Map<String, List<String>> notices = {};

  /// Hosts that do not answer.
  final Set<String> down = {};

  /// Every address that was asked for.
  final List<Uri> asked = [];

  /// The day on which every item came out.
  String published = '2027-01-10';

  /// The DOI of the paper [number].
  static String doi(int number) => '10.5555/example.$number';

  /// The pages as the engine reads them.
  FakePages get pages => FakePages(_answer);

  FetchedPage _answer(Uri url) {
    asked.add(url);
    if (down.contains(url.host)) {
      throw PageFetchException('The connection to ${url.host} failed.');
    }
    return switch (url.host) {
      'www.fda.gov' when !url.path.endsWith('.xml') => _fda(url),
      'www.fda.gov' ||
      'www.ema.europa.eu' ||
      'www.cancer.gov' => fakePage(_emptyFeed, type: 'application/rss+xml'),
      'www.gov.uk' => _json({'total': 0, 'results': <Object?>[]}),
      'eutils.ncbi.nlm.nih.gov' => _pubmed(url),
      'www.ebi.ac.uk' when url.path.endsWith('/datalinks') => _json({
        'dataLinkList': <String, Object?>{},
      }),
      'www.ebi.ac.uk' => _json({
        'hitCount': 0,
        'resultList': {'result': <Object?>[]},
      }),
      'clinicaltrials.gov' => _json({'studies': <Object?>[]}),
      'api.crossref.org' => _crossref(url),
      _ => throw StateError('Not expected: $url'),
    };
  }

  FetchedPage _crossref(Uri url) {
    if (url.pathSegments.length == 1 && url.pathSegments.single == 'works') {
      final filter = url.queryParameters['filter'] ?? '';
      final dois = [
        for (final part in filter.split(','))
          if (part.startsWith('doi:')) part.substring(4),
      ];
      return _json({
        'message': {
          'items': [
            for (final doi in dois)
              {
                'DOI': doi,
                'title': ['A title.'],
                'updated-by': [
                  for (final type in notices[doi] ?? const <String>[])
                    {'type': type},
                ],
              },
          ],
        },
      });
    }
    final doi = url.pathSegments.skip(1).join('/');
    return _json({
      'message': {
        'DOI': doi,
        'title': ['A title.'],
        'updated-by': [
          for (final type in notices[doi] ?? const <String>[]) {'type': type},
        ],
      },
    });
  }

  static FetchedPage _json(Object body) =>
      fakePage(body, type: 'application/json');

  static const _emptyFeed =
      '<?xml version="1.0"?><rss version="2.0"><channel><title>A feed</title>'
      '<link>https://www.fda.gov/</link></channel></rss>';

  FetchedPage _fda(Uri url) {
    final date = CalendarDate.parse(published);
    String two(int number) => '$number'.padLeft(2, '0');
    if (url.path != registry['fda_oncology_approvals']!.endpoint.path) {
      return fakePage(
        '<html><body><main><h1>An approval</h1><p>$inventedAbstract</p></main>'
        '</body></html>',
      );
    }
    return fakePage(
      '<main><table><thead><tr><th>Webpage</th><th>Description</th>'
      '<th>Date</th></tr></thead><tbody>'
      '${[for (final number in approvals) '<tr><td><a href="/drugs/approval-$number">'
            'FDA approves zelvorafine $number for lung cancer</a></td>'
            '<td>The FDA approved zelvorafine.</td>'
            '<td>${two(date.month)}/${two(date.day)}/${date.year}</td></tr>'].join()}'
      '<tr><td><a href="/drugs/old">An old approval</a></td><td>Old.</td>'
      '<td>01/05/2020</td></tr></tbody></table></main>',
    );
  }

  FetchedPage _pubmed(Uri url) {
    final query = url.queryParameters;
    if (url.path.endsWith('esearch.fcgi')) {
      final isJournals =
          query['term'] == registry['pubmed_major_journals']!.query;
      return _json({
        'esearchresult': {
          'idlist': [
            if (isJournals)
              for (final number in papers) '${90000000 + number}',
          ],
        },
      });
    }
    return fakePage(
      '<?xml version="1.0" ?><PubmedArticleSet>'
      '${[for (final id in query['id']!.split(',')) _article(int.parse(id) - 90000000)].join()}'
      '</PubmedArticleSet>',
      type: 'text/xml',
    );
  }

  String _article(int number) {
    final [year, month, day] = published.split('-');
    return '<PubmedArticle><MedlineCitation>'
        '<PMID Version="1">${90000000 + number}</PMID><Article><Journal>'
        '<JournalIssue><PubDate><Year>$year</Year></PubDate></JournalIssue>'
        '<Title>Example Journal of Oncology</Title></Journal>'
        '<ArticleTitle>Study $number of zelvorafine for nausea after lung '
        'cancer surgery.</ArticleTitle>'
        '<Abstract><AbstractText>$inventedAbstract</AbstractText></Abstract>'
        '<PublicationTypeList><PublicationType UI="2">Randomized Controlled '
        'Trial</PublicationType></PublicationTypeList>'
        '<ArticleDate DateType="Electronic"><Year>$year</Year>'
        '<Month>$month</Month><Day>$day</Day></ArticleDate></Article>'
        '</MedlineCitation><PubmedData><ArticleIdList>'
        '<ArticleId IdType="doi">${doi(number)}</ArticleId>'
        '</ArticleIdList></PubmedData></PubmedArticle>';
  }
}
