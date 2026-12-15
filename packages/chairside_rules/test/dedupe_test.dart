import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

SourceItem _item(
  String url, {
  SourceAuthority authority = SourceAuthority.secondary,
  String? doi,
  String? nct,
  String? pmid,
}) =>
    SourceItem(url: url, authority: authority, doi: doi, nct: nct, pmid: pmid);

void main() {
  group('normalizeUrl', () {
    test('makes the same page look the same', () {
      const expected = 'https://example.org/a/b?id=7&page=2';
      for (final url in [
        'https://example.org/a/b?id=7&page=2',
        'http://example.org/a/b?page=2&id=7',
        'HTTPS://WWW.Example.org:443/a/b/?id=7&page=2#results',
        'https://example.org/a/b?utm_source=x&id=7&fbclid=y&page=2',
        ' https://example.org/a/b?id=7&page=2 ',
      ]) {
        expect(normalizeUrl(url), expected, reason: url);
      }
    });

    test('keeps what can change the page', () {
      expect(normalizeUrl('https://example.org/A'), 'https://example.org/A');
      expect(
        normalizeUrl('https://example.org:8443/a'),
        'https://example.org:8443/a',
      );
      expect(normalizeUrl('https://example.org/'), 'https://example.org');
      expect(
        normalizeUrl('https://example.org/?flag'),
        'https://example.org?flag',
      );
    });

    test('rejects what is not a web URL', () {
      expect(normalizeUrl('ftp://example.org/a'), isNull);
      expect(normalizeUrl('mailto:someone@example.org'), isNull);
      expect(normalizeUrl('not a url'), isNull);
      expect(normalizeUrl('https://'), isNull);
    });
  });

  test('canonicalUrlKey is url: and the SHA-256 of the normalized URL', () {
    final key = canonicalUrlKey('http://www.example.org/a/');
    expect(key, 'url:${sha256Hex('https://example.org/a')}');
    expect(key, matches(RegExp(r'^url:[0-9a-f]{64}$')));
    expect(canonicalUrlKey('https://example.org/a#x'), key);
    expect(canonicalUrlKey('https://example.org/b'), isNot(key));
    expect(canonicalUrlKey('ftp://example.org'), isNull);
  });

  group('identifierKeys', () {
    test('normalizes DOIs, NCT numbers and PMIDs', () {
      expect(
        identifierKeys(
          doi: 'https://doi.org/10.5555/ABC.1',
          nct: 'nct09999901',
          pmid: '0099999901',
        ),
        {'doi:10.5555/abc.1', 'nct:NCT09999901', 'pmid:99999901'},
      );
      expect(identifierKeys(doi: 'doi: 10.5555/x'), {'doi:10.5555/x'});
    });

    test('ignores malformed identifiers', () {
      expect(
        identifierKeys(doi: '5555/x', nct: 'NCT123', pmid: 'abc'),
        isEmpty,
      );
      expect(identifierKeys(pmid: '0'), isEmpty);
      expect(identifierKeys(), isEmpty);
    });
  });

  group('deduplicate', () {
    test('drops repeated URLs and invalid ones', () {
      final a = _item('https://example.org/a');
      final repeat = _item('http://www.example.org/a/');
      final bad = _item('ftp://example.org/a');
      final result = deduplicate([a, repeat, bad]);
      expect(result.clusters.single.items, [a]);
      expect(result.repeats, [repeat]);
      expect(result.invalid, [bad]);
    });

    test('drops URLs the desk has already seen', () {
      final a = _item('https://example.org/a');
      final known = {canonicalUrlKey(a.url)!};
      expect(deduplicate([a], knownUrlKeys: known).repeats, [a]);
    });

    test('clusters items that share an identifier, even through others', () {
      final journal = _item(
        'https://example.org/journal/1',
        authority: SourceAuthority.peerReviewedJournal,
        doi: '10.5555/x',
        pmid: '99999901',
      );
      final news = _item('https://example.org/news/1', pmid: '99999901');
      final registry = _item(
        'https://example.org/registry/1',
        authority: SourceAuthority.nciSociety,
        nct: 'NCT09999901',
        doi: '10.5555/X',
      );
      final other = _item('https://example.org/other', nct: 'NCT09999909');
      final result = deduplicate([news, other, journal, registry]);
      expect(result.clusters, hasLength(2));
      final study = result.clusters.first;
      expect(study.items, [news, journal, registry]);
      expect(study.primary, journal);
      expect(study.key, 'doi:10.5555/x');
      expect(result.clusters.last.items, [other]);
    });

    test('promotes the most authoritative source', () {
      for (final authority in SourceAuthority.values) {
        final items = [
          for (final a in SourceAuthority.values.reversed)
            if (a.rank >= authority.rank)
              _item(
                'https://example.org/${a.wire}',
                authority: a,
                nct: 'NCT09999901',
              ),
        ];
        final primary = deduplicate(items).clusters.single.primary;
        expect(primary.authority, authority);
      }
    });

    test('breaks authority ties by input order', () {
      final first = _item('https://example.org/1', nct: 'NCT09999901');
      final second = _item('https://example.org/2', nct: 'NCT09999901');
      expect(deduplicate([first, second]).clusters.single.primary, first);
    });

    test('keys a cluster with no identifiers by its URL', () {
      final a = _item('https://example.org/a');
      expect(deduplicate([a]).clusters.single.key, canonicalUrlKey(a.url));
    });
  });
}
