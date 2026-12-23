import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/news_room.dart';
import '../support/sample_stories.dart';

void main() {
  late NewsRoom room;
  setUp(() async {
    room = NewsRoom()..listStudy(1);
    await room.run();
    room.now = DateTime.utc(2027, 1, 20, 12);
  });
  tearDown(() => room.close());

  Map<String, Object?> lastRun() => room.database
      .rows('SELECT * FROM pipeline_runs ORDER BY rowid DESC LIMIT 1')
      .single;

  final refused = throwsA(isA<OverrideException>());

  test('retract takes the story out and tells every app', () async {
    await room.override(
      OverrideAction.retract,
      storyId(1),
      note: 'The story named the wrong medicine.',
    );
    final live = (await room.liveEdition())!;
    expect(live.stories, isEmpty);
    expect(live.retractedIds, [storyId(1)]);
    final [change] = await room.stores.stories.corrections();
    expect(change.note, 'The story named the wrong medicine.');
    expect(change.date, CalendarDate.parse('2027-01-20'));
    expect(lastRun()['job_type'], 'override');
    expect(lastRun()['status'], 'succeeded');
  });

  test('correct puts a note on the live story', () async {
    await room.override(
      OverrideAction.correct,
      storyId(1),
      note: 'The trial had 400 people.',
    );
    final [story] = (await room.liveEdition())!.stories;
    expect(story.correctionNote, 'The trial had 400 people.');
    expect(story.updatedAt, room.now);
    final [change] = await room.stores.stories.corrections();
    expect(change.kind, CorrectionKind.correction);
  });

  test('the same decision twice changes nothing more', () async {
    for (final action in [OverrideAction.correct, OverrideAction.retract]) {
      Future<void> decide() =>
          room.override(action, storyId(1), note: 'The year was wrong.');
      await decide();
      final live = room.services.liveEdition;
      final changes = [
        for (final change in await room.stores.stories.corrections())
          change.toJson(),
      ];
      room.now = room.now.add(const Duration(days: 1));
      await decide();
      expect(room.services.liveEdition, same(live));
      expect([
        for (final change in await room.stores.stories.corrections())
          change.toJson(),
      ], changes);
    }
  });

  test('a decision that did not get out can be repeated', () async {
    Future<void> decide() => room.override(
      OverrideAction.retract,
      storyId(1),
      note: 'The story named the wrong medicine.',
    );
    room.services.refusesUploads = true;
    await expectLater(decide(), throwsA(isA<DeployException>()));
    expect(lastRun()['status'], 'failed');
    room.services.refusesUploads = false;
    await decide();
    expect((await room.liveEdition())!.retractedIds, [storyId(1)]);
  });

  test('works on an edition that nobody saw arrive', () async {
    room
      ..services.staleReads = 10
      ..listStudy(2);
    await expectLater(room.run(), throwsA(isA<ReadBackException>()));
    expect((await room.liveEdition())!.stories.single.id, storyId(2));

    await room.override(
      OverrideAction.retract,
      storyId(2),
      note: 'The story named the wrong medicine.',
    );
    final live = (await room.liveEdition())!;
    expect(live.stories, isEmpty);
    expect(live.retractedIds, [storyId(2)]);
  });

  test('a story from an older edition is retracted too', () async {
    room.listStudy(2);
    await room.run();
    await room.override(
      OverrideAction.retract,
      storyId(1),
      note: 'The story named the wrong medicine.',
    );
    final live = (await room.liveEdition())!;
    expect(live.stories.map((it) => it.id), [storyId(2)]);
    expect(live.retractedIds, [storyId(1)]);
  });

  test('dismiss-flag needs a notice and changes nothing public', () async {
    await expectLater(
      room.override(OverrideAction.dismissFlag, storyId(1), note: 'correction'),
      refused,
    );
    await room.stores.stories.flag(
      (await room.stores.stories.byId(storyId(1)))!,
      const {IntegritySignal.correction},
      now: room.now,
    );
    final live = room.services.liveEdition;
    await room.override(
      OverrideAction.dismissFlag,
      storyId(1),
      note: 'correction',
    );
    expect(room.services.liveEdition, same(live));
    expect(await room.stores.stories.corrections(), isEmpty);
    expect((await room.stores.stories.byId(storyId(1)))!.dismissed, const {
      IntegritySignal.correction,
    });
  });

  test('dismiss-flag takes only a notice that was read', () async {
    final stories = room.stores.stories;
    const waiting = {
      IntegritySignal.expressionOfConcern,
      IntegritySignal.trialSuspended,
    };
    await stories.flag(
      (await stories.byId(storyId(1)))!,
      waiting,
      now: room.now,
    );
    for (final note in ['', 'I read it.', 'correction', 'trialSuspended, x']) {
      await expectLater(
        room.override(OverrideAction.dismissFlag, storyId(1), note: note),
        throwsA(
          isA<OverrideException>().having(
            (it) => it.message,
            'message',
            contains('expressionOfConcern, trialSuspended'),
          ),
        ),
        reason: note,
      );
    }
    expect((await stories.byId(storyId(1)))!.notices, waiting);

    await room.override(
      OverrideAction.dismissFlag,
      storyId(1),
      note: 'Expression of concern, trialSuspended',
    );
    expect((await stories.byId(storyId(1)))!.status, RetractionStatus.clear);
  });

  test('says what is wrong with a decision and does nothing', () async {
    final live = room.services.liveEdition;
    for (final (action, id, note, words) in [
      (OverrideAction.retract, storyId(9), 'A note.', 'No published story'),
      (OverrideAction.retract, 'story 1', 'A note.', 'not a story id'),
      (OverrideAction.retract, storyId(1), '', 'Say what was wrong'),
      (
        OverrideAction.correct,
        storyId(1),
        'A miracle!',
        'without calling it a miracle',
      ),
      (
        OverrideAction.correct,
        storyId(1),
        List.filled(81, 'word').join(' '),
        'at most 80 words',
      ),
    ]) {
      await expectLater(
        room.override(action, id, note: note),
        throwsA(
          isA<OverrideException>().having(
            (it) => '$it',
            'text',
            contains(words),
          ),
        ),
      );
    }
    expect(room.services.liveEdition, same(live));
    expect(await room.stores.stories.corrections(), isEmpty);
  });

  test('a retracted story cannot be corrected', () async {
    await room.override(
      OverrideAction.retract,
      storyId(1),
      note: 'The story named the wrong medicine.',
    );
    await expectLater(
      room.override(OverrideAction.correct, storyId(1), note: 'A note.'),
      refused,
    );
  });

  test('a story that waits for an edition is not public yet', () async {
    for (var number = 2; number <= 8; number++) {
      room.listStudy(number);
    }
    await room.run();
    final [waiting] = await room.stores.stories.waiting();
    await expectLater(
      room.override(
        OverrideAction.retract,
        waiting.story.id,
        note: 'The story named the wrong medicine.',
      ),
      refused,
    );
  });
}
