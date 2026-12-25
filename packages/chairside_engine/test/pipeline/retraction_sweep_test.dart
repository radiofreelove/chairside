import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/news_room.dart';
import '../support/sample_stories.dart';
import '../support/study_records.dart';

void main() {
  late NewsRoom room;
  setUp(() => room = NewsRoom());
  tearDown(() => room.close());

  Map<String, Object?> lastRun() => room.database
      .rows('SELECT * FROM pipeline_runs ORDER BY rowid DESC LIMIT 1')
      .single;

  String doi(int number) => '10.5555/example.$number';

  /// The id of the published story about the study [number].
  Future<String> storyAbout(int number) async => [
    for (final it in await room.stores.stories.publishedSince(
      CalendarDate.parse('2026-01-01'),
    ))
      if (it.story.primarySource.identifiers.doi == doi(number)) it.story.id,
  ].single;

  Future<void> publishTwoStudies() async {
    room
      ..listStudy(1)
      ..listStudy(2);
    await room.run();
    expect((await room.liveEdition())!.stories, hasLength(2));
    room.now = DateTime.utc(2027, 1, 18, 9, 24);
    room.services.requests.clear();
    room.log.clear();
  }

  test('does nothing before the first edition', () async {
    await room.sweep();
    expect(lastRun()['job_type'], 'sweep');
    expect(lastRun()['status'], 'succeeded');
    expect(room.services.liveEdition, isNull);
  });

  test(
    'uses narrow projection and reads editions once when all stories are clear',
    () async {
      await publishTwoStudies();
      room.database.statements.clear();

      await room.sweep();
      expect(
        room.database.statements.where(
          (sql) => sql.contains('p.story_id, p.cluster_key,'),
        ),
        hasLength(1),
      );
      expect(
        room.database.statements.where(
          (sql) =>
              sql.startsWith('SELECT p.* FROM published_stories p') &&
              sql.contains('p.story_id = ?'),
        ),
        isEmpty,
      );
      expect(
        room.database.statements.where(
          (sql) => sql.startsWith(
            'SELECT payload_sha256, envelope_json FROM editions',
          ),
        ),
        hasLength(1),
      );
    },
  );

  test(
    'loads full story via byId only for stories with actionable notices',
    () async {
      await publishTwoStudies();
      room.notices[doi(1)] = ['expression_of_concern'];
      room.database.statements.clear();

      await room.sweep();
      expect(
        room.database.statements.where(
          (sql) =>
              sql.startsWith('SELECT p.* FROM published_stories p') &&
              sql.contains('p.story_id = ?'),
        ),
        hasLength(1),
      );
    },
  );

  test('leaves sound studies alone', () async {
    await publishTwoStudies();
    final before = room.services.liveEdition;
    await room.sweep();
    expect(room.services.liveEdition, same(before));
    expect(room.alerts(), isEmpty);
    expect(lastRun()['counts_json'], '{"checked":2}');
    expect('${room.log}', contains('Checked 2 published stories'));
  });

  test('takes down a story whose paper was retracted', () async {
    await publishTwoStudies();
    final id = await storyAbout(1);
    final kept = await storyAbout(2);
    room.notices[doi(1)] = ['retraction'];
    await room.sweep();

    final live = (await room.liveEdition())!;
    expect(live.stories.map((it) => it.id), [kept]);
    expect(live.retractedIds, [id]);
    expect(live.editionDate, CalendarDate.parse('2027-01-15'));
    expect(room.alerts(), ['Took down story $id']);
    final [change] = await room.stores.stories.corrections();
    expect(change.kind, CorrectionKind.retraction);
    expect(change.storyId, id);
    expect(change.date, CalendarDate.parse('2027-01-18'));
    expect(checkCorrectionNote(change.note), isEmpty);
    expect(change.note, contains('retracted'));

    await room.sweep();
    expect(room.alerts(), hasLength(1));
  });

  test('takes down a story whose paper was withdrawn', () async {
    await publishTwoStudies();
    room.notices[doi(1)] = ['withdrawal'];
    await room.sweep();
    expect((await room.liveEdition())!.stories, hasLength(1));
    final [change] = await room.stores.stories.corrections();
    expect(checkCorrectionNote(change.note), isEmpty);
    expect(change.note, contains('withdrawn'));
  });

  group('a notice that needs a person', () {
    test('leaves the story live and opens an issue', () async {
      await publishTwoStudies();
      final before = room.services.liveEdition;
      final id = await storyAbout(1);
      room.notices[doi(1)] = ['expression_of_concern'];
      await room.sweep();
      await room.sweep();
      expect(room.services.liveEdition, same(before));
      expect(room.alerts(), [
        'Read a notice about story $id: the journal published an expression '
            'of concern',
      ]);
      final stored = (await room.stores.stories.byId(id))!;
      expect(stored.status, RetractionStatus.flagged);
      expect(stored.notices, {IntegritySignal.expressionOfConcern});
      expect(await room.stores.stories.corrections(), isEmpty);
    });

    test('comes back when nobody decided', () async {
      await publishTwoStudies();
      room.notices[doi(1)] = ['expression_of_concern'];
      await room.sweep();
      room.services.gitHub.issues.single['state'] = 'closed';
      await room.sweep();
      expect(room.alerts(), hasLength(2));
    });

    test('stays quiet once a person dismissed it', () async {
      await publishTwoStudies();
      final id = await storyAbout(1);
      room.notices[doi(1)] = ['expression_of_concern'];
      await room.sweep();
      await room.override(
        OverrideAction.dismissFlag,
        id,
        note: 'expressionOfConcern',
      );
      room.services.gitHub.issues.single['state'] = 'closed';
      await room.sweep();
      expect(room.alerts(), hasLength(1));
      expect(
        (await room.stores.stories.byId(id))!.status,
        RetractionStatus.clear,
      );

      room.notices[doi(1)] = ['expression_of_concern', 'partial_retraction'];
      await room.sweep();
      expect(room.alerts(), hasLength(2), reason: 'this one is new');
    });

    test('never hides another one that came later', () async {
      await publishTwoStudies();
      final id = await storyAbout(1);
      room.notices[doi(1)] = ['expression_of_concern'];
      await room.sweep();
      room.notices[doi(1)] = ['expression_of_concern', 'partial_retraction'];
      await room.sweep();
      expect(
        room.alerts(),
        hasLength(2),
        reason: 'the first issue is still open and names only one of them',
      );

      Future<StoredStory> afterReading(String notice) async {
        await room.override(OverrideAction.dismissFlag, id, note: notice);
        return (await room.stores.stories.byId(id))!;
      }

      final first = await afterReading('expressionOfConcern');
      expect(first.status, RetractionStatus.flagged);
      expect(first.notices, {IntegritySignal.partialRetraction});
      expect(first.dismissed, {IntegritySignal.expressionOfConcern});
      final second = await afterReading('partialRetraction');
      expect(second.status, RetractionStatus.clear);
      expect(second.notices, isEmpty);
    });

    test('ends in a retraction when the journal goes that far', () async {
      await publishTwoStudies();
      room.notices[doi(1)] = ['expression_of_concern'];
      await room.sweep();
      room.notices[doi(1)] = ['expression_of_concern', 'retraction'];
      await room.sweep();
      expect((await room.liveEdition())!.stories, hasLength(1));
    });
  });

  test('an outage changes nothing', () async {
    await publishTwoStudies();
    final before = room.services.liveEdition;
    room.unreachable.addAll([doi(1), doi(2)]);
    await room.sweep();
    expect(room.services.liveEdition, same(before));
    expect(room.alerts(), isEmpty);
    expect(lastRun()['counts_json'], '{"checked":2,"unchecked":2}');
    expect('${room.log}', contains('::warning::'));
  });

  test('a retraction that did not get out goes out the next time', () async {
    await publishTwoStudies();
    final id = await storyAbout(1);
    room.notices[doi(1)] = ['retraction'];
    room.services.refusesUploads = true;
    await expectLater(room.sweep(), throwsA(isA<DeployException>()));
    expect(lastRun()['status'], 'failed');
    expect(room.alerts(), contains('Took down story $id'));
    expect((await room.liveEdition())!.stories, hasLength(2));

    room.services.refusesUploads = false;
    await room.sweep();
    expect((await room.liveEdition())!.retractedIds, [id]);
  });

  test('an old story is left alone after a year', () async {
    await publishTwoStudies();
    room
      ..now = DateTime.utc(2028, 1, 17, 9, 24)
      ..notices[doi(1)] = ['retraction'];
    await room.sweep();
    expect(lastRun()['counts_json'], '{"checked":0}');
  });

  test('the public log names no story and no study', () async {
    await publishTwoStudies();
    final id = await storyAbout(1);
    room.notices[doi(1)] = ['retraction'];
    room.notices[doi(2)] = ['expression_of_concern'];
    await room.sweep();
    final log = '${room.log}'.toLowerCase();
    for (final secret in [
      id,
      storyId(1),
      '10.5555',
      'zelvorafine',
      inventedAbstract.substring(0, 30).toLowerCase(),
    ]) {
      expect(log, isNot(contains(secret)));
    }
  });
}
