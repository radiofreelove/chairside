import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_pages.dart';
import '../support/sources.dart';

final _today = day('2027-01-15');

Matcher _failsWith(String words) => throwsA(
  isA<SourceFormatException>().having((e) => '$e', 'message', contains(words)),
);

/// One invented PubMed record. No text here comes from a real paper.
String _article({
  String pmid = '90000001',
  String title =
      'A made-up trial of drug A&#x2009;+&#x2009;B in <i>BRCA1</i> cancer.',
  String abstract =
      '<AbstractText Label="METHODS">We gave 10<sup>6</sup> cells to 120 '
      'people.</AbstractText>'
      '<AbstractText Label="RESULTS">Survival was 12.5&#xa0;months '
      '(P&lt;0.001).</AbstractText>'
      '<CopyrightInformation>Copyright 2027 Nobody.</CopyrightInformation>',
  String articleDate =
      '<ArticleDate DateType="Electronic"><Year>2027</Year><Month>01</Month>'
      '<Day>09</Day></ArticleDate>',
  String pubDate = '<Year>2027</Year><Month>Feb</Month><Day>03</Day>',
  String history =
      '<PubMedPubDate PubStatus="received"><Year>2026</Year><Month>1</Month>'
      '<Day>1</Day></PubMedPubDate>'
      '<PubMedPubDate PubStatus="pubmed"><Year>2027</Year><Month>1</Month>'
      '<Day>10</Day><Hour>6</Hour></PubMedPubDate>',
  String journal =
      '<Title>The New England journal of medicine</Title>'
      '<ISOAbbreviation>N Engl J Med</ISOAbbreviation>',
  String databank =
      '<DataBankList><DataBank><DataBankName>ClinicalTrials.gov</DataBankName>'
      '<AccessionNumberList><AccessionNumber>NCT05550001</AccessionNumber>'
      '</AccessionNumberList></DataBank></DataBankList>',
  String ids =
      '<ArticleId IdType="pubmed">90000001</ArticleId>'
      '<ArticleId IdType="doi">10.5555/Made.Up.1</ArticleId>',
}) =>
    '<PubmedArticle><MedlineCitation><PMID Version="1">$pmid</PMID><Article>'
    '<Journal><JournalIssue><PubDate>$pubDate</PubDate></JournalIssue>$journal'
    '</Journal><ArticleTitle>$title</ArticleTitle>'
    '<Abstract>$abstract</Abstract>$databank<PublicationTypeList>'
    '<PublicationType UI="1">Journal Article</PublicationType>'
    '<PublicationType UI="2">Randomized Controlled Trial</PublicationType>'
    '</PublicationTypeList>$articleDate</Article>'
    '<OtherAbstract><AbstractText>Otro resumen.</AbstractText></OtherAbstract>'
    '</MedlineCitation><PubmedData><History>$history</History>'
    '<ArticleIdList>$ids</ArticleIdList>'
    '<ReferenceList><Reference><ArticleIdList>'
    '<ArticleId IdType="doi">10.5555/cited</ArticleId></ArticleIdList>'
    '</Reference></ReferenceList></PubmedData></PubmedArticle>';

String _articles(List<String> articles) =>
    '<?xml version="1.0" ?><!DOCTYPE PubmedArticleSet PUBLIC "-//NLM//DTD" '
    '"https://dtd.nlm.nih.gov/x.dtd"><PubmedArticleSet>${articles.join()}'
    '</PubmedArticleSet>';

FakePages _pubmed(List<String> articles, {Object? found}) => FakePages(
  (url) => url.path.endsWith('esearch.fcgi')
      ? fakePage(
          found ??
              {
                'esearchresult': {
                  'count': '2',
                  'idlist': ['90000001', '90000002'],
                },
              },
          type: 'application/json',
        )
      : fakePage(_articles(articles), type: 'text/xml'),
);

void main() {
  group('PubMed', () {
    final source = registry['pubmed_major_journals']!;

    Future<SourceRecord> only(String article) async {
      final items = await SourceReader(_pubmed([article]))
          .list(source, today: _today);
      return items.single.record;
    }

    test('is searched by entry date, then read in one request', () async {
      final pages = _pubmed([_article()]);
      await SourceReader(pages).list(source, today: _today);
      final [search, fetch] = pages.asked;
      expect(search.path, '/entrez/eutils/esearch.fcgi');
      expect(search.queryParameters, {
        'db': 'pubmed',
        'term': source.query,
        'datetype': 'edat',
        'reldate': '10',
        'retmax': '40',
        'retmode': 'json',
        'tool': 'chairside',
        'email': 'editorial@readchairside.com',
      });
      expect(fetch.path, '/entrez/eutils/efetch.fcgi');
      expect(fetch.queryParameters, {
        'db': 'pubmed',
        'id': '90000001,90000002',
        'retmode': 'xml',
        'tool': 'chairside',
        'email': 'editorial@readchairside.com',
      });
      expect(pages.spacings, everyElement(const Duration(milliseconds: 400)));
    });

    test('gives the title and abstract, and nothing else', () async {
      final items = await SourceReader(_pubmed([_article()]))
          .list(source, today: _today);
      expect(items.single.page, isNull);
      final record = items.single.record;
      expect(record.title, 'A made-up trial of drug A + B in BRCA1 cancer');
      expect(
        record.text,
        'METHODS: We gave 10^6 cells to 120 people.\n'
        'RESULTS: Survival was 12.5 months (P<0.001).',
      );
      expect(record.licenseTier, LicenseTier.abstractOnly);
      expect(record.authority, SourceAuthority.peerReviewedJournal);
      expect(record.regulator, isNull);
    });

    test('gives the numbers, labels, link, and journal', () async {
      final record = await only(_article());
      expect(
        record.identifiers,
        const SourceIdentifiers(
          doi: '10.5555/Made.Up.1',
          nct: 'NCT05550001',
          pmid: '90000001',
        ),
      );
      expect(record.publicationTypes, [
        'Journal Article',
        'Randomized Controlled Trial',
      ]);
      expect(record.url, 'https://doi.org/10.5555/Made.Up.1');
      expect(record.publisher, 'The New England Journal of Medicine');
    });

    test('links to PubMed when there is no DOI', () async {
      final record = await only(
        _article(ids: '<ArticleId IdType="pubmed">90000001</ArticleId>'),
      );
      expect(record.identifiers.doi, isNull);
      expect(record.url, 'https://pubmed.ncbi.nlm.nih.gov/90000001/');
    });

    test('keeps odd characters in a DOI link readable', () async {
      final record = await only(
        _article(
          ids:
              '<ArticleId IdType="doi">10.5555/(SICI)10(1999)85:1&lt;1::X&gt;'
              '3.0.CO;2-T</ArticleId>',
        ),
      );
      expect(
        record.identifiers.doi,
        '10.5555/(SICI)10(1999)85:1<1::X>3.0.CO;2-T',
      );
      expect(isPlainHttpsUrl(record.url), isTrue);
      expect(
        Uri.parse(record.url).pathSegments.join('/'),
        record.identifiers.doi,
      );
    });

    group('dates a record', () {
      for (final (name, article, expected) in [
        ('by its first electronic date', _article(), '2027-01-09'),
        (
          'by a full print date',
          _article(
            articleDate: '',
            pubDate: '<Year>2027</Year><Month>Jan</Month><Day>7</Day>',
          ),
          '2027-01-07',
        ),
        (
          'by a print date with a month number',
          _article(
            articleDate: '',
            pubDate: '<Year>2027</Year><Month>01</Month><Day>07</Day>',
          ),
          '2027-01-07',
        ),
        (
          'by the PubMed date when the print date is incomplete',
          _article(
            articleDate: '',
            pubDate: '<Year>2027</Year><Month>Jan</Month>',
          ),
          '2027-01-10',
        ),
        (
          'by the PubMed date when the print issue is still to come',
          _article(articleDate: ''),
          '2027-01-10',
        ),
      ]) {
        test(name, () async {
          expect((await only(article)).publishedOn, day(expected));
        });
      }
    });

    test('skips a record with no full date, title, or number', () async {
      final items = await SourceReader(
        _pubmed([
          _article(
            articleDate: '',
            history: '',
            pubDate: '<MedlineDate>2027 Jan-Feb</MedlineDate>',
          ),
          _article(title: ''),
          _article(pmid: ''),
          _article(),
        ]),
      ).list(source, today: _today);
      expect(items, hasLength(1));
    });

    test('names a trial only when there is exactly one', () async {
      String bank(List<String> numbers) =>
          '<DataBankList><DataBank>'
          '<DataBankName>ClinicalTrials.gov</DataBankName><AccessionNumberList>'
          '${[for (final n in numbers) '<AccessionNumber>$n</AccessionNumber>'].join()}'
          '</AccessionNumberList></DataBank></DataBankList>';
      String about(String text) => '<AbstractText>$text</AbstractText>';
      for (final (databank, abstract, expected) in [
        (bank(['NCT05550001', 'NCT05550002']), about('Text.'), null),
        (
          bank(['NCT05550001', 'NCT05550002']),
          about('Registered as NCT05550002.'),
          'NCT05550002',
        ),
        ('', about('Registered as NCT05550003.'), 'NCT05550003'),
        ('', about('We pooled NCT05550003 and NCT05550004.'), null),
        ('', about('Text.'), null),
      ]) {
        final record = await only(
          _article(databank: databank, abstract: abstract),
        );
        expect(record.identifiers.nct, expected, reason: '$databank $abstract');
      }
    });

    test('names well-known journals the way they write themselves', () async {
      for (final (title, short, expected) in [
        ('Lancet (London, England)', 'Lancet', 'The Lancet'),
        ('The Lancet. Oncology', 'Lancet Oncol', 'The Lancet Oncology'),
        (
          'Journal of clinical oncology : official journal of the American '
              'Society of Clinical Oncology',
          'J Clin Oncol',
          'Journal of Clinical Oncology',
        ),
        ('JAMA', 'JAMA', 'JAMA'),
        (
          'Supportive care in cancer : official journal of the Multinational '
              'Association of Supportive Care in Cancer',
          'Support Care Cancer',
          'Supportive Care in Cancer',
        ),
        (
          'The Cochrane database of systematic reviews',
          'Cochrane Database Syst Rev',
          'The Cochrane Database of Systematic Reviews',
        ),
        (
          'Acta oncologica (Stockholm, Sweden)',
          'Acta Oncol',
          'Acta Oncologica',
        ),
      ]) {
        final record = await only(
          _article(
            journal:
                '<Title>$title</Title>'
                '<ISOAbbreviation>$short</ISOAbbreviation>',
          ),
        );
        expect(record.publisher, expected);
      }
    });

    test('asks for nothing more when nothing is new', () async {
      final pages = _pubmed(
        [],
        found: {
          'esearchresult': {'count': '0', 'idlist': <String>[]},
        },
      );
      expect(await SourceReader(pages).list(source, today: _today), isEmpty);
      expect(pages.asked, hasLength(1));
    });

    test('is an error when the search fails', () async {
      for (final found in [
        {'error': 'API rate limit exceeded'},
        {
          'esearchresult': {'ERROR': 'Search Backend failed'},
        },
        {
          'esearchresult': {
            'idlist': ['1; drop'],
          },
        },
        '<html>',
      ]) {
        await expectLater(
          SourceReader(_pubmed([], found: found)).list(source, today: _today),
          _failsWith('pubmed_major_journals'),
          reason: '$found',
        );
      }
    });
  });

  group('Europe PMC', () {
    final source = registry['europe_pmc_open_access']!;

    Map<String, Object?> result({
      Object? title = 'A made-up trial of <i>exercise</i>.',
      Object? doi = '10.5555/epmc.1',
      Object? pmid = '90000009',
      Object? date = '2027-01-11',
      Object? text =
          '<h4>Background</h4>People felt tired. <h4>Results</h4>We saw a '
          'change of 3&nbsp;points in NCT05550009.',
    }) => {
      'title': title,
      'doi': doi,
      'pmid': pmid,
      'firstPublicationDate': date,
      'abstractText': text,
      'pubTypeList': {
        'pubType': ['Randomized Controlled Trial', 'Journal Article'],
      },
      'journalInfo': {
        'journal': {'title': 'BMC cancer', 'isoabbreviation': 'BMC Cancer'},
      },
    };

    FakePages answers(List<Object?> results) => FakePages(
      (_) => fakePage({
        'hitCount': results.length,
        'resultList': {'result': results},
      }),
    );

    test('is searched for the days in the window, newest first', () async {
      final pages = answers([result()]);
      await SourceReader(pages).list(source, today: _today);
      expect(pages.asked.single.queryParameters, {
        'query': '(${source.query}) AND FIRST_PDATE:[2027-01-05 TO 2027-01-15]',
        'resultType': 'core',
        'format': 'json',
        'pageSize': '25',
        'sort': 'FIRST_PDATE_D desc',
      });
    });

    test('gives the title and abstract with their numbers', () async {
      final items = await SourceReader(answers([result()]))
          .list(source, today: _today);
      expect(items.single.page, isNull);
      final record = items.single.record;
      expect(record.title, 'A made-up trial of exercise');
      expect(
        record.text,
        'Background\nPeople felt tired.\nResults\n'
        'We saw a change of 3 points in NCT05550009.',
      );
      expect(
        record.identifiers,
        const SourceIdentifiers(
          doi: '10.5555/epmc.1',
          nct: 'NCT05550009',
          pmid: '90000009',
        ),
      );
      expect(record.publishedOn, day('2027-01-11'));
      expect(record.publicationTypes, contains('Randomized Controlled Trial'));
      expect(record.publisher, 'BMC Cancer');
      expect(record.url, 'https://doi.org/10.5555/epmc.1');
    });

    test('links to Europe PMC when there is no DOI', () async {
      final items = await SourceReader(answers([result(doi: null)]))
          .list(source, today: _today);
      expect(
        items.single.record.url,
        'https://europepmc.org/article/MED/90000009',
      );
    });

    test('skips a result that lacks a part', () async {
      final items = await SourceReader(
        answers([
          result(title: null),
          result(text: null),
          result(date: '2027'),
          result(doi: null, pmid: null),
          'nonsense',
          result(),
        ]),
      ).list(source, today: _today);
      expect(items, hasLength(1));
    });

    test('is an error when the answer has another shape', () async {
      final pages = FakePages((_) => fakePage({'errCode': 404}));
      await expectLater(
        SourceReader(pages).list(source, today: _today),
        _failsWith('europe_pmc_open_access sent an answer in an unknown shape'),
      );
    });
  });
}
