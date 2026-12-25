import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import '../support/ai_answers.dart';
import '../support/fake_github.dart';
import '../support/fake_services.dart';
import '../support/news_room.dart';
import '../support/sample_stories.dart';
import '../support/study_records.dart';

void main() {
  late NewsRoom room;
  late FakeServices services;
  setUp(() {
    room = NewsRoom();
    services = room.services;
  });
  tearDown(() => room.close());

  Map<String, Object?> lastRun() => room.database
      .rows('SELECT * FROM pipeline_runs ORDER BY rowid DESC LIMIT 1')
      .single;

  String why(String page) =>
      room.database
              .rows(
                'SELECT drop_reason FROM seen_urls '
                "WHERE canonical_url LIKE '%/$page'",
              )
              .single['drop_reason']!
          as String;

  void addDays(int days) => room.now = room.now.add(Duration(days: days));

  /// The FDA's answer in triage. The invented text fits every other rule.
  Map<String, Object?> fdaTriage() =>
      triageJson(stage: 'regulatory_decision', jurisdiction: 'us');

  test('a good study is in the edition a few minutes later', () async {
    room.listStudy(1);
    expect(await room.run(), RunStatus.succeeded);
    expect(services.aiCalls, ['triage', 'draft', 'quotes', 'editorial']);

    final edition = await room.liveEdition();
    expect(edition!.editionDate, CalendarDate.parse('2027-01-15'));
    expect(edition.publishedAt, room.now);
    expect(edition.retractedIds, isEmpty);
    expect(edition.stories.single.id, storyId(1));
    expect(room.standing(), {'study-1': 'published'});
    expect(room.alerts(), isEmpty);

    final run = lastRun();
    expect(run['job_type'], 'daily');
    expect(run['status'], 'succeeded');
    expect(run['gemini_micro_usd'], greaterThan(0));
    expect(run['workers_ai_neurons'], greaterThan(0));
    expect(jsonDecode(run['counts_json']! as String), {
      'purged': 0,
      'listed': 1,
      'new_studies': 1,
      'dropped': 0,
      'checked': 1,
      'sorted': 1,
      'drafted': 1,
      'approved': 1,
      'published': 1,
    });
  });

  group('a slow day', () {
    test('leaves the live edition as it is', () async {
      room.listStudy(1);
      await room.run();
      final before = services.liveEdition;
      services.requests.clear();

      addDays(1);
      room.listStudy(2);
      services.onTriage = (_) => triageJson(isPatientNews: false);
      expect(await room.run(), RunStatus.succeeded);
      expect(services.liveEdition, same(before));
      expect(
        services.requests.where((it) => it.url.path.contains('/workers/')),
        isEmpty,
      );
      expect(room.standing(), {'study-1': 'published', 'study-2': 'not_news'});
      expect(room.alerts(), isEmpty);
    });

    test('still delivers a retraction that did not get out', () async {
      room.listStudy(1);
      await room.run();
      await room.stores.stories.retract(
        (await room.stores.stories.byId(storyId(1)))!,
        RetractionStatus.retracted,
        note: 'The journal retracted the paper.',
        now: room.now,
      );
      addDays(1);
      expect(await room.run(), RunStatus.succeeded);
      final live = (await room.liveEdition())!;
      expect(live.stories, isEmpty);
      expect(live.retractedIds, [storyId(1)]);
      expect(live.editionDate, CalendarDate.parse('2027-01-15'));
      expect('${room.log}', contains('brought up to date'));
    });

    test('is a healthy run even when nothing is listed', () async {
      expect(await room.run(), RunStatus.succeeded);
      expect(services.aiCalls, isEmpty);
      expect(services.liveEdition, isNull);
    });

    test('queries editions only once per cycle', () async {
      room.listStudy(1);
      await room.run();
      addDays(1);
      room.database.statements.clear();

      expect(await room.run(), RunStatus.succeeded);
      final editionReads = room.database.statements.where(
        (sql) => sql.startsWith(
          'SELECT payload_sha256, envelope_json FROM editions',
        ),
      );
      expect(editionReads, hasLength(1));
    });

    test('queries editions once when no edition exists yet', () async {
      room.database.statements.clear();
      expect(await room.run(), RunStatus.succeeded);
      final editionReads = room.database.statements.where(
        (sql) => sql.startsWith(
          'SELECT payload_sha256, envelope_json FROM editions',
        ),
      );
      expect(editionReads, hasLength(1));
    });
  });

  group('deferred source_text loading in daily run', () {
    test(
      'skips source_text lookup when all pending studies are stale',
      () async {
        room.listFdaNotice(1);
        await room.run(hasModels: false);
        room.sources.listings.clear();
        addDays(26);
        room.database.statements.clear();

        expect(await room.run(), RunStatus.succeeded);
        expect(
          room.database.statements.where(
            (sql) => sql.startsWith('SELECT * FROM studies'),
          ),
          isEmpty,
        );
        expect(
          room.database.statements.where(
            (sql) =>
                sql.startsWith('SELECT cluster_key, source_text FROM studies'),
          ),
          isEmpty,
        );
      },
    );

    test('skips source_text lookup when triage cap is exhausted', () async {
      room.listStudy(1);
      await room.run(hasModels: false);
      room.sources.listings.clear();
      for (var i = 0; i < 40; i++) {
        room.database.execute(
          'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
          'stage, model_id, thinking_level, store_flag, input_tokens, '
          'output_tokens, thought_tokens, billable_output_tokens, '
          'cost_micro_usd, status, created_at) '
          "VALUES ('2027-01', '2027-01-15', 'x', 'google_gemini', 'triage', "
          "'x', 'low', 0, 0, 0, 0, 0, 1, 'completed', 'x')",
        );
      }
      room.database.statements.clear();

      expect(await room.run(), RunStatus.succeeded);
      expect(services.aiCalls, isEmpty);
      expect(
        room.database.statements.where(
          (sql) =>
              sql.startsWith('SELECT cluster_key, source_text FROM studies'),
        ),
        isEmpty,
      );
    });

    test(
      'hydrates source_text only for selected fresh studies in sorted order',
      () async {
        room
          ..listStudy(1, publishedOn: '2027-01-08')
          ..listStudy(2, publishedOn: '2027-01-12')
          ..listFdaNotice(3);
        await room.run(hasModels: false);
        room.sources.listings.clear();
        room.database.statements.clear();

        expect(await room.run(), RunStatus.succeeded);
        expect(
          room.database.statements.where(
            (sql) => sql.startsWith('SELECT * FROM studies'),
          ),
          isEmpty,
        );
        expect(
          room.database.statements.where(
            (sql) =>
                sql.startsWith('SELECT cluster_key, source_text FROM studies'),
          ),
          hasLength(1),
        );
        expect(
          [
            for (final input in services.aiInputs['triage']!)
              RegExp(r'<title>(\w+ \d+)').firstMatch(input)![1]!,
          ],
          ['Notice 3', 'Study 2', 'Study 1'],
        );
      },
    );
  });

  test('a rehearsal goes through every gate and publishes nothing', () async {
    room.listStudy(1);
    expect(await room.run(isLive: false), RunStatus.succeeded);
    expect(room.standing(), {'study-1': 'approved'});
    expect(services.liveEdition, isNull);
    expect(await room.stores.stories.rehearsed(), hasLength(1));

    addDays(1);
    room.listStudy(2);
    await room.run();
    expect((await room.liveEdition())!.stories.map((it) => it.id), [
      storyId(2),
    ], reason: 'a rehearsed story never goes live');
  });

  test('a run that only reads asks no model', () async {
    room.listStudy(1);
    expect(await room.run(hasModels: false), RunStatus.succeeded);
    expect(services.aiCalls, isEmpty);
    expect(room.standing(), {'study-1': 'pending'});
  });

  group('integrity', () {
    test('a retracted paper is never sorted', () async {
      room
        ..listStudy(1)
        ..notices['10.5555/example.1'] = ['retraction'];
      await room.run();
      expect(services.aiCalls, isEmpty);
      expect(room.standing(), {'study-1': 'quarantined'});
      expect(why('study-1'), 'quarantined: integrityRetractedOrTerminated');
      expect(room.database.rows('SELECT integrity_status FROM studies'), [
        {'integrity_status': 'retracted'},
      ]);
      expect(room.alerts(), isEmpty);
    });

    test('a paper that nobody could check waits', () async {
      room
        ..listStudy(1)
        ..unreachable.add('10.5555/example.1');
      await room.run();
      expect(services.aiCalls, isEmpty);
      expect(room.standing(), {'study-1': 'pending'});

      room.unreachable.clear();
      addDays(1);
      await room.run();
      expect(room.standing(), {'study-1': 'published'});
    });

    test('an FDA notice about a retracted paper is reported', () async {
      room
        ..listFdaNotice(1, doi: '10.5555/example.1')
        ..notices['10.5555/example.1'] = ['withdrawal'];
      await room.run();
      expect(room.alerts(), [
        'FDA notice held back: https://two.example.org/notice-1',
      ]);
      expect(
        services.gitHub.issues.single['body'],
        contains('integrityRetractedOrTerminated'),
      );
    });

    test(
      'batches Gate 2 checks with select projection and preserves study order',
      () async {
        for (var number = 1; number <= 8; number++) {
          final day = (15 - number).toString().padLeft(2, '0');
          room.listStudy(number, publishedOn: '2027-01-$day');
        }
        room.notices['10.5555/example.3'] = ['retraction'];
        room.notices['10.5555/example.7'] = ['withdrawal'];
        room.registryRequests.clear();

        expect(await room.run(), RunStatus.succeeded);
        expect(room.registryRequests, hasLength(1));
        final batchUrl = room.registryRequests.single;
        expect(batchUrl.host, 'api.crossref.org');
        expect(batchUrl.path, '/works');
        expect(batchUrl.queryParameters['select'], 'DOI,title,updated-by');
        expect(batchUrl.queryParameters['rows'], '8');
        expect(room.standing()['study-3'], 'quarantined');
        expect(room.standing()['study-7'], 'quarantined');
        expect(
          [
            for (final input in services.aiInputs['triage']!)
              RegExp(r'<title>(Study \d+)').firstMatch(input)![1]!,
          ],
          ['Study 1', 'Study 2', 'Study 4', 'Study 5', 'Study 6', 'Study 8'],
        );
      },
    );

    test(
      'deduplicates shared NCTs across candidate studies in Gate 2',
      () async {
        room
          ..listStudy(1, nct: 'NCT01234567')
          ..listFdaNotice(2, nct: 'NCT01234567');
        room.registryRequests.clear();

        expect(await room.run(), RunStatus.succeeded);
        final trialUrls = room.registryRequests
            .where((u) => u.host == 'clinicaltrials.gov')
            .toList();
        expect(trialUrls, hasLength(1));
        expect(trialUrls.single.queryParameters['filter.ids'], 'NCT01234567');
        expect(trialUrls.single.queryParameters['pageSize'], '1');
      },
    );

    test(
      'leaves candidate studies pending when a Crossref batch fails',
      () async {
        room
          ..listStudy(1)
          ..listStudy(2)
          ..crossrefDown = true;
        expect(await room.run(), RunStatus.succeeded);
        expect(services.aiCalls, isEmpty);
        expect(room.standing(), {'study-1': 'pending', 'study-2': 'pending'});
      },
    );
  });

  group('the order', () {
    List<String> asked(String call) => [
      for (final input in services.aiInputs[call] ?? const <String>[])
        RegExp(r'<title>(\w+ \d+)').firstMatch(input)![1]!,
    ];

    test('is the FDA first, then the newest', () async {
      room
        ..listStudy(1, publishedOn: '2027-01-08')
        ..listStudy(2, publishedOn: '2027-01-12')
        ..listFdaNotice(3);
      await room.run();
      expect(asked('triage'), ['Notice 3', 'Study 2', 'Study 1']);
    });

    test('holds the first places for the FDA and supportive care', () async {
      for (var number = 1; number <= 4; number++) {
        room.listStudy(number);
      }
      room.listFdaNotice(5);
      services.onTriage = (input) => input.contains('Notice')
          ? fdaTriage()
          : triageJson(
              isSupportiveCare: input.contains('Study 4'),
              tag: 'Lung',
            );
      await room.run();
      expect(asked('draft').take(2), ['Notice 5', 'Study 4']);
    });
  });

  group('an answer that nobody can use', () {
    test('gets one more try on another day', () async {
      room.listStudy(1);
      services.onTriage = (_) => {'no': 'sense'};
      await room.run();
      expect(room.standing(), {'study-1': 'pending'});

      services.onTriage = (_) => triageJson();
      addDays(1);
      await room.run();
      expect(room.standing(), {'study-1': 'published'});
    });

    test('ends the wait the second time', () async {
      room.listFdaNotice(1);
      services.onTriage = (_) => {'no': 'sense'};
      await room.run();
      expect(room.alerts(), isEmpty);
      addDays(1);
      await room.run();
      expect(room.standing(), {'notice-1': 'quarantined'});
      expect(why('notice-1'), 'quarantined: no_usable_answer');
      expect(room.alerts(), [
        'FDA notice held back: https://two.example.org/notice-1',
      ]);
      expect(
        services.gitHub.issues.single['body'],
        contains('no usable answer'),
      );
    });

    test('comes after every other study', () async {
      room.listStudy(1, publishedOn: '2027-01-12');
      services.onTriage = (_) => {'no': 'sense'};
      await room.run();
      services
        ..onTriage = ((_) => triageJson())
        ..aiInputs.clear();
      room.listStudy(2, publishedOn: '2027-01-08');
      addDays(1);
      await room.run();
      expect(services.aiInputs['triage']!.map((it) => it.contains('Study 1')), [
        false,
        true,
      ]);
    });
  });

  test('a study that waited too long is no longer news', () async {
    room.listFdaNotice(1);
    await room.run(hasModels: false);
    room.sources.listings.clear();
    services.onTriage = (_) => fdaTriage();

    addDays(26);
    expect(await room.run(), RunStatus.succeeded);
    expect(room.standing(), {'notice-1': 'rejected'});
    expect(why('notice-1'), 'rejected: freshnessStale');
    expect(services.aiCalls, isEmpty);
    expect(await room.liveEdition(), isNull);
  });

  group('two papers about one trial', () {
    const nct = 'NCT01234567';

    test('make one story, and the other paper is a repeat', () async {
      room
        ..listStudy(1, nct: nct)
        ..listStudy(3, nct: 'NCT07654321');
      room.unreachable.add('10.5555/example.1');
      await room.run();
      expect(room.standing(), {'study-1': 'pending', 'study-3': 'published'});

      // The first paper is still waiting when the second one comes in.
      addDays(1);
      room
        ..unreachable.clear()
        ..listStudy(2, nct: nct);
      await room.run();
      expect(
        room.standing().values,
        unorderedEquals(['published', 'pending', 'published']),
      );

      addDays(1);
      await room.run();
      expect(
        room.standing().values,
        unorderedEquals(['published', 'rejected', 'published']),
      );
      expect(services.aiCalls.where((it) => it == 'draft'), hasLength(2));
    });

    test('leave the second its chance when the first is no news', () async {
      room.listStudy(1, nct: nct);
      services.onTriage = (_) => triageJson(isPatientNews: false);
      await room.run();

      services.onTriage = (_) => triageJson();
      addDays(1);
      room.listStudy(2, nct: nct);
      await room.run();
      expect(room.standing(), {'study-1': 'not_news', 'study-2': 'published'});
    });

    test('leave the second its chance when the first card fails', () async {
      room.listStudy(1, nct: nct);
      room.unreachable.add('10.5555/example.1');
      await room.run();
      addDays(1);
      room
        ..unreachable.clear()
        ..listStudy(2, nct: nct);
      services.onEditorial = (_) => {
        ...verdictJson(),
        'no_medical_advice': false,
      };
      await room.run();
      expect(
        room.standing().values,
        unorderedEquals(['quarantined', 'pending']),
      );

      services.onEditorial = (_) => verdictJson();
      addDays(1);
      await room.run();
      expect(
        room.standing().values,
        unorderedEquals(['quarantined', 'published']),
      );
    });

    test('do not hold back the decision of a regulator', () async {
      room.listStudy(1, nct: nct);
      await room.run();
      addDays(1);
      room.listFdaNotice(2, nct: nct);
      services.onTriage = (_) => fdaTriage();
      await room.run();
      expect(room.standing(), {
        'study-1': 'published',
        'notice-2': 'published',
      });
    });
  });

  test('an outage changes nothing about a study', () async {
    room.listStudy(1);
    services.onTriage = (_) => http.Response('', 503);
    for (var i = 0; i < 3; i++) {
      await room.run();
      expect(room.standing(), {'study-1': 'pending'});
      addDays(1);
    }
  });

  test('two failures in a row stop a stage and raise an alert', () async {
    for (var number = 1; number <= 20; number++) {
      room.listStudy(number);
    }
    services.onTriage = (_) => http.Response('', 503);
    expect(await room.run(), RunStatus.succeeded);
    // One failure is allowed, and four calls can be on their way by then.
    expect(services.aiCalls.length, lessThanOrEqualTo(5));
    expect(room.alerts(), ['Gemini failed twice in a row']);
    expect('${room.log}', contains('Gemini refused the request (HTTP 503).'));
  });

  group('a spending stop', () {
    void spent(int microUsd, {String day = '2027-01-15'}) =>
        room.database.execute(
          'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
          'stage, model_id, thinking_level, store_flag, input_tokens, '
          'output_tokens, thought_tokens, billable_output_tokens, '
          'cost_micro_usd, status, created_at) '
          "VALUES (substr(?, 1, 7), ?, 'x', 'google_gemini', 'smoke', 'x', "
          "'low', 0, 0, 0, 0, 0, ?, 'completed', 'x')",
          [day, day, microUsd],
        );

    test('for the month ends the calls and tells the owner', () async {
      spent(14999000, day: '2027-01-03');
      room.listStudy(1);
      expect(await room.run(), RunStatus.stoppedBudget);
      expect(services.aiCalls, isEmpty);
      expect(room.standing(), {'study-1': 'pending'});
      expect(lastRun()['status'], 'stopped_budget');
      expect(room.alerts(), [
        r'Gemini spending passed $12.00 in 2027-01',
        'Gemini calls are stopped for 2027-01',
      ]);
    });

    test('for the day only leaves a line in the log', () async {
      spent(749000);
      room.listStudy(1);
      expect(await room.run(), RunStatus.stoppedBudget);
      expect(services.aiCalls, isEmpty);
      expect(room.alerts(), isEmpty);
      expect('${room.log}', contains('::warning::'));
      expect('${room.log}', contains('over_daily_cap'));
    });

    test('still publishes what passed every gate before', () async {
      room
        ..listStudy(1)
        ..listStudy(2);
      services.onDraft = (input) {
        if (!input.contains('Study 2')) return draftJson();
        // The repair finds the day's money gone.
        spent(749000);
        return {...draftJson(), 'headline': 'A miracle for lung cancer.'};
      };
      expect(await room.run(), RunStatus.stoppedBudget);
      expect(room.standing(), {'study-1': 'published', 'study-2': 'pending'});
      expect((await room.liveEdition())!.stories, hasLength(1));
    });

    test('for one call sets that study aside and goes on', () async {
      room
        ..listStudy(1, text: '$inventedAbstract ${'Longer text. ' * 20000}')
        ..listStudy(2);
      expect(await room.run(), RunStatus.succeeded);
      expect(room.standing(), {
        'study-1': 'quarantined',
        'study-2': 'published',
      });
      expect(why('study-1'), 'quarantined: over_per_call_cap');
    });

    test('is not needed to warn at the warning line', () async {
      spent(12000000, day: '2027-01-03');
      room.listStudy(1);
      expect(await room.run(), RunStatus.succeeded);
      expect(room.alerts(), [r'Gemini spending passed $12.00 in 2027-01']);
    });
  });

  test('the soft stop of Workers AI ends the audits', () async {
    room.database.execute(
      'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
      'input_tokens, output_tokens, neurons_used, created_at) '
      "VALUES ('2027-01-15', 'x', 'x', 'x', 0, 0, 7950, 'x')",
    );
    room.listStudy(1);
    expect(await room.run(), RunStatus.succeeded);
    expect(room.standing(), {'study-1': 'pending'});
    expect(room.alerts(), ['Workers AI reached the daily soft stop']);
  });

  test('writes no card that could not be audited today', () async {
    for (var number = 1; number <= 10; number++) {
      room.listStudy(number);
    }
    expect(await room.run(), RunStatus.succeeded);
    expect(services.aiCalls.where((it) => it == 'draft'), hasLength(8));
    expect(services.aiCalls.where((it) => it == 'quotes'), hasLength(8));
    final standing = room.standing().values;
    expect(standing.where((it) => it == 'published'), hasLength(6));
    expect(standing.where((it) => it == 'approved'), hasLength(2));
    expect(standing.where((it) => it == 'pending'), hasLength(2));
  });

  test('a card that fails early leaves its audit to the next', () async {
    for (var number = 1; number <= 9; number++) {
      room.listStudy(number);
    }
    services
      ..onDraft = ((input) => input.contains('Study 5 ')
          ? {...draftJson(), 'headline': 'A miracle for lung cancer.'}
          : draftJson())
      ..onRepair = (_) => {
        ...draftJson(),
        'headline': 'A miracle for lung cancer.',
      };
    await room.run();
    expect(services.aiCalls.where((it) => it == 'draft'), hasLength(9));
    expect(services.aiCalls.where((it) => it == 'quotes'), hasLength(8));
    expect(why('study-5'), contains('hypeMiracle'));
  });

  test('starts nothing new when the time is nearly up', () async {
    room
      ..listStudy(1)
      ..elapsed = const Duration(minutes: 9);
    expect(await room.run(), RunStatus.succeeded);
    expect(services.aiCalls, isEmpty);
    expect(room.standing(), {'study-1': 'pending'});
    expect('${room.log}', contains('time for this run is up'));
  });

  test('an FDA notice that fails a rule twice is reported', () async {
    room.listFdaNotice(1);
    services
      ..onTriage = ((_) => fdaTriage())
      ..onDraft = ((_) => {
        ...draftJson(),
        'headline': 'A miracle drug for lung cancer.',
      })
      ..onRepair = (_) => {
        ...draftJson(),
        'headline': 'A miracle drug for lung cancer.',
      };
    await room.run();
    expect(room.standing(), {'notice-1': 'rejected'});
    expect(services.gitHub.issues.single['labels'], ['tier1-quarantine']);
    expect(
      services.gitHub.issues.single['body'],
      allOf(
        contains('https://two.example.org/notice-1'),
        contains('hypeMiracle'),
      ),
    );
  });

  test('an FDA notice that is not news is not reported', () async {
    room.listFdaNotice(1);
    services.onTriage = (_) => triageJson(isPatientNews: false);
    await room.run();
    expect(room.alerts(), isEmpty);
  });

  test('an FDA notice that a model took for a trial is reported', () async {
    room.listFdaNotice(1);
    services.onTriage = (_) => triageJson();
    await room.run();
    expect(why('notice-1'), 'rejected: stage_not_confirmed');
    expect(room.alerts(), hasLength(1));
  });

  group('a story that waited overnight', () {
    /// Leaves story 7 and 8 waiting: only six fit in one edition.
    Future<Set<String>> fillTheFirstDay() async {
      for (var number = 1; number <= 8; number++) {
        room.listStudy(number);
      }
      await room.run();
      final waiting = await room.stores.stories.waiting();
      expect(waiting, hasLength(2));
      addDays(1);
      return {
        for (final it in waiting) it.story.primarySource.identifiers.doi!,
      };
    }

    test('goes into the next edition', () async {
      await fillTheFirstDay();
      await room.run();
      expect((await room.liveEdition())!.stories, hasLength(2));
      expect(services.aiCalls.where((it) => it == 'draft'), hasLength(8));
    });

    test('is dropped when its paper was retracted', () async {
      final [first, second] = [...await fillTheFirstDay()];
      room.notices[first] = ['retraction'];
      await room.run();
      final live = (await room.liveEdition())!.stories.single;
      expect(live.primarySource.identifiers.doi, second);
      expect(await room.stores.stories.waiting(), isEmpty);
    });

    test('waits longer when nobody could check it', () async {
      final [first, _] = [...await fillTheFirstDay()];
      room.unreachable.add(first);
      await room.run();
      expect((await room.liveEdition())!.stories, hasLength(1));
      final [left] = await room.stores.stories.waiting();
      expect(left.story.primarySource.identifiers.doi, first);
    });

    test('is dropped when it is no longer news', () async {
      await fillTheFirstDay();
      final before = services.liveEdition;
      addDays(30);
      await room.run();
      expect(services.liveEdition, same(before));
      expect(await room.stores.stories.waiting(), isEmpty);
    });

    test(
      're-checks overnight waiting stories in a batch and preserves order',
      () async {
        // Accumulate 6 overnight waiting stories (8 approved per day, 6 fit in
        // each edition) so _publishNew checks them in one batch.
        var nextStudy = 1;
        for (var day = 0; day < 3; day++) {
          for (var i = 0; i < 8; i++) {
            room.listStudy(nextStudy++);
          }
          await room.run();
          addDays(1);
        }
        final waiting = await room.stores.stories.waiting();
        expect(waiting, hasLength(6));

        final droppedDois = {
          waiting[1].story.primarySource.identifiers.doi!,
          waiting[4].story.primarySource.identifiers.doi!,
        };
        for (final doi in droppedDois) {
          room.notices[doi] = ['retraction'];
        }
        room.registryRequests.clear();

        expect(await room.run(), RunStatus.succeeded);
        expect(room.registryRequests, hasLength(1));
        expect(room.registryRequests.single.path, '/works');
        expect(room.registryRequests.single.queryParameters['rows'], '6');
        final expectedOrder = [
          for (final it in waiting)
            if (!droppedDois.contains(it.story.primarySource.identifiers.doi))
              it.story.id,
        ];
        final live = (await room.liveEdition())!;
        expect(live.stories.map((it) => it.id), expectedOrder);
      },
    );
  });

  test('a second run on the same day adds to the edition', () async {
    room.listStudy(1);
    await room.run();
    final first = (await room.liveEdition())!;

    room
      ..now = room.now.subtract(const Duration(seconds: 5))
      ..listStudy(2);
    await room.run();
    final second = (await room.liveEdition())!;
    expect(second.stories.map((it) => it.id), [storyId(1), storyId(2)]);
    expect(second.editionDate, first.editionDate);
    expect(
      second.publishedAt,
      first.publishedAt.add(const Duration(seconds: 1)),
      reason: 'an app takes only a newer file',
    );
  });

  test('a second run on the same day keeps a correction', () async {
    room.listStudy(1);
    await room.run();
    await room.stores.stories.correct(
      (await room.stores.stories.byId(storyId(1)))!,
      note: 'The trial had 400 people.',
      now: room.now,
    );
    room.listStudy(2);
    await room.run();
    expect(
      [
        for (final story in (await room.liveEdition())!.stories)
          story.correctionNote,
      ],
      ['The trial had 400 people.', null],
    );
  });

  test(
    'an open edition reuses revised retractions without a second query',
    () async {
      room
        ..listStudy(1)
        ..listStudy(2);
      await room.run();
      await room.stores.stories.retract(
        (await room.stores.stories.byId(storyId(1)))!,
        RetractionStatus.retracted,
        note: 'The journal retracted the paper.',
        now: room.now,
      );

      room.listStudy(3);
      room.database.statements.clear();
      expect(await room.run(), RunStatus.succeeded);

      final retractedQueries = room.database.statements.where(
        (sql) => sql.startsWith('SELECT p.story_id FROM published_stories p'),
      );
      expect(retractedQueries, hasLength(1));

      final live = (await room.liveEdition())!;
      expect(live.stories.map((it) => it.id), [storyId(2), storyId(3)]);
      expect(live.retractedIds, [storyId(1)]);
    },
  );

  test('a new day edition still queries retractedIds when not open', () async {
    room.listStudy(1);
    await room.run();
    await room.stores.stories.retract(
      (await room.stores.stories.byId(storyId(1)))!,
      RetractionStatus.retracted,
      note: 'The journal retracted the paper.',
      now: room.now,
    );

    addDays(1);
    room.listStudy(2);
    room.database.statements.clear();
    expect(await room.run(), RunStatus.succeeded);

    final retractedQueries = room.database.statements.where(
      (sql) => sql.startsWith('SELECT p.story_id FROM published_stories p'),
    );
    expect(retractedQueries, hasLength(1));

    final live = (await room.liveEdition())!;
    expect(live.stories.map((it) => it.id), [storyId(2)]);
    expect(live.retractedIds, [storyId(1)]);
  });

  test('a full edition on the same day stays as it is', () async {
    services.onTriage = (_) => triageJson(isSupportiveCare: false);
    for (var number = 1; number <= 6; number++) {
      room.listStudy(number);
    }
    await room.run();
    final before = services.liveEdition;
    services.onTriage = (_) => triageJson();
    room.listStudy(7);
    expect(await room.run(), RunStatus.succeeded);
    expect(services.liveEdition, same(before));
  });

  group('a run that breaks', () {
    test('is on record, and the second one in a row is reported', () async {
      room.listStudy(1);
      services.refusesUploads = true;
      await expectLater(room.run(), throwsA(isA<DeployException>()));
      expect(lastRun()['status'], 'failed');
      expect(lastRun()['error_summary'], 'DeployException');
      expect(room.alerts(), isEmpty);

      await expectLater(room.run(), throwsA(isA<DeployException>()));
      expect(room.alerts(), ['The daily run failed twice in a row']);

      services.refusesUploads = false;
      expect(await room.run(), RunStatus.succeeded);
      expect(
        (await room.liveEdition())!.stories,
        hasLength(1),
        reason: 'the story goes out with the next run that can',
      );
    });

    test('keeps its stories for the edition of the next day', () async {
      room.listStudy(1);
      services.refusesUploads = true;
      await expectLater(room.run(), throwsA(isA<DeployException>()));

      services.refusesUploads = false;
      addDays(1);
      room.listStudy(2);
      expect(await room.run(), RunStatus.succeeded);
      final live = (await room.liveEdition())!;
      expect(live.editionDate, CalendarDate.parse('2027-01-16'));
      expect(live.stories.map((it) => it.id), [storyId(1), storyId(2)]);
    });

    test('asks no model when the database is down', () async {
      room.listStudy(1);
      room.database.isDown = true;
      await expectLater(room.run(), throwsA(isA<CloudflareException>()));
      expect(services.aiCalls, isEmpty);
    });

    test('says when readers did not get the new edition', () async {
      room.listStudy(1);
      services.staleReads = 10;
      await expectLater(room.run(), throwsA(isA<ReadBackException>()));
      expect(room.alerts(), ['The live edition could not be confirmed']);

      addDays(1);
      room.listStudy(2);
      await room.run();
      expect((await room.liveEdition())!.stories.map((it) => it.id), [
        storyId(2),
      ], reason: 'readers did get the first story, only a little later');
    });

    test('because no source answered', () async {
      room.sources.listings['journal'] = const PageFetchException('No.');
      room.sources.listings['fda'] = const PageFetchException('No.');
      await expectLater(room.run(), throwsA(isA<NoSourceException>()));
      expect(lastRun()['status'], 'failed');
    });
  });

  test('deletes journal text even on a day that fails later', () async {
    room.database.execute(
      'INSERT INTO studies (cluster_key, primary_source_id, authority, '
      'license_tier, primary_url, title, published_on, source_text, '
      'registry_metadata_json, source_fetched_at, integrity_status, '
      'pipeline_status, decision_at) '
      "VALUES ('doi:x', 'journal', 'x', 'abstract_only', 'https://x.example', "
      "'x', '2026-12-01', 'Old words.', '{}', '2026-12-20T08:00:00Z', "
      "'clear', 'rejected', '2026-12-21T08:00:00Z')",
    );
    room.sources.listings['journal'] = const PageFetchException('No.');
    room.sources.listings['fda'] = const PageFetchException('No.');
    await expectLater(room.run(), throwsA(isA<NoSourceException>()));
    expect(room.database.rows('SELECT source_text FROM studies'), [
      {'source_text': null},
    ]);
  });

  test('a source that keeps failing gets a line in the log', () async {
    room.sources.listings['journal'] = const PageFetchException('No.');
    for (var i = 0; i < 3; i++) {
      expect('${room.log}', isNot(contains('::warning::')));
      await room.run();
      addDays(1);
    }
    expect('${room.log}', contains('::warning::'));
    expect('${room.log}', contains('journal'));
  });

  test('the public log holds counts and nothing from a study', () async {
    room
      ..listStudy(1)
      ..listStudy(2)
      ..listFdaNotice(3);
    services
      ..onTriage = ((input) =>
          input.contains('Notice') ? fdaTriage() : triageJson())
      ..onEditorial = ((input) => input.contains('Study 2')
          ? {...verdictJson(), 'no_medical_advice': false}
          : verdictJson());
    await room.run();
    final log = '${room.log}';
    expect(log, contains('3 new'));
    expect(log, contains('auditorConsensusFailed'));
    for (final secret in [
      'zelvorafine',
      'example.org',
      '10.5555',
      inventedAbstract.substring(0, 30),
      testGeminiKey,
      testGitHubToken,
      storyId(1),
    ]) {
      expect(log.toLowerCase(), isNot(contains(secret.toLowerCase())));
    }
  });

  group('batched database writes', () {
    Future<int> runStaleRejection(int count) async {
      final local = NewsRoom();
      addTearDown(local.close);
      for (var i = 1; i <= count; i++) {
        local.listFdaNotice(i);
      }
      await local.run(hasModels: false);
      local.sources.listings.clear();
      final pending = await local.stores.studies.pending();
      local.now = local.now.add(const Duration(days: 26));
      local.database.requests = 0;

      expect(await local.run(), RunStatus.succeeded);
      expect(local.alerts(), [
        for (final s in pending) 'FDA notice held back: ${s.source.url}',
      ], reason: 'Tier 1 alerts stay in original study order');
      return local.database.requests;
    }

    test(
      'rejecting multiple stale studies uses constant D1 requests',
      () async {
        final one = await runStaleRejection(1);
        final five = await runStaleRejection(5);
        expect(five, one);
      },
    );

    Future<int> runIntegrityQuarantine(int count) async {
      final local = NewsRoom();
      addTearDown(local.close);
      for (var i = 1; i <= count; i++) {
        local
          ..listFdaNotice(i, doi: '10.5555/fda.$i')
          ..notices['10.5555/fda.$i'] = ['retraction'];
      }
      await local.run(hasModels: false);
      local.sources.listings.clear();
      final pending = await local.stores.studies.pending();
      local.database.requests = 0;

      expect(await local.run(), RunStatus.succeeded);
      expect(local.alerts(), [
        for (final s in pending) 'FDA notice held back: ${s.source.url}',
      ], reason: 'Tier 1 alerts stay in original study order');
      return local.database.requests;
    }

    test(
      'checking integrity for multiple studies uses constant D1 requests',
      () async {
        final one = await runIntegrityQuarantine(1);
        final five = await runIntegrityQuarantine(5);
        expect(five, one);
      },
    );

    Future<int> runDuplicateRejection(int duplicateCount) async {
      final local = NewsRoom();
      addTearDown(local.close);
      const nct = 'NCT09999999';
      local.listStudy(1, nct: nct);
      await local.run();
      local.sources.listings.clear();
      local.now = local.now.add(const Duration(days: 1));
      for (var i = 2; i < 2 + duplicateCount; i++) {
        local.listStudy(i, nct: nct);
      }
      await local.run(hasModels: false);
      local.sources.listings.clear();
      local.database.requests = 0;

      expect(await local.run(), RunStatus.succeeded);
      return local.database.requests;
    }

    test(
      'rejecting multiple duplicate trials uses constant D1 requests',
      () async {
        final one = await runDuplicateRejection(1);
        final five = await runDuplicateRejection(5);
        expect(five, one);
      },
    );

    test('a failing integrity batch rolls back and raises no alerts', () async {
      room
        ..listFdaNotice(1, doi: '10.5555/fda.1')
        ..listFdaNotice(2, doi: '10.5555/fda.2')
        ..notices['10.5555/fda.1'] = ['retraction']
        ..notices['10.5555/fda.2'] = ['withdrawal'];
      await room.run(hasModels: false);
      room.sources.listings.clear();
      room.database.execute(
        'CREATE TRIGGER fail_second_fda BEFORE UPDATE ON seen_urls '
        "WHEN NEW.canonical_url = 'https://two.example.org/notice-2' "
        "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
      );

      await expectLater(room.run(), throwsA(isA<CloudflareException>()));
      expect(room.alerts(), isEmpty);
      expect(room.standing(), {'notice-1': 'pending', 'notice-2': 'pending'});
      expect(
        room.database.rows(
          'SELECT DISTINCT integrity_status AS it FROM studies',
        ),
        [
          {'it': 'unavailable'},
        ],
      );
    });
  });

  group('Gate 7 publish reuse, age-first readiness, and batched turn-downs', () {
    int reviseQueries(NewsRoom local) => local.database.statements
        .where(
          (sql) => sql.startsWith('SELECT p.story_id FROM published_stories p'),
        )
        .length;

    int liveGets(NewsRoom local) => local.services.requests
        .where((it) => it.url.host == 'readchairside.com')
        .length;

    int turnDownUpdates(NewsRoom local) => local.database.statements
        .where(
          (sql) =>
              sql.startsWith('UPDATE studies SET pipeline_status = ') &&
              sql.contains('integrity_status = '),
        )
        .length;

    test(
      'same-day no-new-story run calls revise and hasArrived once',
      () async {
        room.listStudy(1);
        await room.run();
        room.sources.listings.clear();
        room.database.statements.clear();
        services.requests.clear();

        expect(await room.run(), RunStatus.succeeded);
        expect(reviseQueries(room), 1);
        expect(liveGets(room), 1);
      },
    );

    test(
      'arrived prior-day no-new-story run calls revise and hasArrived once',
      () async {
        room.listStudy(1);
        await room.run();
        room.sources.listings.clear();
        addDays(1);
        room.database.statements.clear();
        services.requests.clear();

        expect(await room.run(), RunStatus.succeeded);
        expect(reviseQueries(room), 1);
        expect(liveGets(room), 1);
      },
    );

    test(
      'unarrived prior-day no-new-story run calls revise and hasArrived once',
      () async {
        room.listStudy(1);
        services.refusesUploads = true;
        await expectLater(room.run(), throwsA(isA<DeployException>()));
        room.sources.listings.clear();

        services.refusesUploads = false;
        addDays(1);
        room.database.statements.clear();
        services.requests.clear();

        expect(await room.run(), RunStatus.succeeded);
        expect(reviseQueries(room), 1);
        expect(
          liveGets(room),
          4,
          reason:
              'one hasArrived check (3 failed looks) before upload plus 1 '
              'post-upload readback GET',
        );
        expect('${room.log}', contains('brought up to date'));
      },
    );

    test('checks story age before querying registries and keeps unexpired '
        'unavailable stories waiting', () async {
      // Day 1: approve 8 studies with mixed ages; 6 publish, 2 wait overnight.
      // Study 7 is old (2026-12-20 -> expired after +15 days), study 8 is fresh.
      for (var number = 1; number <= 6; number++) {
        room.listStudy(number, publishedOn: '2027-01-14');
      }
      room
        ..listStudy(7, publishedOn: '2026-12-25')
        ..listStudy(8, publishedOn: '2027-01-14');
      await room.run();
      room.sources.listings.clear();

      final waiting = await room.stores.stories.waiting();
      expect(waiting, hasLength(2));
      final expiredStory = waiting.singleWhere(
        (it) =>
            it.story.primarySource.publishedOn ==
            CalendarDate.parse('2026-12-25'),
      );
      final freshStory = waiting.singleWhere(
        (it) =>
            it.story.primarySource.publishedOn ==
            CalendarDate.parse('2027-01-14'),
      );
      final expiredDoi = expiredStory.story.primarySource.identifiers.doi!;
      final freshDoi = freshStory.story.primarySource.identifiers.doi!;

      // Advance so 2026-12-25 exceeds maxAgeDays (expired), while 2027-01-14 is
      // still fresh. Mark freshStory unreachable to verify it stays waiting.
      addDays(15);
      room.unreachable.add(freshDoi);
      final queriedDois = <String>[];
      room.onRegistry = (url) async {
        final filter = url.queryParameters['filter'];
        if (filter != null && filter.isNotEmpty) {
          for (final part in filter.split(',')) {
            if (part.startsWith('doi:')) queriedDois.add(part.substring(4));
          }
        } else {
          queriedDois.add(url.pathSegments.skip(1).join('/'));
        }
      };

      expect(await room.run(), RunStatus.succeeded);
      expect(queriedDois, [
        freshDoi,
      ], reason: 'expired waiting story must never query Crossref');
      expect(queriedDois, isNot(contains(expiredDoi)));

      final stillWaiting = await room.stores.stories.waiting();
      expect(stillWaiting, hasLength(1));
      expect(stillWaiting.single.clusterKey, freshStory.clusterKey);

      final expiredRow = room.database.rows(
        'SELECT pipeline_status, integrity_status FROM studies '
        'WHERE cluster_key = ?',
        [expiredStory.clusterKey],
      ).single;
      expect(expiredRow, {
        'pipeline_status': 'rejected',
        'integrity_status': 'clear',
      });
    });

    Future<({int d1Requests, int registryCalls, int turnDownSqlCount})>
    runExpiredWaitingTurnDowns(int expiredCount) async {
      final local = NewsRoom();
      addTearDown(local.close);
      // Fill 6 slots per day so 2 waiting stories accumulate per day.
      final daysNeeded = (expiredCount + 1) ~/ 2;
      var nextStudy = 1;
      for (var day = 0; day < daysNeeded; day++) {
        for (var i = 0; i < 8; i++) {
          local.listStudy(nextStudy++, publishedOn: '2027-01-10');
        }
        await local.run();
        local.sources.listings.clear();
        local.now = local.now.add(const Duration(days: 1));
      }
      final waiting = await local.stores.stories.waiting();
      expect(waiting.length, greaterThanOrEqualTo(expiredCount));
      // Keep exactly expiredCount waiting stories by turning down any extra.
      if (waiting.length > expiredCount) {
        await local.stores.stories.turnDownMany([
          for (final extra in waiting.skip(expiredCount))
            StoryTurnDown(story: extra, integrity: IntegrityStatus.clear),
        ], now: local.now);
      }

      local.now = local.now.add(const Duration(days: 30));
      var registryCalls = 0;
      local.onRegistry = (_) async => registryCalls++;
      local.database.requests = 0;
      local.database.statements.clear();

      expect(await local.run(), RunStatus.succeeded);
      expect(await local.stores.stories.waiting(), isEmpty);
      return (
        d1Requests: local.database.requests,
        registryCalls: registryCalls,
        turnDownSqlCount: turnDownUpdates(local),
      );
    }

    test(
      'turning down multiple waiting stories uses constant D1 HTTP requests',
      () async {
        final one = await runExpiredWaitingTurnDowns(1);
        final four = await runExpiredWaitingTurnDowns(4);
        expect(one.registryCalls, 0);
        expect(four.registryCalls, 0);
        expect(one.turnDownSqlCount, 1);
        expect(four.turnDownSqlCount, 1);
        expect(four.d1Requests, one.d1Requests);
      },
    );

    test('benchmark: confirms reduction in revise calls, hasArrived polls, '
        'registry calls, and D1 turn-down writes', () async {
      // Part 1: Unarrived prior-day edition with 4 expired waiting stories.
      // Before optimization:
      //   - revise calls: 2 (once in _publishNew, once in refresh)
      //   - hasArrived pre-upload polls: 6 (3 looks in _publishNew + 3 in refresh)
      //   - registry calls for 4 expired waiting stories: 4
      //   - D1 HTTP write requests for 4 waiting turn-downs: 4
      var nextStudy = 1;
      for (var day = 0; day < 2; day++) {
        for (var i = 0; i < 8; i++) {
          room.listStudy(nextStudy++, publishedOn: '2027-01-10');
        }
        if (day == 1) {
          services.refusesUploads = true;
          await expectLater(room.run(), throwsA(isA<DeployException>()));
        } else {
          await room.run();
        }
        room.sources.listings.clear();
        addDays(1);
      }
      // 4 waiting stories (2 from day 1, 2 from day 2) + unarrived day-2 edition.
      final waitingBefore = await room.stores.stories.waiting();
      expect(waitingBefore, hasLength(4));

      services.refusesUploads = false;
      addDays(30);
      var registryCalls = 0;
      room.onRegistry = (_) async => registryCalls++;
      room.database.statements.clear();
      services.requests.clear();

      expect(await room.run(), RunStatus.succeeded);
      expect(await room.stores.stories.waiting(), isEmpty);

      const beforeReviseCalls = 2;
      const beforeHasArrivedPolls = 6;
      const beforeExpiredRegistryCalls = 4;
      const beforeTurnDownWrites = 4;

      final afterReviseCalls = reviseQueries(room);
      // Subtract 1 post-upload readback GET from total live GETs.
      final afterHasArrivedPolls = liveGets(room) - 1;
      final afterExpiredRegistryCalls = registryCalls;
      final afterTurnDownWrites = turnDownUpdates(room);

      expect(afterReviseCalls, 1);
      expect(afterReviseCalls, lessThan(beforeReviseCalls));

      expect(afterHasArrivedPolls, 3);
      expect(afterHasArrivedPolls, lessThan(beforeHasArrivedPolls));

      expect(afterExpiredRegistryCalls, 0);
      expect(afterExpiredRegistryCalls, lessThan(beforeExpiredRegistryCalls));

      expect(afterTurnDownWrites, 1);
      expect(afterTurnDownWrites, lessThan(beforeTurnDownWrites));
    });
  });
}
