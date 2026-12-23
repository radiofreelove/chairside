import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/control_room.dart';
import '../support/fake_web.dart';
import '../support/sample_stories.dart';

void main() {
  late ControlRoom room;
  setUp(() async => room = await ControlRoom.open());
  tearDown(() => room.close());

  CorrectionsLog corrections() => CorrectionsLog.parse(
    room.root.file('config/corrections.json').readAsStringSync(),
  );

  Future<void> publishOnePaper() async {
    room.web.papers.add(1);
    expect((await room.run(['run', '--live'])).exitCode, 0);
    expect((await room.liveEdition())!.stories, hasLength(1));
    room.now = DateTime.utc(2027, 1, 18, 9, 23);
  }

  group('sweep', () {
    test('has nothing to do before the first edition', () async {
      room.environment.remove('EDITION_SIGNING_KEY');
      final result = await room.run(['sweep']);
      expect(result.exitCode, 0);
      expect(corrections().entries, isEmpty);
    });

    test('takes a retracted paper down and notes it for the site', () async {
      await publishOnePaper();
      room.web.notices[FakeWeb.doi(1)] = ['retraction'];
      final result = await room.run(['sweep']);
      expect(result.err, isEmpty);
      expect(result.exitCode, 0);
      expect((await room.liveEdition())!.retractedIds, [storyId(1)]);
      final entry = corrections().entries.single;
      expect(entry.kind, CorrectionKind.retraction);
      expect(entry.storyId, storyId(1));
      expect(result.out, contains('config/corrections.json'));
      expect(room.alerts(), ['Took down story ${storyId(1)}']);
    });

    test('keeps words that somebody improved', () async {
      await publishOnePaper();
      room.web.notices[FakeWeb.doi(1)] = ['retraction'];
      await room.run(['sweep']);
      final file = room.root.file('config/corrections.json');
      final better = file.readAsStringSync().replaceFirst(
        'The journal retracted',
        'The Example Journal retracted',
      );
      file.writeAsStringSync(better);
      room.now = room.now.add(const Duration(days: 7));
      final result = await room.run(['sweep']);
      expect(file.readAsStringSync(), better);
      expect(result.out, isNot(contains('config/corrections.json')));
    });

    test('tells the site even when readers did not get the edition', () async {
      await publishOnePaper();
      room.web.notices[FakeWeb.doi(1)] = ['retraction'];
      room.services.isSiteDown = true;
      final result = await room.run(['sweep']);
      expect(result.exitCode, 1);
      expect(result.err, contains('did not give it back in time'));
      expect(corrections().entries.single.storyId, storyId(1));
    });

    test('repairs a corrections file that lost an entry', () async {
      await publishOnePaper();
      room.web.notices[FakeWeb.doi(1)] = ['retraction'];
      final file = room.root.file('config/corrections.json');
      final empty = file.readAsStringSync();
      await room.run(['sweep']);
      file.writeAsStringSync(empty);
      await room.run(['sweep']);
      expect(corrections().entries, hasLength(1));
    });
  });

  group('override', () {
    List<String> command(String action, String id, [String? note]) => [
      'override',
      '--action',
      action,
      '--story-id',
      id,
      if (note != null) ...['--note', note],
    ];

    test('corrects a story in the app and on the site', () async {
      await publishOnePaper();
      final result = await room.run(
        command('correct', storyId(1), 'The trial had 400 people.'),
      );
      expect(result.err, isEmpty);
      expect(result.exitCode, 0);
      expect(
        (await room.liveEdition())!.stories.single.correctionNote,
        'The trial had 400 people.',
      );
      expect(corrections().entries.single.note, 'The trial had 400 people.');
    });

    test('a second correction on one day replaces the first', () async {
      await publishOnePaper();
      await room.run(command('correct', storyId(1), 'It had 400 people.'));
      await room.run(command('correct', storyId(1), 'It had 401 people.'));
      expect(corrections().entries.single.note, 'It had 401 people.');
    });

    test('retracts a story in the app and on the site', () async {
      await publishOnePaper();
      final result = await room.run(
        command('retract', storyId(1), 'The story named the wrong medicine.'),
      );
      expect(result.exitCode, 0);
      expect((await room.liveEdition())!.stories, isEmpty);
      expect(corrections().entries.single.kind, CorrectionKind.retraction);
    });

    test('tells the site even when readers did not get the edition', () async {
      await publishOnePaper();
      room.services.isSiteDown = true;
      final result = await room.run(
        command('retract', storyId(1), 'The story named the wrong medicine.'),
      );
      expect(result.exitCode, 1);
      expect(result.err, contains('did not give it back in time'));
      expect(corrections().entries.single.kind, CorrectionKind.retraction);
    });

    test('dismisses a notice without a word in public', () async {
      await publishOnePaper();
      room.web.notices[FakeWeb.doi(1)] = ['expression_of_concern'];
      await room.run(['sweep']);
      final before = room.services.liveEdition;
      final result = await room.run(
        command('dismiss-flag', storyId(1), 'expressionOfConcern'),
      );
      expect(result.exitCode, 0);
      expect(room.services.liveEdition, same(before));
      expect(corrections().entries, isEmpty);
    });

    test('leaves better words alone when it refuses a note', () async {
      await publishOnePaper();
      await room.run(command('correct', storyId(1), 'It had 400 people.'));
      final file = room.root.file('config/corrections.json');
      final better = file.readAsStringSync().replaceFirst(
        'It had 400 people.',
        'The trial had 400 people.',
      );
      file.writeAsStringSync(better);
      final result = await room.run(command('correct', storyId(1), 'Sorry!'));
      expect(result.exitCode, 1);
      expect(file.readAsStringSync(), better);
    });

    test('says what is wrong with a note', () async {
      await publishOnePaper();
      final result = await room.run(command('correct', storyId(1), 'Sorry!'));
      expect(result.exitCode, 1);
      expect(result.err, startsWith('The note cannot be published.'));
    });

    test('needs an action and a story', () async {
      for (final arguments in [
        ['override', '--story-id', storyId(1), '--note', 'A note.'],
        ['override', '--action', 'retract', '--note', 'A note.'],
        ['override', '--action', 'delete', '--story-id', storyId(1)],
      ]) {
        expect((await room.run(arguments)).exitCode, 64);
      }
      expect(room.services.requests, isEmpty);
    });
  });
}
