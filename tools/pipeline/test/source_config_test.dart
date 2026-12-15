import 'dart:convert';
import 'dart:io';

import 'package:chairside_model/chairside_model.dart' show Jurisdiction;
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

Map<String, Object?> _source([Map<String, Object?> changes = const {}]) => {
  'id': 'example_feed',
  'name': 'Example feed',
  'lane': 'regulators',
  'authority': 'us_fda',
  'license_tier': 'public_domain',
  'adapter': 'feed',
  'url': 'https://www.example.gov/feed.xml',
  'terms_url': 'https://www.example.gov/terms',
  'terms_summary': 'Public domain.',
  'terms_checked_on': '2026-12-15',
  'enabled': true,
  ...changes,
};

String _list(List<Map<String, Object?>> sources, {String email = 'a@b.org'}) =>
    json.encode({
      'checked_on': '2026-12-15',
      'contact': {'tool': 't', 'email': email, 'user_agent': 'ua'},
      'sources': sources,
    });

Matcher _fails(String text) => throwsA(
  isA<SourceConfigException>().having(
    (e) => e.message,
    'message',
    contains(text),
  ),
);

void main() {
  group('config/sources.json', () {
    late SourceList list;

    setUpAll(() {
      list = SourceList.parse(
        File('../../config/sources.json').readAsStringSync(),
      );
    });

    test('parses and lists only reviewed sources', () {
      expect(list.sources, isNotEmpty);
      expect(list.enabled, isNotEmpty);
      for (final source in list.sources) {
        expect(source.termsSummary.trim(), isNotEmpty, reason: source.id);
      }
    });

    test('uses the project contact address, never a personal one', () {
      expect(list.contact.email, 'editorial@readchairside.com');
      expect(list.contact.userAgent, contains('readchairside.com'));
    });

    test('never fetches item pages from abstract-only sources', () {
      for (final source in list.sources) {
        if (source.licenseTier == LicenseTier.abstractOnly) {
          expect(source.fetchItemPages, isFalse, reason: source.id);
        }
      }
    });

    test('fixes the jurisdiction of each regulator that acts in one place', () {
      for (final id in ['fda_oncology_approvals', 'fda_medwatch']) {
        expect(list.byId(id)!.jurisdiction, Jurisdiction.us);
      }
      expect(list.byId('ema_news')!.jurisdiction, Jurisdiction.eu);
      expect(list.byId('mhra_cancer')!.jurisdiction, Jurisdiction.uk);
      expect(list.byId('pubmed_major_journals')!.jurisdiction, isNull);
    });

    test('credits every source whose terms ask for it, in plain ASCII', () {
      for (final source in list.sources) {
        final credit = source.credit;
        if (credit == null) continue;
        expect(
          credit.codeUnits.every((c) => c >= 0x20 && c < 0x7f),
          isTrue,
          reason: source.id,
        );
      }
      expect(
        list.byId('nci_news_releases')!.credit,
        contains('National Cancer Institute'),
      );
      expect(
        list.byId('ema_news')!.credit,
        contains('European Medicines Agency'),
      );
      final mhra = list.byId('mhra_cancer')!.credit!;
      expect(
        mhra,
        contains('Medicines and Healthcare products Regulatory Agency'),
      );
      expect(mhra, contains('Open Government Licence v3.0'));
      expect(list.byId('fda_oncology_approvals')!.credit, isNull);
      expect(list.byId('pubmed_major_journals')!.credit, isNull);
    });

    test('covers every lane among enabled sources', () {
      expect(
        list.enabled.map((s) => s.lane).toSet(),
        SourceLane.values.toSet(),
      );
    });
  });

  group('validation', () {
    test('accepts a minimal source with defaults', () {
      final list = SourceList.parse(_list([_source()]));
      final only = list.sources.single;
      expect(only.maxItems, 25);
      expect(only.fetchItemPages, isFalse);
      expect(list.byId('example_feed'), same(only));
      expect(list.byId('missing'), isNull);
    });

    test('rejects text that is not a source list', () {
      expect(() => SourceList.parse('nope'), _fails('Not JSON'));
      expect(() => SourceList.parse('[]'), _fails('Top level'));
      expect(() => SourceList.parse(_list([])), _fails('non-empty list'));
      expect(
        () => SourceList.parse(_list([_source()], email: 'not an address')),
        _fails('contact.email'),
      );
    });

    final cases = <String, (Map<String, Object?>, String)>{
      'an id that is not a slug': ({'id': 'Example-Feed'}, 'lowercase slug'),
      'an unknown lane': ({'lane': 'blogs'}, 'unknown lane'),
      'an unknown authority': ({'authority': 'press'}, 'unknown authority'),
      'an unknown tier': ({'license_tier': 'free'}, 'unknown license_tier'),
      'an unknown adapter': ({'adapter': 'scraper'}, 'unknown adapter'),
      'an http url': ({'url': 'http://www.example.gov/feed'}, 'https URL'),
      'a url with a user': (
        {'url': 'https://user@www.example.gov/feed'},
        'https URL',
      ),
      'a missing terms summary': ({'terms_summary': ' '}, 'terms_summary'),
      'terms that ask for attribution but no credit': (
        {'terms_summary': 'Reuse allowed with attribution.'},
        'needs a credit',
      ),
      'a blank credit': ({'credit': ' '}, 'credit must be text'),
      'a credit that is not text': ({'credit': 3}, 'credit must be text'),
      'a bad terms date': ({'terms_checked_on': '15/12/2026'}, 'YYYY-MM-DD'),
      'enabled as text': ({'enabled': 'yes'}, 'true or false'),
      'a disabled source without a reason': (
        {'enabled': false},
        'needs a reason',
      ),
      'an enabled source with a reason': (
        {'disabled_reason': 'x'},
        'only disabled sources',
      ),
      'too many items': ({'max_items': 500}, 'max_items'),
      'pages from an abstract-only source': (
        {'license_tier': 'abstract_only', 'fetch_item_pages': true},
        'public-domain or openly licensed',
      ),
      'a PubMed source with no term': (
        {'adapter': 'pubmed', 'url': 'https://eutils.example.gov/eutils/'},
        'query.term',
      ),
      'a PubMed url without a trailing slash': (
        {
          'adapter': 'pubmed',
          'url': 'https://eutils.example.gov/eutils',
          'query': {'term': 'cancer'},
        },
        'end in "/"',
      ),
      'a registry source with no condition': (
        {'adapter': 'clinical_trials'},
        'query.condition',
      ),
      'a GOV.UK source with no organisation': (
        {'adapter': 'govuk_search'},
        'query.organisation',
      ),
      'an unknown jurisdiction': ({'jurisdiction': 'mars'}, 'jurisdiction'),
      'an international regulator': (
        {'jurisdiction': 'international'},
        'jurisdiction',
      ),
      'a window over 120 days': (
        {
          'query': {'days': 365},
        },
        'query.days',
      ),
    };
    for (final MapEntry(key: name, value: (change, message)) in cases.entries) {
      test('rejects $name', () {
        expect(
          () => SourceList.parse(_list([_source(change)])),
          _fails(message),
        );
      });
    }

    test('rejects duplicate ids', () {
      expect(
        () => SourceList.parse(_list([_source(), _source()])),
        _fails('Duplicate source id'),
      );
    });

    test('keeps a disabled source and its reason', () {
      final list = SourceList.parse(
        _list([
          _source({'enabled': false, 'disabled_reason': 'Terms forbid reuse.'}),
        ]),
      );
      expect(list.enabled, isEmpty);
      expect(list.sources.single.disabledReason, 'Terms forbid reuse.');
    });
  });
}
