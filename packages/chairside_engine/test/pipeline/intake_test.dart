import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/fake_sources.dart';
import '../support/study_records.dart';

void main() {
  final now = DateTime.utc(2027, 1, 15, 8, 17);

  late FakeD1 database;
  late FakeSources sources;
  setUp(() {
    database = FakeD1();
    sources = FakeSources();
  });
  tearDown(() => database.close());

  ListedItem item(
    int number, {
    String sourceId = 'one',
    String title = 'Zelvorafine for nausea after lung cancer surgery',
    String text = inventedAbstract,
    String publishedOn = '2027-01-10',
    SourceIdentifiers identifiers = const SourceIdentifiers(),
    bool isRegulator = false,
  }) {
    final url = 'https://one.example.org/item-$number';
    return ListedItem(
      record: studyRecord(
        sourceId: sourceId,
        title: title,
        text: text,
        url: url,
        publishedOn: publishedOn,
        identifiers: identifiers,
        authority: isRegulator
            ? SourceAuthority.usFda
            : SourceAuthority.peerReviewedJournal,
        regulator: isRegulator ? Jurisdiction.us : null,
      ),
      page: Uri.parse(url),
    );
  }

  Future<IntakeReport> run(List<Map<String, Object?>> configs) {
    final registry = sourcesFrom(configs);
    final client = database.client();
    return Intake(
      registry: registry,
      library: sources,
      studies: StudyStore(client, registry),
      runs: RunLog(client),
      now: () => now,
    ).run();
  }

  Map<String, String> seen() => {
    for (final row in database.rows(
      'SELECT canonical_url, status, drop_reason FROM seen_urls',
    ))
      (row['canonical_url']! as String).split('/').last:
          '${row['status']} ${row['drop_reason'] ?? ''}'.trim(),
  };

  test('saves new studies as pending', () async {
    sources.listings['one'] = [item(1), item(2)];
    final report = await run([sourceJson('one')]);
    expect(report.counts, {'listed': 2, 'new_studies': 2, 'dropped': 0});
    expect(seen(), {'item-1': 'accepted', 'item-2': 'accepted'});
    expect(
      database.rows('SELECT DISTINCT pipeline_status AS it FROM studies'),
      [
        {'it': 'pending'},
      ],
    );
  });

  test('opens a page only once, on whichever day it was seen', () async {
    sources.listings['one'] = [item(1)];
    await run([sourceJson('one')]);
    sources.asked.clear();
    final report = await run([sourceJson('one')]);
    expect(sources.asked, ['list one']);
    expect(report.counts['new_studies'], 0);
  });

  test('does not open the page of an old item', () async {
    sources.listings['one'] = [item(1, publishedOn: '2026-11-01')];
    await run([sourceJson('one')]);
    expect(sources.asked, ['list one']);
    expect(seen(), {'item-1': 'dropped_stale freshnessStale'});
  });

  test(
    'drops what the filters turn away, with the names of the rules',
    () async {
      sources.listings['one'] = [
        item(1, title: 'Correction to: Zelvorafine for nausea'),
        item(2),
      ];
      sources.pages['https://one.example.org/item-2'] =
          'Subscribe to read more.';
      final report = await run([sourceJson('one')]);
      expect(seen(), {
        'item-1': 'dropped_prefilter prefilterErratumOrCorrection',
        'item-2': 'dropped_prefilter prefilterPaywallTeaser',
      });
      expect(report.counts['dropped'], 2);
    },
  );

  test('a page that is gone for good is not asked for again', () async {
    sources.listings['one'] = [item(1)];
    sources.pages['https://one.example.org/item-1'] = null;
    await run([sourceJson('one')]);
    expect(seen(), {'item-1': 'dropped_prefilter no_readable_page'});
  });

  test('a page that failed today is asked for again tomorrow', () async {
    sources.listings['one'] = [item(1), item(2)];
    sources.pages['https://one.example.org/item-1'] = const PageFetchException(
      'No answer.',
    );
    final report = await run([sourceJson('one')]);
    expect(seen(), {'item-1': 'unreadable', 'item-2': 'accepted'});
    expect(report.counts, {
      'listed': 2,
      'new_studies': 1,
      'dropped': 0,
      'unreadable': 1,
    });
    sources.pages.clear();
    await run([sourceJson('one')]);
    expect(seen(), {'item-1': 'accepted', 'item-2': 'accepted'});
  });

  test('two failed pages in a row end the visit for the day', () async {
    sources.listings['one'] = [for (var i = 1; i < 6; i++) item(i)];
    for (final number in [2, 3]) {
      sources.pages['https://one.example.org/item-$number'] =
          const PageFetchException('No answer.');
    }
    final report = await run([sourceJson('one')]);
    expect(seen(), {
      'item-1': 'accepted',
      'item-2': 'unreadable',
      'item-3': 'unreadable',
    });
    expect(sources.asked, hasLength(4));
    expect(report.troubledSources, {'one': 1});
    expect(report.isBlind, isFalse);
    expect(
      database.rows(
        'SELECT consecutive_failures, last_error FROM source_health',
      ),
      [
        {'consecutive_failures': 1, 'last_error': 'No answer.'},
      ],
    );
  });

  test('pages that failed come last the next day', () async {
    sources.listings['one'] = [for (var i = 1; i < 6; i++) item(i)];
    for (final number in [2, 3]) {
      sources.pages['https://one.example.org/item-$number'] =
          const PageFetchException('This page is broken for good.');
    }
    await run([sourceJson('one')]);
    sources.asked.clear();
    await run([sourceJson('one')]);
    expect(sources.asked, [
      'list one',
      for (final number in [4, 5, 2, 3])
        'open https://one.example.org/item-$number',
    ]);
    expect(seen(), {
      'item-1': 'accepted',
      'item-2': 'unreadable',
      'item-3': 'unreadable',
      'item-4': 'accepted',
      'item-5': 'accepted',
    });
  });

  test('one source that is down does not stop the others', () async {
    sources.listings['one'] = const SourceFormatException('one is down.');
    sources.listings['two'] = [item(1, sourceId: 'two')];
    final report = await run([
      sourceJson('one'),
      sourceJson('two', host: 'two.example.org'),
    ]);
    expect(report.troubledSources, {'one': 1});
    expect(report.isBlind, isFalse);
    expect(report.counts['new_studies'], 1);
    expect(
      database.rows(
        'SELECT source_id, consecutive_failures, last_item_count '
        'FROM source_health ORDER BY source_id',
      ),
      [
        {'source_id': 'one', 'consecutive_failures': 1, 'last_item_count': 0},
        {'source_id': 'two', 'consecutive_failures': 0, 'last_item_count': 1},
      ],
    );
  });

  test('says when no source answered, and for how long', () async {
    sources.listings['one'] = const SourceFormatException('one is down.');
    await run([sourceJson('one')]);
    final report = await run([sourceJson('one')]);
    expect(report.isBlind, isTrue);
    expect(report.troubledSources, {'one': 2});
  });

  test('reads two hosts at once, and one host in turn', () async {
    await run([
      sourceJson('one'),
      sourceJson('two'),
      sourceJson('three', host: 'three.example.org'),
      sourceJson('off', enabled: false),
    ]);
    expect(sources.mostAtOnce, 2);
    expect(sources.asked, isNot(contains('list off')));
  });

  group('a source with general news', () {
    Future<Map<String, String>> keep(String title, String text) async {
      sources.listings['one'] = [item(1, title: title, text: 'A summary.')];
      sources.pages['https://one.example.org/item-1'] = text;
      await run([sourceJson('one', requireOncologyTerms: true)]);
      return seen();
    }

    const long =
        'The agency published a plain update about a heart medicine for '
        'adults. The update describes what changed, who should read it, and '
        'where the full notice can be found. People with questions can ask '
        'their pharmacist or their own care team about it.';

    test('gives only what is about cancer', () async {
      expect(await keep('A heart medicine', long), {
        'item-1': 'dropped_prefilter not_about_cancer',
      });
    });

    test('a word in the title is enough', () async {
      expect(await keep('A cancer medicine', long), {'item-1': 'accepted'});
    });

    test('one passing mention on the page is not enough', () async {
      expect(await keep('A medicine', '$long It is not for cancer.'), {
        'item-1': 'dropped_prefilter not_about_cancer',
      });
    });

    test('two mentions on the page are enough', () async {
      expect(
        await keep(
          'A medicine',
          '$long It treats lung cancer. The cancer had spread.',
        ),
        {'item-1': 'accepted'},
      );
    });
  });

  test('records about one study become one study', () async {
    const ids = SourceIdentifiers(doi: '10.5555/example.1');
    sources.listings['one'] = [item(1, identifiers: ids)];
    sources.listings['two'] = [
      item(2, sourceId: 'two', identifiers: ids, isRegulator: true),
    ];
    await run([
      sourceJson('one'),
      sourceJson('two', host: 'two.example.org', isRegulator: true),
    ]);
    expect(seen(), {'item-1': 'duplicate_study', 'item-2': 'accepted'});
    expect(database.rows('SELECT primary_source_id FROM studies'), [
      {'primary_source_id': 'two'},
    ]);
  });

  test('a study from an earlier day does not come back', () async {
    const ids = SourceIdentifiers(doi: '10.5555/example.1');
    sources.listings['one'] = [item(1, identifiers: ids)];
    await run([sourceJson('one')]);
    sources.listings['one'] = [item(2, identifiers: ids)];
    await run([sourceJson('one')]);
    expect(seen(), {'item-1': 'accepted', 'item-2': 'duplicate_study'});
    expect(database.rows('SELECT * FROM studies'), hasLength(1));
  });

  test('the decision of a regulator is news of its own', () async {
    const ids = SourceIdentifiers(nct: 'NCT01234567');
    sources.listings['one'] = [item(1, identifiers: ids)];
    await run([sourceJson('one')]);
    sources.listings['two'] = [
      item(2, sourceId: 'two', identifiers: ids, isRegulator: true),
    ];
    await run([sourceJson('two', isRegulator: true)]);
    expect(seen(), {'item-1': 'accepted', 'item-2': 'accepted'});
  });

  test(
    'batches seenPages and recordSources across multiple sources and hosts',
    () async {
      sources.listings['a1'] = [
        item(1, sourceId: 'a1'),
        item(2, sourceId: 'a1'),
      ];
      sources.listings['a2'] = const SourceFormatException('a2 is down.');
      sources.listings['b1'] = [
        item(3, sourceId: 'b1'),
        item(4, sourceId: 'b1'),
      ];
      sources.listings['b2'] = [
        item(5, sourceId: 'b2'),
        item(6, sourceId: 'b2'),
        item(7, sourceId: 'b2'),
      ];
      sources.listings['c1'] = [item(8, sourceId: 'c1')];
      sources.pages['https://one.example.org/item-5'] =
          const PageFetchException('No answer.');
      sources.pages['https://one.example.org/item-6'] =
          const PageFetchException('No answer.');

      database.requests = 0;
      database.statements.clear();
      final report = await run([
        sourceJson('a1', host: 'a.example.org'),
        sourceJson('a2', host: 'a.example.org'),
        sourceJson('b1', host: 'b.example.org'),
        sourceJson('b2', host: 'b.example.org'),
        sourceJson('c1', host: 'c.example.org'),
      ]);

      expect(sources.mostAtOnce, 3);
      // 1 seenPages + 1 recordSources + 1 knownStudyKeys + 1 saveIntake.
      expect(database.requests, 4);
      expect(
        database.statements.where((sql) => sql.contains('FROM seen_urls')),
        hasLength(1),
      );
      expect(report.sourceCount, 5);
      expect(report.troubledSources, {'a2': 1, 'b2': 1});
      expect(report.counts, {
        'listed': 8,
        'new_studies': 5,
        'dropped': 0,
        'unreadable': 2,
      });
      expect(
        sources.asked,
        isNot(contains('open https://one.example.org/item-7')),
      );
      expect(
        database.rows(
          'SELECT source_id, consecutive_failures, last_item_count '
          'FROM source_health ORDER BY source_id',
        ),
        [
          {'source_id': 'a1', 'consecutive_failures': 0, 'last_item_count': 2},
          {'source_id': 'a2', 'consecutive_failures': 1, 'last_item_count': 0},
          {'source_id': 'b1', 'consecutive_failures': 0, 'last_item_count': 2},
          {'source_id': 'b2', 'consecutive_failures': 1, 'last_item_count': 3},
          {'source_id': 'c1', 'consecutive_failures': 0, 'last_item_count': 1},
        ],
      );
    },
  );
}
