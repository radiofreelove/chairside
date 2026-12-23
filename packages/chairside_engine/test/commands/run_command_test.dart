import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/ai_answers.dart';
import '../support/control_room.dart';
import '../support/fake_services.dart';
import '../support/fake_web.dart';
import '../support/sample_stories.dart';
import '../support/study_records.dart';

void main() {
  late ControlRoom room;
  late FakeServices services;
  setUp(() async {
    room = await ControlRoom.open();
    services = room.services;
  });
  tearDown(() => room.close());

  Iterable<String> hosts() => {for (final url in room.web.asked) url.host};

  List<Map<String, Object?>> ledger() => room.database.rows(
    "SELECT * FROM ai_spend_ledger WHERE run_id != 'earlier' ORDER BY id",
  );

  group('live', () {
    test('takes a new paper through all seven gates', () async {
      room.web.papers.add(1);
      services.onDraft = (_) => {
        ...draftJson(),
        'headline': 'A miracle for people with lung cancer.',
      };
      final result = await room.run(['run', '--live']);
      expect(result.err, isEmpty);
      expect(result.exitCode, 0);
      expect(services.aiCalls, [
        'triage',
        'draft',
        'repair',
        'quotes',
        'editorial',
      ]);

      final edition = (await room.liveEdition())!;
      final story = edition.stories.single;
      expect(story.headline, draftJson()['headline']);
      expect(story.primarySource.identifiers.doi, FakeWeb.doi(1));
      expect(story.audit.rulesPassed, RuleId.values.length);
      expect(story.audit.drafterModel, 'gemini-helium');
      expect(story.audit.auditorModels, [
        '@cf/meta/llama-4-scout-17b-16e-instruct',
        '@cf/mistralai/mistral-small-3.1-24b-instruct',
      ]);
      expect(result.out, contains('Published 1 new stories.'));
      expect(room.alerts(), isEmpty);
    });

    test('is what a scheduled run does once it is switched on', () async {
      room.web.papers.add(1);
      final result = await room.run(['run']);
      expect(result.exitCode, 0);
      expect(await room.liveEdition(), isNotNull);
      expect(room.lastRun()['run_id'], '1001-1');
      expect(room.lastRun()['job_type'], 'daily');
      expect(room.lastRun()['status'], 'succeeded');
    });

    test('is refused while it is switched off', () async {
      for (final value in ['false', '', 'TRUE', '1']) {
        room.environment['AUTOPUBLISH_ENABLED'] = value;
        final result = await room.run(['run', '--live']);
        expect(result.exitCode, 1, reason: value);
        expect(result.err, contains('AUTOPUBLISH_ENABLED'));
      }
      expect(services.requests, isEmpty);
      expect(room.web.asked, isEmpty);
    });

    test('stops at once when no app trusts the key', () async {
      room.environment['EDITION_SIGNING_KEY'] = ControlRoom.signingKeyPem(
        utf8.encode('another key for this test only.!'),
      );
      final result = await room.run(['run', '--live']);
      expect(result.exitCode, 1);
      expect(result.err, contains('config/edition_keys.json'));
      expect(services.aiCalls, isEmpty);
    });

    test('says when the signing key cannot be read', () async {
      room.environment['EDITION_SIGNING_KEY'] = 'not a key';
      final result = await room.run(['run', '--live']);
      expect(result.exitCode, 1);
      expect(result.err, contains('EDITION_SIGNING_KEY'));
      expect(result.err, isNot(contains('not a key')));
    });
  });

  group('shadow', () {
    test('is what a scheduled run does before the launch', () async {
      room.environment
        ..['AUTOPUBLISH_ENABLED'] = 'false'
        ..remove('EDITION_SIGNING_KEY');
      room.web.papers.add(1);
      final result = await room.run(['run']);
      expect(result.exitCode, 0);
      expect(result.out, contains('This was a rehearsal'));
      expect(services.liveEdition, isNull);
      expect(
        room.database.rows('SELECT story_id FROM published_stories'),
        hasLength(1),
      );
    });

    test('can be asked for after the launch', () async {
      room.web.papers.add(1);
      await room.run(['run', '--shadow']);
      expect(services.aiCalls, hasLength(4));
      expect(services.liveEdition, isNull);
    });
  });

  group('intake only', () {
    test('reads all twelve sources and needs no key to a model', () async {
      room.environment
        ..remove('EDITION_SIGNING_KEY')
        ..remove('GEMINI_API_KEY');
      room.web
        ..papers.add(1)
        ..approvals.add(2);
      final result = await room.run(['run', '--intake-only']);
      expect(result.err, isEmpty);
      expect(result.exitCode, 0);
      expect(services.aiCalls, isEmpty);
      expect(
        room.database.rows(
          'SELECT source_id FROM source_health WHERE consecutive_failures = 0',
        ),
        hasLength(12),
      );
      expect(hosts(), isNot(contains('api.crossref.org')));
      expect(result.out, contains('Read 12 sources'));
      expect(result.out, contains('2 new'));
    });
  });

  test('the site learns of a correction in every mode', () async {
    room.web.papers.add(1);
    await room.run(['run', '--live']);
    final file = room.root.file('config/corrections.json');
    final empty = file.readAsStringSync();
    await room.run([
      'override',
      '--action=correct',
      '--story-id=${storyId(1)}',
      '--note=The trial had 400 people.',
    ]);
    final full = file.readAsStringSync();
    expect(full, isNot(empty));
    for (final mode in ['live', 'shadow', 'intake-only']) {
      // Until the change is merged, every run starts with the old file.
      file.writeAsStringSync(empty);
      final result = await room.run(['run', '--$mode']);
      expect(result.exitCode, 0, reason: mode);
      expect(file.readAsStringSync(), full, reason: mode);
    }
  });

  test('two modes at once are a mistake, and so is a bare word', () async {
    for (final arguments in [
      ['run', '--live', '--shadow'],
      ['run', 'intake-only'],
    ]) {
      expect((await room.run(arguments)).exitCode, 64);
    }
    expect(services.requests, isEmpty);
  });

  test('a missing variable is named', () async {
    for (final name in [
      'CLOUDFLARE_ACCOUNT_ID',
      'CLOUDFLARE_API_TOKEN',
      'CLOUDFLARE_D1_DATABASE_ID',
      'GEMINI_API_KEY',
      'EDITION_SIGNING_KEY',
    ]) {
      final value = room.environment.remove(name)!;
      final result = await room.run(['run', '--live']);
      expect(result.exitCode, 1);
      expect(result.err, 'Set the environment variable $name.\n');
      room.environment[name] = value;
    }
    expect(room.web.asked, isEmpty);
  });

  group('a hard stop', () {
    setUp(() => room.web.papers.add(1));

    Future<void> expectStopped({List<String> alerts = const []}) async {
      final result = await room.run(['run', '--live']);
      expect(result.exitCode, 0);
      expect(services.aiCalls, isEmpty);
      expect(ledger(), isEmpty);
      expect(room.lastRun()['status'], 'stopped_budget');
      expect(room.alerts(), alerts);
    }

    test('comes before a day could cost more than 0.75 dollars', () async {
      await room.run(['run', '--intake-only']);
      room.spend(749000);
      await expectStopped();
    });

    test('comes before a month could cost more than 15 dollars', () async {
      await room.run(['run', '--intake-only']);
      room.spend(14999000, day: '2027-01-14');
      await expectStopped(
        alerts: [
          r'Gemini spending passed $12.00 in 2027-01',
          'Gemini calls are stopped for 2027-01',
        ],
      );
    });

    test('comes earlier when a variable lowers the cap', () async {
      await room.run(['run', '--intake-only']);
      room.environment['GEMINI_DAILY_HARD_CAP_MICRO_USD'] = '1000';
      await expectStopped();
    });

    test('never comes later because of a variable', () async {
      await room.run(['run', '--intake-only']);
      room.environment
        ..['GEMINI_DAILY_HARD_CAP_MICRO_USD'] = '99000000'
        ..['GEMINI_MONTHLY_HARD_CAP_MICRO_USD'] = '99000000'
        ..['GEMINI_MONTHLY_WARN_MICRO_USD'] = '99000000';
      room.spend(749000);
      await expectStopped();
    });

    test('is the answer to a database that does not answer', () async {
      room.database.isDown = true;
      final result = await room.run(['run', '--live']);
      expect(result.exitCode, 1);
      expect(result.err, 'Cloudflare could not use the database (HTTP 503).\n');
      expect(services.aiCalls, isEmpty);
    });
  });

  test('a cap that is not a number stops the run', () async {
    room.environment['GEMINI_MONTHLY_WARN_MICRO_USD'] = r'$12';
    final result = await room.run(['run', '--live']);
    expect(result.exitCode, 1);
    expect(result.err, contains('GEMINI_MONTHLY_WARN_MICRO_USD'));
    expect(services.requests, isEmpty);
  });

  test('every Gemini call is unstored, limited, and on record', () async {
    room.web.papers.add(1);
    await room.run(['run', '--live']);
    final calls = services.requests.where(
      (it) => it.url.host == 'generativelanguage.googleapis.com',
    );
    expect(calls, hasLength(2));
    for (final call in calls) {
      final body = jsonDecode(call.body) as Map<String, Object?>;
      expect(body['store'], false);
      expect(call.url.query, isEmpty);
    }
    expect(ledger().map((row) => row['stage']), ['triage', 'draft']);
    expect(ledger().map((row) => row['store_flag']), everyElement(0));
  });

  test('two weeks later only public text is left', () async {
    room.web
      ..papers.add(1)
      ..approvals.add(2);
    services.onTriage = (_) => triageJson(isPatientNews: false);
    await room.run(['run', '--live']);
    List<Object?> kept() => [
      for (final row in room.database.rows(
        'SELECT license_tier, source_text IS NOT NULL AS has_text '
        'FROM studies ORDER BY license_tier',
      ))
        ...row.values,
    ];
    expect(kept(), ['abstract_only', 1, 'public_domain', 1]);
    room.now = room.now.add(const Duration(days: 14));
    await room.run(['run', '--live']);
    expect(kept(), ['abstract_only', 0, 'public_domain', 1]);
  });

  test(
    'nothing printed or reported holds a key or unpublished words',
    () async {
      room.web
        ..papers.addAll([1, 2, 3])
        ..approvals.add(4)
        ..down.add('clinicaltrials.gov');
      var drafts = 0;
      services
        ..onTriage = ((input) => input.contains('FDA approves')
            ? triageJson(stage: 'regulatory_decision', jurisdiction: 'us')
            : triageJson())
        // Every card breaks a rule, and one audit is refused.
        ..onDraft = ((_) => drafts++ == 0
            ? draftJson()
            : {...draftJson(), 'headline': 'A miracle for lung cancer.'})
        ..onRepair = ((_) => {
          ...draftJson(),
          'headline': 'A miracle for lung cancer.',
        })
        ..onEditorial = (_) => {...verdictJson(), 'no_medical_advice': false};
      await room.run(['run', '--live']);
      room.database.isDown = true;
      await room.run(['run', '--live']);
      room.database.isDown = false;
      services.refusesUploads = true;
      await room.run(['run', '--live']);

      expect(room.alerts(), isNotEmpty);
      final public = [
        '${room.printed}',
        for (final request in services.gitHub.requests) request.body,
      ].join('\n').toLowerCase();
      for (final secret in [
        for (final it in room.environment.entries)
          if (it.key.contains(RegExp('KEY|TOKEN')))
            ...it.value.trim().split('\n'),
        inventedAbstract.substring(0, 40),
        'zelvorafine',
        'miracle for lung',
        '10.5555',
        storyId(1),
      ]) {
        expect(public, isNot(contains(secret.toLowerCase())));
      }
    },
  );
}
