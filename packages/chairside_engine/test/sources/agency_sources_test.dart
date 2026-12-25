import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:chairside_engine/src/sources/fda_approvals.dart';
import 'package:chairside_engine/src/sources/source_visit.dart';
import 'package:test/test.dart';

import '../support/fake_pages.dart';
import '../support/sources.dart';

final _today = day('2027-01-15');

Matcher _failsWith(String words) => throwsA(
  isA<SourceFormatException>().having((e) => '$e', 'message', contains(words)),
);

String _row(String href, String title, String about, String date) =>
    '<tr><td><a href="$href">$title</a></td><td>$about</td>'
    '<td>$date</td></tr>';

String _approvals(List<String> rows) =>
    '<main><p>Intro</p><table><thead><tr><th>Webpage</th><th>Description</th>'
    '<th>Date</th></tr></thead><tbody>${rows.join()}</tbody></table></main>';

String _rss(List<String> items) =>
    '<?xml version="1.0" encoding="utf-8"?><rss version="2.0"><channel>'
    '<title>A feed</title><link>https://www.fda.gov/</link>'
    '${items.join()}</channel></rss>';

String _item({
  String title = 'A recall of a cancer medicine',
  String link = 'http://www.fda.gov/safety/a-recall',
  String about = 'What to know.',
  String date = 'Thu, 14 Jan 2027 23:34:36 EST',
}) =>
    '<item><title>$title</title><link>$link</link>'
    '<description>$about</description><pubDate>$date</pubDate>'
    '<guid isPermaLink="true">$link</guid></item>';

void main() {
  group('the FDA approvals table', () {
    final source = registry['fda_oncology_approvals']!;

    test('gives one record for each row', () async {
      final pages = FakePages(
        (_) => fakePage(
          _approvals([
            _row(
              '/drugs/cancer-approvals/fda-approves-a',
              'FDA approves drug A &amp; B',
              'On January 12, 2027, the FDA approved drug A.',
              '01/12/2027',
            ),
            _row('/drugs/b', 'FDA approves drug B', 'Text.', '1/5/2027'),
          ]),
        ),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      expect(pages.asked, [source.endpoint]);
      expect(pages.spacings, [source.minSpacing]);
      expect(items, hasLength(2));
      final record = items.first.record;
      expect(record.sourceId, 'fda_oncology_approvals');
      expect(record.authority, SourceAuthority.usFda);
      expect(record.title, 'FDA approves drug A & B');
      expect(record.text, 'On January 12, 2027, the FDA approved drug A.');
      expect(
        record.url,
        'https://www.fda.gov/drugs/cancer-approvals/fda-approves-a',
      );
      expect(record.publishedOn, day('2027-01-12'));
      expect(record.publisher, 'US Food and Drug Administration');
      expect(record.licenseTier, LicenseTier.publicDomain);
      expect(record.regulator, Jurisdiction.us);
      expect(record.identifiers, const SourceIdentifiers());
      expect('${items.first.page}', record.url);
      expect(items.last.record.publishedOn, day('2027-01-05'));
    });

    test('skips rows without a link, a date, or a page of its own', () async {
      final pages = FakePages(
        (_) => fakePage(
          _approvals([
            '<tr><td>No link</td><td>x</td><td>01/12/2027</td></tr>',
            _row('/a', 'No date', 'x', 'Soon'),
            _row('/b', 'A day that does not exist', 'x', '02/30/2027'),
            _row(
              'https://www.prnewswire.com/c',
              'Elsewhere',
              'x',
              '01/12/2027',
            ),
            _row('/d', '', 'No title', '01/12/2027'),
            _row('/e', 'Good', 'x', '01/12/2027'),
          ]),
        ),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      expect([for (final item in items) item.record.title], ['Good']);
    });

    test('stops at the limit', () async {
      final pages = FakePages(
        (_) => fakePage(
          _approvals([
            for (var i = 0; i < 40; i++)
              _row('/drugs/$i', 'Approval $i', 'x', '01/12/2027'),
          ]),
        ),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      expect(items, hasLength(source.maxItems));
      expect(items.last.record.title, 'Approval 14');
    });

    test('listFdaApprovals stops at maxItems while skipping invalid rows before the limit', () async {
      final rows = <String>[
        '<tr><td>No link</td><td>x</td><td>01/12/2027</td></tr>',
        _row('/bad-date', 'Bad date', 'x', 'Soon'),
        for (var i = 0; i < 5; i++)
          _row(
            '/drugs/$i',
            'Approval $i',
            'Dose 75 mg/m<sup>2</sup>.',
            '01/12/2027',
          ),
        _row('https://www.prnewswire.com/other', 'Off-site', 'x', '01/12/2027'),
        _row('/empty-title', '', 'No title', '01/12/2027'),
        for (var i = 5; i < 40; i++)
          _row('/drugs/$i', 'Approval $i', 'Summary $i.', '01/12/2027'),
      ];
      final pages = FakePages((_) => fakePage(_approvals(rows)));
      final items = await listFdaApprovals(SourceVisit(source, pages));
      expect(items, hasLength(source.maxItems));
      expect(items.first.record.title, 'Approval 0');
      expect(items.first.record.text, 'Dose 75 mg/m2.');
      expect(items.last.record.title, 'Approval ${source.maxItems - 1}');
    });

    test('is an error when the page has no table', () async {
      final pages = FakePages((_) => fakePage('<main>Moved</main>'));
      await expectLater(
        SourceReader(pages).list(source, today: _today),
        _failsWith('fda_oncology_approvals has no table'),
      );
    });

    test('is an error when no row can be read', () async {
      final pages = FakePages((_) => fakePage(_approvals([])));
      await expectLater(
        SourceReader(pages).list(source, today: _today),
        _failsWith('fda_oncology_approvals lists nothing'),
      );
    });
  });

  group('an RSS feed', () {
    final source = registry['fda_medwatch']!;

    test('gives one record for each item', () async {
      final pages = FakePages(
        (_) => fakePage(
          _rss([
            _item(
              title: 'Recall &amp; notice: a cancer medicine ',
              about: 'Tablets &lt;b&gt;may break&lt;/b&gt;&lt;br&gt;Stop.',
            ),
          ]),
          type: 'application/rss+xml',
        ),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      final record = items.single.record;
      expect(record.title, 'Recall & notice: a cancer medicine');
      expect(record.text, 'Tablets may break\nStop.');
      expect(record.url, 'https://www.fda.gov/safety/a-recall');
      expect('${items.single.page}', record.url);
    });

    test('keeps the day as the publisher wrote it', () async {
      for (final (date, expected) in [
        ('Thu, 14 Jan 2027 23:34:36 EST', '2027-01-14'),
        ('Tue, 22 Dec 2026 00:00:00 EST', '2026-12-22'),
        ('Mon, 21 Dec 2026 00:16:03 +0100', '2026-12-21'),
        ('1 Jan 2027 12:00:00 +0000', '2027-01-01'),
      ]) {
        final pages = FakePages((_) => fakePage(_rss([_item(date: date)])));
        final items = await SourceReader(pages).list(source, today: _today);
        expect(items.single.record.publishedOn, day(expected), reason: date);
      }
    });

    test('skips items that lack a part or point elsewhere', () async {
      final pages = FakePages(
        (_) => fakePage(
          _rss([
            _item(title: ''),
            _item(link: ''),
            _item(date: 'Yesterday'),
            _item(link: 'https://www.businesswire.com/x'),
            _item(link: 'https://www.fda.gov.example.org/x'),
            _item(title: 'Good'),
          ]),
        ),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      expect([for (final item in items) item.record.title], ['Good']);
    });

    test('may be empty', () async {
      final pages = FakePages((_) => fakePage(_rss([])));
      expect(await SourceReader(pages).list(source, today: _today), isEmpty);
    });

    test('may be Atom', () async {
      final pages = FakePages(
        (_) => fakePage('''
<feed xmlns="http://www.w3.org/2005/Atom"><title>News</title>
<entry><title type="html">A &lt;i&gt;title&lt;/i&gt;</title>
<link rel="self" href="https://www.fda.gov/feed"/>
<link rel="alternate" href="https://www.fda.gov/news/a"/>
<updated>2027-01-14T10:00:00Z</updated>
<published>2027-01-12T10:00:00Z</published>
<summary>Words.</summary></entry></feed>'''),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      final record = items.single.record;
      expect(record.title, 'A title');
      expect(record.url, 'https://www.fda.gov/news/a');
      expect(record.publishedOn, day('2027-01-12'));
      expect(record.text, 'Words.');
    });

    for (final (name, body) in [
      ('not XML', 'Service unavailable'),
      ('another kind of XML', '<html><body>Hello</body></html>'),
    ]) {
      test('is an error when it is $name', () async {
        final pages = FakePages((_) => fakePage(body));
        await expectLater(
          SourceReader(pages).list(source, today: _today),
          _failsWith('fda_medwatch is not a feed'),
        );
      });
    }

    test('is an error when the server refuses', () async {
      final pages = FakePages((_) => fakePage('No', status: 403));
      await expectLater(
        SourceReader(pages).list(source, today: _today),
        _failsWith('fda_medwatch answered with status 403'),
      );
    });
  });

  group('the page behind an item', () {
    final source = registry['nci_news_releases']!;
    final item = ListedItem(
      record: SourceRecord(
        sourceId: source.id,
        authority: source.authority,
        title: 'A trial',
        text: 'Summary.',
        url: 'https://www.cancer.gov/news-events/a',
        publishedOn: day('2027-01-12'),
        identifiers: const SourceIdentifiers(),
        publisher: source.publisher!,
        licenseTier: source.licenseTier,
      ),
      page: Uri.parse('https://www.cancer.gov/news-events/a'),
    );

    Future<SourceRecord?> open(FetchedPage page) =>
        SourceReader(FakePages((_) => page)).open(source, item);

    test(
      'gives its article text and the numbers that name the study',
      () async {
        final record = await open(
          fakePage(
            '<main><nav>Menu</nav><p>In trial NCT05550001, people did well.</p>'
            '<p>See the <a href="https://doi.org/10.5555/abc.1">paper</a>.</p>'
            '</main>',
          ),
        );
        expect(
          record!.text,
          'In trial NCT05550001, people did well.\nSee the paper.',
        );
        expect(record.title, 'A trial');
        expect(record.identifiers.nct, 'NCT05550001');
        expect(record.identifiers.doi, '10.5555/abc.1');
      },
    );

    test('is cut at the length that the terms allow', () async {
      final record = await open(
        fakePage('<main>${'<p>A sentence here.</p>' * 2000}</main>'),
      );
      expect(record!.text.length, lessThanOrEqualTo(source.maxTextCharacters));
      expect(record.text, endsWith('A sentence here.'));
    });

    test('is nothing when it is gone, empty, or not a web page', () async {
      expect(await open(fakePage('x', status: 404)), isNull);
      expect(await open(fakePage('x', status: 410)), isNull);
      expect(await open(fakePage('<main> </main>')), isNull);
      expect(await open(fakePage('%PDF', type: 'application/pdf')), isNull);
    });

    test('is nothing when it moved to another site', () async {
      final page = fakePage('<main>x</main>', at: 'https://example.org/a');
      expect(await open(page), isNull);
    });

    test('is an error when the server has a problem', () async {
      await expectLater(
        open(fakePage('x', status: 500)),
        _failsWith('nci_news_releases answered with status 500'),
      );
    });
  });

  group('GOV.UK', () {
    final source = registry['mhra_cancer']!;
    const link = '/government/news/mhra-approves-a';

    Map<String, Object?> result({
      String title = 'MHRA approves a medicine for lung cancer',
      Object? to = link,
      Object? date = '2027-01-12T12:43:50Z',
    }) => {
      'title': title,
      'link': to,
      'public_timestamp': date,
      'description': 'A medicine for adults.',
      'content_store_document_type': 'press_release',
    };

    test('is searched with the organisation, newest first', () async {
      final pages = FakePages(
        (_) => fakePage({
          'results': [result()],
          'total': 1,
        }),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      final asked = pages.asked.single;
      expect('${asked.replace(query: '')}', '${source.endpoint}?');
      expect(asked.queryParameters, {
        'filter_organisations':
            'medicines-and-healthcare-products-regulatory-agency',
        'q': 'cancer',
        'order': '-public_timestamp',
        'count': '15',
        'fields':
            'title,link,public_timestamp,description,'
            'content_store_document_type',
      });
      final record = items.single.record;
      expect(record.url, 'https://www.gov.uk$link');
      expect(record.publishedOn, day('2027-01-12'));
      expect(record.text, 'A medicine for adults.');
      expect(record.regulator, Jurisdiction.uk);
      expect(record.licenseTier, LicenseTier.openAccess);
      expect('${items.single.page}', 'https://www.gov.uk/api/content$link');
    });

    test('skips results that lack a part or point elsewhere', () async {
      final pages = FakePages(
        (_) => fakePage({
          'results': [
            result(title: ''),
            result(to: null),
            result(to: 'https://example.org/x'),
            result(to: '//example.org/x'),
            result(date: null),
            result(title: 'Good'),
          ],
        }),
      );
      final items = await SourceReader(pages).list(source, today: _today);
      expect([for (final item in items) item.record.title], ['Good']);
    });

    test('is an error when the answer has another shape', () async {
      for (final body in ['<html>', '[]', '{"results": 3}']) {
        final pages = FakePages((_) => fakePage(body));
        await expectLater(
          SourceReader(pages).list(source, today: _today),
          _failsWith('mhra_cancer sent an answer in an unknown shape'),
        );
      }
    });

    group('page', () {
      Future<SourceRecord?> open(Map<String, Object?> content) async {
        final pages = FakePages(
          (url) => url.path.startsWith('/api/content')
              ? fakePage(content, type: 'application/json')
              : fakePage({
                  'results': [result()],
                }),
        );
        final reader = SourceReader(pages);
        final items = await reader.list(source, today: _today);
        return reader.open(source, items.single);
      }

      test('gives its body', () async {
        final record = await open({
          'details': {'body': '<p>One.</p><ul><li>Two</li></ul>'},
          'first_published_at': '2027-01-10T10:00:00+00:00',
          'withdrawn_notice': <String, Object?>{},
        });
        expect(record!.text, 'One.\nTwo');
      });

      test('gives the day it was first published', () async {
        final record = await open({
          'details': {'body': '<p>One.</p>'},
          'first_published_at': '2020-10-22T10:00:00+00:00',
        });
        expect(record!.publishedOn, day('2020-10-22'));
      });

      test('is nothing when it was withdrawn or has no body', () async {
        expect(
          await open({
            'details': {'body': '<p>One.</p>'},
            'withdrawn_notice': {'explanation': '<p>Replaced</p>'},
          }),
          isNull,
        );
        expect(await open({'details': <String, Object?>{}}), isNull);
        expect(await open({'title': 'x'}), isNull);
      });
    });
  });
}
