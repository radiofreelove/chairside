import 'dart:convert';

import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

import 'support/fake_net.dart';

String _list() => json.encode({
  'checked_on': '2026-12-15',
  'contact': {
    'tool': 'chairside-test',
    'email': 'editorial@example.org',
    'user_agent': 'chairside-test/1.0',
  },
  'sources': [
    for (final (id, url) in [
      ('good_feed', 'https://www.example.gov/rss.xml'),
      ('broken_feed', 'https://www.example.gov/broken.xml'),
      ('missing_feed', 'https://www.example.gov/missing.xml'),
    ])
      {
        'id': id,
        'name': id,
        'lane': 'regulators',
        'authority': 'us_fda',
        'license_tier': 'public_domain',
        'adapter': 'feed',
        'url': url,
        'terms_url': 'https://www.example.gov/terms',
        'terms_summary': 'Public domain.',
        'terms_checked_on': '2026-12-15',
        'enabled': true,
      },
    {
      'id': 'off_feed',
      'name': 'off',
      'lane': 'regulators',
      'authority': 'us_fda',
      'license_tier': 'public_domain',
      'adapter': 'feed',
      'url': 'https://www.example.gov/off.xml',
      'terms_url': 'https://www.example.gov/terms',
      'terms_summary': 'Public domain.',
      'terms_checked_on': '2026-12-15',
      'enabled': false,
      'disabled_reason': 'Not reviewed.',
    },
  ],
});

void main() {
  late FakeTransport transport;
  late Intake intake;

  setUp(() {
    transport = FakeTransport()
      ..on(
        'https://www.example.gov/rss.xml',
        FakeResponse.xml(fixture('feed_rss.xml')),
      )
      ..on(
        'https://www.example.gov/broken.xml',
        FakeResponse.xml('<rss><channel>'),
      );
    intake = Intake(
      sources: SourceList.parse(_list()),
      fetcher: fakeFetcher(transport),
      today: testToday,
    );
  });

  test('records each enabled source and keeps going past failures', () async {
    final result = await intake.run();
    final health = {for (final h in result.health) h.sourceId: h};
    expect(health.keys, ['good_feed', 'broken_feed', 'missing_feed']);
    expect(health['good_feed']!.ok, isTrue);
    expect(health['good_feed']!.itemCount, greaterThan(0));
    expect(health['broken_feed']!.error, isNotNull);
    expect(health['missing_feed']!.error, contains('404'));
    expect(result.report.candidates, isNotEmpty);
    expect(
      transport.seen.map((r) => r.uri.toString()),
      isNot(contains('https://www.example.gov/off.xml')),
    );
  });

  test('can be limited to named sources', () async {
    final result = await intake.run(onlySources: {'good_feed'});
    expect(result.health.map((h) => h.sourceId), ['good_feed']);
  });

  test('skips items the desk already holds', () async {
    final first = await intake.run(onlySources: {'good_feed'});
    final keys = {for (final c in first.report.candidates) c.urlKey};
    final second = await intake.run(
      onlySources: {'good_feed'},
      knownUrlKeys: keys,
    );
    expect(second.report.candidates, isEmpty);
    expect(second.report.alreadyKnown, keys.length);
  });
}
