import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/sample_stories.dart';
import '../support/sources.dart';

void main() {
  late FakeD1 database;
  late StudyStore studies;
  late StoryStore store;
  setUp(() {
    database = FakeD1();
    final client = database.client();
    studies = StudyStore(client, registry);
    store = StoryStore(client);
  });
  tearDown(() => database.close());

  final now = DateTime.utc(2027, 1, 15, 8, 20);

  Future<Story> approve(
    int number, {
    bool isLive = true,
    int score = 90,
    bool isSupportiveCare = false,
    DateTime? at,
  }) async {
    final study = studyFor(number, fetchedAt: at ?? now);
    final story = inventedStory(
      number,
      score: score,
      isSupportiveCare: isSupportiveCare,
    );
    await studies.saveIntake(studies: [study], seen: const [], now: at ?? now);
    await store.approve(
      story,
      study: study,
      audit: const {
        'claims': [
          {'claim': 'A claim.'},
        ],
        'quotes': ['Words from the abstract.'],
      },
      isLive: isLive,
      now: at ?? now,
    );
    return story;
  }

  Edition edition(
    List<Story> stories, {
    String day = '2027-01-15',
    String at = '2027-01-15T08:25:00Z',
    List<String> retracted = const [],
  }) => Edition(
    editionDate: CalendarDate.parse(day),
    publishedAt: parseUtcTimestamp(at)!,
    stories: stories,
    retractedIds: retracted,
  );

  Future<void> publish(Edition edition) async => store.recordEdition(
    SignedEditionEnvelope.fromJson(await signedSample(edition.toJson())),
  );

  test('an approved story waits for an edition', () async {
    final story = await approve(1, score: 88, isSupportiveCare: true);
    final [waiting] = await store.waiting();
    expect(waiting.story, story);
    expect(waiting.clusterKey, 'doi:10.5555/example.1');
    expect(waiting.approvedOn, day('2027-01-15'));
    expect(waiting.status, RetractionStatus.clear);
    expect(await studies.pending(), isEmpty);
    final row = database.rows('SELECT * FROM published_stories').single;
    expect(row['composite_score'], 88);
    expect(row['is_supportive_care'], 1);
    expect(jsonDecode(row['audit_json']! as String), {
      'mode': 'live',
      'claims': [
        {'claim': 'A claim.'},
      ],
      'quotes': ['Words from the abstract.'],
    });
  });

  test('a rehearsal story is kept apart and never waits', () async {
    await approve(1, isLive: false);
    expect(await store.waiting(), isEmpty);
    expect((await store.rehearsed()).single.story.id, storyId(1));
    await approve(2);
    expect((await store.waiting()).single.story.id, storyId(2));
    expect(await store.rehearsed(), hasLength(1));
  });

  test('a waiting story that is turned down never comes back', () async {
    await approve(1);
    final [waiting] = await store.waiting();
    await store.turnDown(
      waiting,
      IntegrityStatus.quarantined,
      now: now.add(const Duration(days: 1)),
    );
    expect(await store.waiting(), isEmpty);
    expect(
      database.rows('SELECT pipeline_status, integrity_status FROM studies'),
      [
        {'pipeline_status': 'quarantined', 'integrity_status': 'quarantined'},
      ],
    );
  });

  group('turnDownMany', () {
    test('updates mixed statuses across chunks in one request', () async {
      for (var i = 1; i <= 22; i++) {
        await approve(i);
      }
      final waiting = await store.waiting();
      expect(waiting, hasLength(22));

      final later = now.add(const Duration(days: 1));
      database.requests = 0;
      await store.turnDownMany(const [], now: later);
      expect(database.requests, 0);

      await store.turnDownMany([
        for (final (index, item) in waiting.indexed)
          StoryTurnDown(
            story: item,
            integrity: index.isEven
                ? IntegrityStatus.clear
                : IntegrityStatus.retracted,
          ),
      ], now: later);
      expect(database.requests, 1);
      expect(await store.waiting(), isEmpty);

      final rows = database.rows(
        'SELECT cluster_key, pipeline_status, integrity_status, decision_at '
        'FROM studies',
      );
      final byKey = {
        for (final row in rows) row['cluster_key']! as String: row,
      };
      for (final (index, item) in waiting.indexed) {
        final row = byKey[item.clusterKey]!;
        expect(
          row['pipeline_status'],
          index.isEven ? 'rejected' : 'quarantined',
        );
        expect(row['integrity_status'], index.isEven ? 'clear' : 'retracted');
        expect(row['decision_at'], formatUtcTimestamp(later));
      }
    });

    test('rolls back atomically when a batch statement fails', () async {
      for (var i = 1; i <= 21; i++) {
        await approve(i);
      }
      final waiting = await store.waiting();
      final failingKey = waiting.last.clusterKey;

      database.execute(
        'CREATE TRIGGER fail_second_chunk BEFORE UPDATE ON studies '
        "WHEN NEW.cluster_key = '$failingKey' "
        "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
      );

      await expectLater(
        store.turnDownMany([
          for (final item in waiting)
            StoryTurnDown(story: item, integrity: IntegrityStatus.clear),
        ], now: now.add(const Duration(days: 1))),
        throwsA(isA<CloudflareException>()),
      );

      expect(await store.waiting(), hasLength(21));
      expect(
        database.rows('SELECT DISTINCT pipeline_status AS s FROM studies'),
        [
          {'s': 'approved'},
        ],
      );
    });
  });

  test('there is no edition at first', () async {
    expect(await store.latestEdition(), isNull);
    expect(await store.retractedIds(), isEmpty);
  });

  test('an edition turns waiting stories into published ones', () async {
    final first = await approve(1, at: DateTime.utc(2027, 1, 14, 9));
    await approve(2);
    final live = edition([first]);
    await publish(live);
    expect(await store.latestEdition(), live);
    expect((await store.waiting()).single.story.id, storyId(2));
    final [published] = await store.publishedSince(day('2027-01-15'));
    expect(published.story, first);
    expect(database.rows('SELECT edition_date, story_count FROM editions'), [
      {'edition_date': '2027-01-15', 'story_count': 1},
    ]);
  });

  test('a second edition on the same day replaces the first', () async {
    final first = await approve(1);
    final second = await approve(2);
    await publish(edition([first]));
    final merged = edition([first, second], at: '2027-01-15T11:00:00Z');
    await publish(merged);
    expect(await store.latestEdition(), merged);
    expect(database.rows('SELECT * FROM editions'), hasLength(1));
  });

  test('the latest edition is the one for the newest day', () async {
    final first = await approve(1);
    final second = await approve(2);
    await publish(edition([first]));
    final next = edition(
      [second],
      day: '2027-01-16',
      at: '2027-01-16T08:25:00Z',
    );
    await publish(next);
    expect(await store.latestEdition(), next);
  });

  test('an edition that was changed in the database is refused', () async {
    await publish(edition([await approve(1)]));
    database.execute(
      "UPDATE editions SET payload_sha256 = 'x' WHERE story_count = 1",
    );
    await expectLater(
      store.latestEdition(),
      throwsA(isA<CloudflareException>()),
    );
  });

  group('after publication', () {
    late Story story;
    setUp(() async {
      story = await approve(1);
      await publish(edition([story]));
    });

    test('an edition can be brought up to date', () async {
      final second = await approve(2);
      final live = edition([story, second], at: '2027-01-15T08:30:00Z');
      await publish(live);
      expect(await store.revise(live), live);

      final later = now.add(const Duration(days: 3));
      final corrected = await store.correct(
        (await store.byId(second.id))!,
        note: 'The trial had 400 people.',
        now: later,
      );
      await store.retract(
        (await store.byId(story.id))!,
        RetractionStatus.retracted,
        note: 'The journal retracted the paper.',
        now: later,
      );
      database.requests = 0;
      expect(
        await store.revise(live),
        edition([corrected], at: '2027-01-15T08:30:00Z', retracted: [story.id]),
      );
      expect(database.requests, 1);
    });

    test('every public change is on record for the website', () async {
      expect(await store.corrections(), isEmpty);
      await store.correct(
        (await store.byId(story.id))!,
        note: 'The trial had 400 people.',
        now: now.add(const Duration(days: 1)),
      );
      await store.retract(
        (await store.byId(story.id))!,
        RetractionStatus.withdrawn,
        note: 'The study was withdrawn.',
        now: now.add(const Duration(days: 2)),
      );
      // This one was never published, so nobody has to know.
      await approve(2);
      await store.correct(
        (await store.waiting()).single,
        note: 'Not public.',
        now: now,
      );
      Map<String, Object?> entry(String kind, String date, String note) => {
        'kind': kind,
        'date': date,
        'story_id': story.id,
        'headline': story.headline,
        'note': note,
        'source_url': story.primarySource.url,
      };
      expect(
        [for (final change in await store.corrections()) change.toJson()],
        [
          entry('correction', '2027-01-16', 'The trial had 400 people.'),
          entry('retraction', '2027-01-17', 'The study was withdrawn.'),
        ],
      );
    });

    test('a story can be found by its id', () async {
      expect((await store.byId(story.id))?.story, story);
      expect(await store.byId(storyId(99)), isNull);
      await approve(2);
      expect(
        await store.byId(storyId(2)),
        isNull,
        reason: 'a waiting story is not public',
      );
    });

    test('the sweep looks back over the days it asks for', () async {
      expect(await store.publishedSince(day('2027-01-15')), hasLength(1));
      expect(await store.publishedSince(day('2027-01-16')), isEmpty);
    });

    test('a retraction moves the story to the retracted ids', () async {
      final found = await store.byId(story.id);
      await store.retract(
        found!,
        RetractionStatus.retracted,
        note: 'The journal retracted the paper.',
        now: now,
      );
      expect(await store.retractedIds(), [story.id]);
      expect(await store.publishedSince(day('2027-01-15')), isEmpty);
      final after = await store.byId(story.id);
      expect(after?.status, RetractionStatus.retracted);
      expect(
        database.rows(
          'SELECT retracted_at, correction_note FROM published_stories',
        ),
        [
          {
            'retracted_at': '2027-01-15T08:20:00Z',
            'correction_note': 'The journal retracted the paper.',
          },
        ],
      );
      expect(
        database.rows('SELECT integrity_status FROM studies').single.values,
        ['retracted'],
      );
    });

    test('a correction changes the stored story', () async {
      final found = await store.byId(story.id);
      final later = now.add(const Duration(hours: 1));
      final corrected = await store.correct(
        found!,
        note: 'The trial had 400 people.',
        now: later,
      );
      expect(corrected.correctionNote, 'The trial had 400 people.');
      expect(corrected.updatedAt, later);
      expect((await store.byId(story.id))?.story, corrected);
    });

    test('a flag is raised, and a person can dismiss it', () async {
      const notices = {
        IntegritySignal.expressionOfConcern,
        IntegritySignal.trialSuspended,
      };
      var found = (await store.byId(story.id))!;
      await store.flag(found, notices, now: now);
      found = (await store.byId(story.id))!;
      expect(found.status, RetractionStatus.flagged);
      expect(found.notices, notices);
      expect(found.dismissed, isEmpty);
      expect(await store.publishedSince(day('2027-01-15')), hasLength(1));

      await store.dismiss(found, const {
        IntegritySignal.trialSuspended,
      }, now: now);
      found = (await store.byId(story.id))!;
      expect(found.status, RetractionStatus.flagged);
      expect(found.notices, {IntegritySignal.expressionOfConcern});

      await store.dismiss(found, found.notices, now: now);
      found = (await store.byId(story.id))!;
      expect(found.status, RetractionStatus.clear);
      expect(found.notices, isEmpty);
      expect(found.dismissed, notices);
    });

    test('retractedIds selects only p.story_id', () async {
      await store.retract(
        (await store.byId(story.id))!,
        RetractionStatus.retracted,
        note: 'The journal retracted the paper.',
        now: now,
      );
      database.statements.clear();

      expect(await store.retractedIds(), [story.id]);
      final sql = database.statements.single;
      expect(sql, startsWith('SELECT p.story_id FROM published_stories p'));
      expect(sql, isNot(contains('p.*')));
    });

    test(
      'publishedForSweepSince projects only identifiers and notices',
      () async {
        const notices = {IntegritySignal.expressionOfConcern};
        const dismissed = {IntegritySignal.trialSuspended};
        var found = (await store.byId(story.id))!;
        await store.flag(found, {...notices, ...dismissed}, now: now);
        found = (await store.byId(story.id))!;
        await store.dismiss(found, dismissed, now: now);
        database.statements.clear();

        final [sweep] = await store.publishedForSweepSince(day('2027-01-15'));
        expect(sweep.storyId, story.id);
        expect(sweep.clusterKey, 'doi:10.5555/example.1');
        expect(sweep.identifiers, story.primarySource.identifiers);
        expect(sweep.notices, notices);
        expect(sweep.dismissed, dismissed);

        final sql = database.statements.single;
        expect(sql, isNot(contains('p.*')));
        expect(
          sql,
          contains(
            "json_extract(p.story_json, '\$.primary_source.identifiers')",
          ),
        );
        expect(sql, contains("json_extract(p.audit_json, '\$.notices')"));
        expect(sql, contains("json_extract(p.audit_json, '\$.dismissed')"));
      },
    );

    test('byIds loads requested published stories in one query and skips empty '
        'lists', () async {
      final second = await approve(2);
      await publish(edition([story, second]));
      database.statements.clear();
      database.requests = 0;

      expect(await store.byIds(const []), isEmpty);
      expect(database.requests, 0);

      final loaded = await store.byIds([story.id, second.id, story.id]);
      expect(database.requests, 1);
      expect(loaded.keys, unorderedEquals([story.id, second.id]));
      expect(
        database.statements.single,
        contains('p.story_id IN (SELECT value FROM json_each(?))'),
      );
    });
  });

  test('the purge also deletes the quotes of the auditor', () async {
    await approve(1, at: now.subtract(const Duration(days: 14)));
    await approve(2, at: now.subtract(const Duration(days: 13)));
    expect(await studies.purgeExpiredSourceText(now: now), 1);
    expect(
      [
        for (final row in database.rows(
          'SELECT audit_json FROM published_stories ORDER BY story_id',
        ))
          (jsonDecode(row['audit_json']! as String) as Map).keys.toList(),
      ],
      [
        ['mode', 'claims'],
        ['mode', 'claims', 'quotes'],
      ],
    );
  });

  group('recordSweep', () {
    test('persists flags and retractions across chunks in one request', () async {
      final publishedStories = [for (var i = 1; i <= 24; i++) await approve(i)];
      await publish(edition(publishedStories));
      final loaded = await store.publishedSince(day('2027-01-15'));
      expect(loaded, hasLength(24));

      database.requests = 0;
      await store.recordSweep(now: now);
      expect(database.requests, 0);

      final toFlag = loaded.take(21).toList();
      final toRetract = loaded.skip(21).toList();
      await store.recordSweep(
        now: now,
        flags: [
          for (final item in toFlag)
            StoryFlag(
              story: item,
              notices: const {
                IntegritySignal.expressionOfConcern,
                IntegritySignal.trialSuspended,
              },
            ),
        ],
        retractions: [
          StoryRetraction(
            story: toRetract[0],
            status: RetractionStatus.retracted,
            note: 'Retracted note.',
          ),
          StoryRetraction(
            story: toRetract[1],
            status: RetractionStatus.withdrawn,
            note: 'Withdrawn note.',
          ),
          StoryRetraction(
            story: toRetract[2],
            status: RetractionStatus.retracted,
            note: 'Second retracted note.',
          ),
        ],
      );
      expect(database.requests, 1);

      for (final item in toFlag) {
        final after = (await store.byId(item.story.id))!;
        expect(after.status, RetractionStatus.flagged);
        expect(after.notices, {
          IntegritySignal.expressionOfConcern,
          IntegritySignal.trialSuspended,
        });
        expect(after.dismissed, isEmpty);
      }

      expect(
        await store.retractedIds(),
        unorderedEquals([for (final item in toRetract) item.story.id]),
      );
      final retractedStudies = database.rows(
        "SELECT cluster_key FROM studies WHERE integrity_status = 'retracted'",
      );
      expect(retractedStudies, hasLength(3));
    });

    test('rolls back atomically when a batch statement fails', () async {
      final first = await approve(1);
      final second = await approve(2);
      await publish(edition([first, second]));
      final loaded = await store.publishedSince(day('2027-01-15'));

      database.execute(
        'CREATE TRIGGER fail_second_retract BEFORE UPDATE ON published_stories '
        "WHEN NEW.story_id = '${loaded[1].story.id}' "
        "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
      );

      await expectLater(
        store.recordSweep(
          now: now,
          flags: [
            StoryFlag(
              story: loaded[0],
              notices: const {IntegritySignal.expressionOfConcern},
            ),
          ],
          retractions: [
            StoryRetraction(
              story: loaded[1],
              status: RetractionStatus.retracted,
              note: 'Retracted.',
            ),
          ],
        ),
        throwsA(isA<CloudflareException>()),
      );

      final afterFirst = (await store.byId(loaded[0].story.id))!;
      final afterSecond = (await store.byId(loaded[1].story.id))!;
      expect(afterFirst.status, RetractionStatus.clear);
      expect(afterFirst.notices, isEmpty);
      expect(afterSecond.status, RetractionStatus.clear);
    });
  });

  group('query plans', () {
    test('waiting drives from idx_studies_status and probes idx_published_stories_cluster_mode', () async {
      await store.waiting();
      final call = database.calls.last;
      final plan = database.queryPlan(call.sql, call.values);
      expect(plan, anyElement(contains('idx_studies_status')));
      expect(plan, anyElement(contains('idx_published_stories_cluster_mode')));
      expect(plan, everyElement(isNot(contains('SCAN studies'))));
      expect(plan, everyElement(isNot(contains('SCAN published_stories'))));
    });

    test('publishedSince uses idx_published_stories_mode_date_asc without a temp sort', () async {
      await store.publishedSince(day('2027-01-15'));
      final call = database.calls.last;
      final plan = database.queryPlan(call.sql, call.values);
      expect(plan, anyElement(contains('idx_published_stories_mode_date_asc')));
      expect(plan, everyElement(isNot(contains('SCAN published_stories'))));
      expect(plan, everyElement(isNot(contains('SCAN studies'))));
      expect(
        plan,
        everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
      );
    });

    test('publishedForSweepSince uses idx_published_stories_mode_date_asc without a temp sort', () async {
      await store.publishedForSweepSince(day('2027-01-15'));
      final call = database.calls.last;
      final plan = database.queryPlan(call.sql, call.values);
      expect(plan, anyElement(contains('idx_published_stories_mode_date_asc')));
      expect(plan, everyElement(isNot(contains('SCAN published_stories'))));
      expect(plan, everyElement(isNot(contains('SCAN studies'))));
      expect(
        plan,
        everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
      );
    });

    test(
      'corrections uses idx_published_stories_corrections without a temp sort',
      () async {
        await store.corrections();
        final call = database.calls.last;
        final plan = database.queryPlan(call.sql, call.values);
        expect(plan, anyElement(contains('idx_published_stories_corrections')));
        expect(plan, everyElement(isNot(contains('SCAN published_stories'))));
        expect(plan, everyElement(isNot(contains('SCAN studies'))));
        expect(
          plan,
          everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
        );
      },
    );

    test(
      'rehearsed uses idx_published_stories_mode_date_desc without a temp sort',
      () async {
        await store.rehearsed();
        final call = database.calls.last;
        final plan = database.queryPlan(call.sql, call.values);
        expect(
          plan,
          anyElement(contains('idx_published_stories_mode_date_desc')),
        );
        expect(plan, everyElement(isNot(contains('SCAN published_stories'))));
        expect(plan, everyElement(isNot(contains('SCAN studies'))));
        expect(
          plan,
          everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
        );
      },
    );
  });
}
