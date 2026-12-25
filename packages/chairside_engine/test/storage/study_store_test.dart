import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/sources.dart';
import '../support/study_records.dart';

void main() {
  late FakeD1 database;
  late StudyStore store;
  setUp(() {
    database = FakeD1();
    store = StudyStore(database.client(), registry);
  });
  tearDown(() => database.close());

  final now = DateTime.utc(2027, 1, 15, 8, 20);

  Study study(SourceRecord source, {DateTime? at}) =>
      Study.of(clusterStudies([source]).single, fetchedAt: at ?? now);

  Future<void> save(List<Study> studies, {List<SeenPage> seen = const []}) =>
      store.saveIntake(studies: studies, seen: seen, now: now);

  Object? column(String name, [String table = 'studies']) =>
      database.rows('SELECT $name AS it FROM $table').single['it'];

  test('gives a pending study back exactly as it was', () async {
    final source = studyRecord(
      identifiers: const SourceIdentifiers(
        doi: '10.5555/Example.1',
        nct: 'NCT01234567',
        pmid: '40000001',
      ),
      publicationTypes: const ['Randomized Controlled Trial'],
      registry: const TrialRegistryRecord(
        nct: 'NCT01234567',
        status: 'COMPLETED',
        phases: ['PHASE3'],
        enrollment: 400,
      ),
    );
    await save([study(source)]);
    final [loaded] = await store.pending();
    expect(loaded.clusterKey, 'doi:10.5555/example.1');
    expect(loaded.fetchedAt, now);
    expect(loaded.source.title, source.title);
    expect(loaded.source.text, source.text);
    expect(loaded.source.url, source.url);
    expect(loaded.source.publishedOn, source.publishedOn);
    expect(loaded.source.identifiers, source.identifiers);
    expect(loaded.source.publisher, source.publisher);
    expect(loaded.source.publicationTypes, source.publicationTypes);
    expect(loaded.source.registry, source.registry);
    expect(loaded.source.authority, source.authority);
    expect(loaded.source.licenseTier, source.licenseTier);
    expect(loaded.source.regulator, isNull);
  });

  test('knows that a record comes from a regulator', () async {
    await save([study(fdaRecord())]);
    final [loaded] = await store.pending();
    expect(loaded.source.regulator, Jurisdiction.us);
    expect(loaded.source.publisher, 'US Food and Drug Administration');
    expect(loaded.clusterKey, startsWith('url:'));
  });

  test('a joined study keeps the identifiers of every record', () async {
    final cluster = clusterStudies([
      studyRecord(
        identifiers: const SourceIdentifiers(
          doi: '10.5555/example.1',
          nct: 'NCT01234567',
        ),
      ),
      fdaRecord(identifiers: const SourceIdentifiers(nct: 'NCT01234567')),
    ]).single;
    await save([Study.of(cluster, fetchedAt: now)]);
    final [loaded] = await store.pending();
    expect(loaded.source.isRegulator, isTrue);
    expect(loaded.source.identifiers.doi, '10.5555/example.1');
  });

  test('saves many studies in one request', () async {
    await save([
      for (var i = 0; i < 45; i++)
        study(
          studyRecord(
            url: 'https://doi.org/10.5555/many.$i',
            identifiers: SourceIdentifiers(doi: '10.5555/many.$i'),
          ),
        ),
    ]);
    expect(database.requests, 1);
    expect(await store.pending(), hasLength(45));
  });

  test('saving the same intake twice changes nothing', () async {
    await save([study(studyRecord())]);
    await store.decide(
      (await store.pending()).single,
      StudyStatus.rejected,
      now: now,
    );
    await save([study(studyRecord(title: 'Another title'))]);
    expect(column('pipeline_status'), 'rejected');
    expect(column('title'), isNot('Another title'));
  });

  group('seen pages', () {
    const url = 'https://www.ema.europa.eu/en/news/example?utm_source=rss';

    test('are remembered with what became of them', () async {
      await save(
        [],
        seen: const [
          SeenPage(
            sourceId: 'ema_news',
            url: url,
            status: SeenStatus.droppedPrefilter,
            reason: 'prefilterAdministrative',
          ),
        ],
      );
      expect(database.rows('SELECT * FROM seen_urls').single, {
        'url_hash': urlFingerprint(url),
        'source_id': 'ema_news',
        'canonical_url': 'https://www.ema.europa.eu/en/news/example',
        'first_seen_at': '2027-01-15T08:20:00Z',
        'status': 'dropped_prefilter',
        'drop_reason': 'prefilterAdministrative',
      });
      expect(
        await store.seenPages([url, 'https://www.ema.europa.eu/en/other']),
        {urlFingerprint(url): SeenStatus.droppedPrefilter},
      );
    });

    test('keep their first answer, unless nobody could read them', () async {
      Future<SeenStatus?> after(SeenStatus status) async {
        await save(
          [],
          seen: [SeenPage(sourceId: 'ema_news', url: url, status: status)],
        );
        return (await store.seenPages([url]))[urlFingerprint(url)];
      }

      expect(await after(SeenStatus.unreadable), SeenStatus.unreadable);
      expect(await after(SeenStatus.accepted), SeenStatus.accepted);
      expect(await after(SeenStatus.unreadable), SeenStatus.accepted);
      expect(await after(SeenStatus.droppedStale), SeenStatus.accepted);
    });

    test('nothing is asked for an empty list', () async {
      expect(await store.seenPages([]), isEmpty);
      expect(await store.knownStudyKeys({}, now: now), isEmpty);
      expect(database.requests, 0);
    });
  });

  group('known studies', () {
    const ids = SourceIdentifiers(
      doi: '10.5555/Example.1',
      nct: 'NCT01234567',
      pmid: '40000001',
    );
    const keys = {
      'doi:10.5555/example.1',
      'nct:NCT01234567',
      'pmid:40000001',
      'doi:10.5555/other',
    };

    const paper = {'doi:10.5555/example.1', 'pmid:40000001'};
    final it = study(studyRecord(identifiers: ids));

    test('are found by the numbers of their paper', () async {
      await save([it]);
      for (final status in StudyStatus.values) {
        await store.decide(it, status, now: now);
        expect(
          await store.knownStudyKeys(keys, now: now),
          containsAll(paper),
          reason: status.wire,
        );
      }
    });

    test('are found by their trial once it has a story', () async {
      await save([it]);
      for (final status in StudyStatus.values) {
        await store.decide(it, status, now: now);
        expect(await store.knownStudyKeys(keys, now: now), switch (status) {
          StudyStatus.approved ||
          StudyStatus.published => {...paper, 'nct:NCT01234567'},
          _ => paper,
        }, reason: status.wire);
      }
    });

    test('a trial can make news again after three months', () async {
      await save([it]);
      await store.decide(it, StudyStatus.published, now: now);
      Future<Set<String>> after(int days) =>
          store.knownStudyKeys(keys, now: now.add(Duration(days: days)));
      expect(await after(89), contains('nct:NCT01234567'));
      expect(await after(91), paper);
    });

    test('two pages about one trial are two studies', () async {
      const trial = SourceIdentifiers(nct: 'NCT01234567');
      await save([
        study(studyRecord(url: 'https://a.example/1', identifiers: trial)),
      ]);
      await save([
        study(studyRecord(url: 'https://b.example/2', identifiers: trial)),
      ]);
      expect(await store.pending(), hasLength(2));
    });

    test('a page without identifiers is found by its address', () async {
      final page = study(fdaRecord());
      await save([page]);
      expect(await store.knownStudyKeys({page.clusterKey}, now: now), {
        page.clusterKey,
      });
    });

    test('matches DOIs regardless of letter case', () async {
      await save([it]);
      expect(await store.knownStudyKeys({'doi:10.5555/EXAMPLE.1'}, now: now), {
        'doi:10.5555/example.1',
      });
    });
  });

  test('a decision ends the wait and says why', () async {
    final source = studyRecord();
    await save(
      [study(source)],
      seen: [
        SeenPage(
          sourceId: source.sourceId,
          url: source.url,
          status: SeenStatus.accepted,
        ),
      ],
    );
    final [pending] = await store.pending();
    await store.decide(
      pending,
      StudyStatus.quarantined,
      now: now,
      integrity: IntegrityStatus.retracted,
      reason: 'integrityRetractedOrTerminated',
    );
    expect(await store.pending(), isEmpty);
    expect(column('pipeline_status'), 'quarantined');
    expect(column('integrity_status'), 'retracted');
    expect(column('decision_at'), '2027-01-15T08:20:00Z');
    expect(
      column('drop_reason', 'seen_urls'),
      'quarantined: integrityRetractedOrTerminated',
    );
  });

  test('an integrity check adds the trial to a pending study', () async {
    await save([study(studyRecord())]);
    final [pending] = await store.pending();
    expect(column('integrity_status'), 'unavailable');
    const trial = TrialRegistryRecord(nct: 'NCT01234567', status: 'COMPLETED');
    await store.recordChecks([
      StudyCheck(
        study: pending.withCheck(
          const IntegrityReport(
            signals: {},
            identifiers: SourceIdentifiers(nct: 'NCT01234567'),
            registry: trial,
          ),
        ),
        status: IntegrityStatus.clear,
      ),
    ], now: now);
    final [checked] = await store.pending();
    expect(checked.clusterKey, pending.clusterKey);
    expect(checked.source.registry, trial);
    expect(checked.source.identifiers.nct, 'NCT01234567');
    expect(checked.source.publisher, pending.source.publisher);
    expect(column('integrity_status'), 'clear');
  });

  test('remembers that a study gets one more try', () async {
    await save([study(studyRecord())]);
    final [first] = await store.pending();
    expect(first.tries, 0);

    await store.tryLater(first);
    expect(column("json_type(registry_metadata_json, '\$.tries')"), 'integer');
    final [second] = await store.pending();
    expect(second.tries, 1);

    // An integrity check in between must not start the count again.
    await store.recordChecks([
      StudyCheck(study: second, status: IntegrityStatus.clear),
    ], now: now);
    expect((await store.pending()).single.tries, 1);
  });

  test('reads a whole retry count that D1 stored as a float earlier', () async {
    await save([study(studyRecord())]);
    database.execute(
      'UPDATE studies SET registry_metadata_json = '
      "json_set(registry_metadata_json, '\$.tries', 1.0)",
    );
    final [loaded] = await store.pending();
    expect(loaded.tries, 1);

    database.execute(
      'UPDATE studies SET registry_metadata_json = '
      "json_set(registry_metadata_json, '\$.tries', 1.5)",
    );
    await expectLater(store.pending(), throwsA(isA<EditionFormatException>()));
  });

  test('a study from a source that is gone is left alone', () async {
    await save([study(studyRecord(sourceId: 'a_former_source'))]);
    expect(await store.pending(), isEmpty);
  });

  group('deferred source text loading', () {
    test('pendingMetadata omits source_text from the SELECT list', () async {
      final source = studyRecord(
        identifiers: const SourceIdentifiers(
          doi: '10.5555/Example.1',
          nct: 'NCT01234567',
          pmid: '40000001',
        ),
        publicationTypes: const ['Randomized Controlled Trial'],
      );
      await save([study(source)]);
      database.statements.clear();

      final [loaded] = await store.pendingMetadata();
      expect(loaded.clusterKey, 'doi:10.5555/example.1');
      expect(loaded.source.title, source.title);
      expect(loaded.source.text, isEmpty);
      expect(loaded.source.identifiers, source.identifiers);
      expect(loaded.source.publicationTypes, source.publicationTypes);

      final selectClause = database.statements.single.split('FROM').first;
      expect(selectClause, isNot(contains('*')));
      expect(selectClause, isNot(contains('source_text')));
    });

    test(
      'sourceTexts loads only requested studies and skips empty lists',
      () async {
        final first = study(
          studyRecord(
            url: 'https://doi.org/10.5555/first',
            identifiers: const SourceIdentifiers(doi: '10.5555/first'),
            text: 'First abstract text.',
          ),
        );
        final second = study(
          studyRecord(
            url: 'https://doi.org/10.5555/second',
            identifiers: const SourceIdentifiers(doi: '10.5555/second'),
            text: 'Second abstract text.',
          ),
        );
        await save([first, second]);
        database.statements.clear();
        final requestsBefore = database.requests;

        expect(await store.sourceTexts(const []), isEmpty);
        expect(database.requests, requestsBefore);

        final texts = await store.sourceTexts([second.clusterKey]);
        expect(texts, {second.clusterKey: 'Second abstract text.'});
        expect(database.statements.single, contains('json_each(?)'));
        expect(
          database.statements.single,
          startsWith('SELECT cluster_key, source_text FROM studies'),
        );
      },
    );
  });

  test('sorts integrity signals into the words of the database', () {
    for (final (signals, status) in [
      (<IntegritySignal>{}, IntegrityStatus.clear),
      ({IntegritySignal.unreachable}, IntegrityStatus.unavailable),
      (
        {IntegritySignal.unreachable, IntegritySignal.retraction},
        IntegrityStatus.retracted,
      ),
      ({IntegritySignal.withdrawal}, IntegrityStatus.retracted),
      ({IntegritySignal.trialSuspended}, IntegrityStatus.terminated),
      ({IntegritySignal.trialNotFound}, IntegrityStatus.terminated),
      ({IntegritySignal.correction}, IntegrityStatus.quarantined),
      ({IntegritySignal.expressionOfConcern}, IntegrityStatus.quarantined),
    ]) {
      expect(IntegrityStatus.of(signals), status, reason: '$signals');
    }
  });

  group('the 14-day purge', () {
    DateTime ago(int days, {int minutes = 0}) =>
        now.subtract(Duration(days: days, minutes: minutes));

    Future<List<String>> textsLeft() async => [
      for (final row in database.rows(
        'SELECT cluster_key FROM studies WHERE source_text IS NOT NULL '
        'ORDER BY cluster_key',
      ))
        row['cluster_key']! as String,
    ];

    test('counts from the decision', () async {
      await save([study(studyRecord(), at: ago(40))]);
      final [pending] = await store.pending();
      await store.decide(pending, StudyStatus.notNews, now: ago(14));
      expect(await store.purgeExpiredSourceText(now: now), 1);
      expect(await textsLeft(), isEmpty);
      expect(column('source_text_purged_at'), '2027-01-15T08:20:00Z');
      expect(column('pipeline_status'), 'not_news');
    });

    test('waits until the 14 days are over', () async {
      await save([study(studyRecord(), at: ago(40))]);
      final [pending] = await store.pending();
      await store.decide(
        pending,
        StudyStatus.notNews,
        now: ago(13, minutes: 1439),
      );
      expect(await store.purgeExpiredSourceText(now: now), 0);
      expect(await textsLeft(), hasLength(1));
    });

    test('ends the wait of a study that was never decided', () async {
      await save([study(studyRecord(), at: ago(15))]);
      expect(await store.purgeExpiredSourceText(now: now), 1);
      expect(await textsLeft(), isEmpty);
      expect(await store.pending(), isEmpty);
      expect(column('pipeline_status'), 'rejected');
      expect(column('decision_at'), '2027-01-15T08:20:00Z');
    });

    test('keeps text in the public domain', () async {
      await save([study(fdaRecord(), at: ago(400))]);
      expect(await store.purgeExpiredSourceText(now: now), 0);
      expect(await textsLeft(), hasLength(1));
      expect(await store.pending(), hasLength(1));
    });

    test('also deletes openly licensed text', () async {
      await save([
        study(
          studyRecord(
            sourceId: 'ema_news',
            authority: SourceAuthority.nciSociety,
            licenseTier: LicenseTier.openAccess,
          ),
          at: ago(15),
        ),
      ]);
      expect(await store.purgeExpiredSourceText(now: now), 1);
    });
  });

  group('batched decisions and integrity checks', () {
    test('decideMany updates more than one chunk in one request', () async {
      final records = [
        for (var i = 0; i < 25; i++)
          studyRecord(
            url: 'https://doi.org/10.5555/decide.$i',
            identifiers: SourceIdentifiers(doi: '10.5555/decide.$i'),
          ),
      ];
      await save(
        [for (final record in records) study(record)],
        seen: [
          for (final record in records)
            SeenPage(
              sourceId: record.sourceId,
              url: record.url,
              status: SeenStatus.accepted,
            ),
        ],
      );
      final pending = await store.pending();
      database.requests = 0;

      await store.decideMany([
        for (final (index, item) in pending.indexed)
          StudyDecision(
            study: item,
            status: index.isEven ? StudyStatus.rejected : StudyStatus.notNews,
            integrity: index == 0 ? IntegrityStatus.retracted : null,
            reason: index.isEven ? 'freshnessStale' : null,
          ),
      ], now: now);

      expect(database.requests, 1);
      expect(await store.pending(), isEmpty);
      final rows = database.rows(
        'SELECT cluster_key, pipeline_status, integrity_status, decision_at '
        'FROM studies ORDER BY cluster_key',
      );
      expect(rows, hasLength(25));
      final first = rows.firstWhere(
        (row) => row['cluster_key'] == pending.first.clusterKey,
      );
      expect(first['pipeline_status'], 'rejected');
      expect(first['integrity_status'], 'retracted');
      expect(first['decision_at'], '2027-01-15T08:20:00Z');
      final second = rows.firstWhere(
        (row) => row['cluster_key'] == pending[1].clusterKey,
      );
      expect(second['pipeline_status'], 'not_news');
      expect(second['integrity_status'], 'unavailable');

      final dropReasons = {
        for (final row in database.rows(
          'SELECT url_hash, drop_reason FROM seen_urls',
        ))
          row['url_hash']! as String: row['drop_reason'],
      };
      expect(
        dropReasons[urlFingerprint(pending.first.source.url)],
        'rejected: freshnessStale',
      );
      expect(dropReasons[urlFingerprint(pending[1].source.url)], 'not_news');
    });

    test(
      'recordChecks saves checks and quarantine decisions in one request',
      () async {
        final records = [
          for (var i = 0; i < 25; i++)
            studyRecord(
              url: 'https://doi.org/10.5555/check.$i',
              identifiers: SourceIdentifiers(doi: '10.5555/check.$i'),
            ),
        ];
        await save(
          [for (final record in records) study(record)],
          seen: [
            for (final record in records)
              SeenPage(
                sourceId: record.sourceId,
                url: record.url,
                status: SeenStatus.accepted,
              ),
          ],
        );
        final pending = await store.pending();
        database.requests = 0;

        await store.recordChecks([
          for (final (index, item) in pending.indexed)
            if (index < 5)
              StudyCheck(
                study: item,
                status: IntegrityStatus.retracted,
                decision: StudyDecision(
                  study: item,
                  status: StudyStatus.quarantined,
                  reason: 'integrityRetractedOrTerminated',
                ),
              )
            else
              StudyCheck(
                study: item.withCheck(
                  IntegrityReport(
                    signals: const {},
                    identifiers: SourceIdentifiers(
                      doi: item.source.identifiers.doi,
                      nct: 'NCT000000${index.toString().padLeft(2, '0')}',
                    ),
                    registry: null,
                  ),
                ),
                status: IntegrityStatus.clear,
              ),
        ], now: now);

        expect(database.requests, 1);
        final remaining = await store.pending();
        expect(remaining, hasLength(20));
        expect(
          remaining.every((item) => item.source.identifiers.nct != null),
          isTrue,
        );
        final quarantined = database.rows(
          'SELECT cluster_key, integrity_status FROM studies '
          "WHERE pipeline_status = 'quarantined'",
        );
        expect(quarantined, hasLength(5));
        expect(
          quarantined.every((row) => row['integrity_status'] == 'retracted'),
          isTrue,
        );
      },
    );

    test('empty batches issue no database requests', () async {
      database.requests = 0;
      await store.decideMany(const [], now: now);
      await store.recordChecks(const [], now: now);
      expect(database.requests, 0);
    });

    test('a failing decideMany batch rolls back atomically', () async {
      final first = studyRecord(
        url: 'https://doi.org/10.5555/rb.1',
        identifiers: const SourceIdentifiers(doi: '10.5555/rb.1'),
      );
      final second = studyRecord(
        url: 'https://doi.org/10.5555/rb.2',
        identifiers: const SourceIdentifiers(doi: '10.5555/rb.2'),
      );
      await save(
        [study(first), study(second)],
        seen: [
          SeenPage(
            sourceId: first.sourceId,
            url: first.url,
            status: SeenStatus.accepted,
          ),
          SeenPage(
            sourceId: second.sourceId,
            url: second.url,
            status: SeenStatus.accepted,
          ),
        ],
      );
      final pending = await store.pending();
      database.execute(
        'CREATE TRIGGER fail_second_seen BEFORE UPDATE ON seen_urls '
        "WHEN NEW.url_hash = '${urlFingerprint(second.url)}' "
        "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
      );

      await expectLater(
        store.decideMany([
          for (final item in pending)
            StudyDecision(
              study: item,
              status: StudyStatus.rejected,
              reason: 'freshnessStale',
            ),
        ], now: now),
        throwsA(isA<CloudflareException>()),
      );
      expect(await store.pending(), hasLength(2));
      expect(
        database.rows('SELECT DISTINCT drop_reason AS it FROM seen_urls'),
        [
          {'it': null},
        ],
      );
    });
  });

  group('query plans', () {
    test('knownStudyKeys uses index searches without table scans', () async {
      await store.knownStudyKeys({
        'url:abc',
        'doi:10.5555/Example.1',
        'pmid:40000001',
        'nct:NCT01234567',
      }, now: now);
      final call = database.calls.last;
      final plan = database.queryPlan(call.sql, call.values);
      expect(plan, anyElement(contains('idx_studies_doi_lower')));
      expect(plan, anyElement(contains('idx_studies_pmid')));
      expect(plan, anyElement(contains('idx_studies_nct_decision')));
      expect(plan, everyElement(isNot(contains('SCAN studies'))));
      expect(plan, everyElement(isNot(contains('USE TEMP B-TREE'))));
    });

    test(
      'pending uses idx_studies_pending_order without a temp sort',
      () async {
        await store.pending();
        final call = database.calls.last;
        final plan = database.queryPlan(call.sql, call.values);
        expect(plan, anyElement(contains('idx_studies_pending_order')));
        expect(plan, everyElement(isNot(contains('SCAN studies'))));
        expect(
          plan,
          everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
        );
      },
    );

    test(
      'pendingMetadata uses idx_studies_pending_order without a temp sort',
      () async {
        await store.pendingMetadata();
        final call = database.calls.last;
        final plan = database.queryPlan(call.sql, call.values);
        expect(plan, anyElement(contains('idx_studies_pending_order')));
        expect(plan, everyElement(isNot(contains('SCAN studies'))));
        expect(
          plan,
          everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
        );
      },
    );

    test(
      'purgeExpiredSourceText uses index searches without table scans',
      () async {
        await store.purgeExpiredSourceText(now: now);
        final updates = database.calls
            .where((call) => call.sql.startsWith('UPDATE studies'))
            .toList();
        expect(updates, hasLength(2));
        final pendingPlan = database.queryPlan(
          updates[0].sql,
          updates[0].values,
        );
        expect(pendingPlan, anyElement(contains('SEARCH studies USING INDEX')));
        expect(pendingPlan, everyElement(isNot(contains('SCAN studies'))));
        expect(
          pendingPlan,
          everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
        );
        final duePlan = database.queryPlan(updates[1].sql, updates[1].values);
        expect(duePlan, anyElement(contains('idx_studies_unpurged_due')));
        expect(duePlan, everyElement(isNot(contains('SCAN studies'))));
        expect(
          duePlan,
          everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
        );
        final quoteScrub = database.calls.singleWhere(
          (call) => call.sql.startsWith('UPDATE published_stories'),
        );
        final scrubPlan = database.queryPlan(quoteScrub.sql, quoteScrub.values);
        expect(
          scrubPlan,
          anyElement(contains('idx_published_stories_unscrubbed_quotes')),
        );
        expect(scrubPlan, everyElement(isNot(contains('SCAN studies'))));
        expect(
          scrubPlan,
          everyElement(isNot(equals('SCAN published_stories'))),
        );
      },
    );
  });
}
