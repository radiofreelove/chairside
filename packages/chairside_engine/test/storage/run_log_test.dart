import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';

void main() {
  late FakeD1 database;
  late RunLog log;
  setUp(() {
    database = FakeD1();
    log = RunLog(database.client());
  });
  tearDown(() => database.close());

  final start = DateTime.utc(2027, 1, 15, 8, 17);

  Future<void> run(
    String id,
    RunStatus status, {
    JobType job = JobType.daily,
    int minutes = 0,
  }) async {
    final at = start.add(Duration(minutes: minutes));
    await log.start(id, job, now: at);
    await log.finish(id, status, now: at, counts: const {});
  }

  test('the committed schema can be applied again and again', () async {
    final empty = FakeD1(schema: false);
    addTearDown(empty.close);
    final client = empty.client();
    await applySchemas(client, [committedSchema()]);
    await applySchemas(client, [committedSchema()]);
    expect(
      [
        for (final row in empty.rows(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        ))
          row['name'],
      ],
      [
        'ai_spend_ledger',
        'editions',
        'neuron_ledger',
        'pipeline_runs',
        'published_stories',
        'seen_urls',
        'source_health',
        'studies',
      ],
    );
    expect(
      [
        for (final row in empty.rows(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        ))
          row['name'],
      ],
      containsAll([
        'idx_pipeline_runs_job_started',
        'idx_pipeline_runs_job_status_finished',
        'idx_pipeline_runs_started_at',
        'idx_studies_doi_lower',
        'idx_studies_nct_decision',
        'idx_studies_pending_order',
        'idx_studies_pmid',
        'idx_studies_unpurged_due',
      ]),
    );
  });

  test('records a run from start to finish', () async {
    await log.start('run-1', JobType.daily, now: start);
    expect(database.rows('SELECT * FROM pipeline_runs').single, {
      'run_id': 'run-1',
      'job_type': 'daily',
      'started_at': '2027-01-15T08:17:00Z',
      'finished_at': null,
      'status': 'running',
      'counts_json': '{}',
      'gemini_micro_usd': 0,
      'workers_ai_neurons': 0,
      'error_summary': null,
    });
    await log.finish(
      'run-1',
      RunStatus.stoppedBudget,
      now: start.add(const Duration(minutes: 3)),
      counts: const {'accepted': 4},
      geminiMicroUsd: 1200,
      neurons: 30,
      problem: 'The month is over its cap.',
    );
    expect(database.rows('SELECT * FROM pipeline_runs').single, {
      'run_id': 'run-1',
      'job_type': 'daily',
      'started_at': '2027-01-15T08:17:00Z',
      'finished_at': '2027-01-15T08:20:00Z',
      'status': 'stopped_budget',
      'counts_json': '{"accepted":4}',
      'gemini_micro_usd': 1200,
      'workers_ai_neurons': 30,
      'error_summary': 'The month is over its cap.',
    });
  });

  group('failures in a row', () {
    test('count back from the newest run of the same kind', () async {
      await run('a', RunStatus.failed);
      await run('b', RunStatus.succeeded, minutes: 1);
      await run('c', RunStatus.failed, minutes: 2);
      await run('d', RunStatus.failed, minutes: 3);
      await run('e', RunStatus.succeeded, job: JobType.sweep, minutes: 4);
      expect(await log.failuresInARow(JobType.daily), 2);
      expect(await log.failuresInARow(JobType.sweep), 0);
    });

    test('include a run that never finished, but not the one now', () async {
      await run('a', RunStatus.succeeded);
      await log.start(
        'crashed',
        JobType.daily,
        now: start.add(const Duration(minutes: 1)),
      );
      await log.start(
        'now',
        JobType.daily,
        now: start.add(const Duration(minutes: 2)),
      );
      expect(await log.failuresInARow(JobType.daily, except: 'now'), 1);
    });

    test('are ended by a run that stopped at its budget', () async {
      await run('a', RunStatus.failed);
      await run('b', RunStatus.stoppedBudget, minutes: 1);
      expect(await log.failuresInARow(JobType.daily), 0);
    });
  });

  test('knows when a job last ran well', () async {
    expect(await log.lastSuccess(JobType.daily), isNull);
    await run('a', RunStatus.succeeded);
    await run('b', RunStatus.failed, minutes: 9);
    expect(await log.lastSuccess(JobType.daily), start);
    await run('c', RunStatus.stoppedBudget, minutes: 12);
    expect(
      await log.lastSuccess(JobType.daily),
      start.add(const Duration(minutes: 12)),
      reason: 'a run that stops at its budget did its work',
    );
  });

  group('health', () {
    test('reads all watchdog metrics in one request on an empty log', () async {
      database.requests = 0;
      final snapshot = await log.health();
      expect(database.requests, 1);
      expect(snapshot.dailyFailuresInARow, 0);
      expect(snapshot.dailyLastSuccess, isNull);
      expect(snapshot.sweepLastSuccess, isNull);
      expect(snapshot.firstStart, isNull);
    });

    test('reads failures, successes, and firstStart in one request', () async {
      await run('d1', RunStatus.succeeded, minutes: 0);
      await run('s1', RunStatus.succeeded, job: JobType.sweep, minutes: 5);
      await run('d2', RunStatus.failed, minutes: 10);
      await log.start(
        'd3',
        JobType.daily,
        now: start.add(const Duration(minutes: 15)),
      );
      await log.start(
        'd4',
        JobType.daily,
        now: start.add(const Duration(minutes: 20)),
      );

      database.requests = 0;
      final snapshot = await log.health(except: 'd4');
      expect(database.requests, 1);
      expect(snapshot.dailyFailuresInARow, 2);
      expect(snapshot.dailyLastSuccess, start);
      expect(snapshot.sweepLastSuccess, start.add(const Duration(minutes: 5)));
      expect(snapshot.firstStart, start);
    });
  });

  test('keeps the health of each source', () async {
    Future<int> visit({int? items, String? problem, int minutes = 0}) async {
      final counts = await log.recordSources([
        SourceHealthUpdate(
          sourceId: 'ema_news',
          items: items,
          problem: problem,
        ),
      ], now: start.add(Duration(minutes: minutes)));
      return counts['ema_news']!;
    }

    expect(await visit(items: 12), 0);
    expect(await visit(problem: 'It is down.', minutes: 1), 1);
    expect(await visit(problem: 'It is down.', minutes: 2), 2);
    expect(database.rows('SELECT * FROM source_health').single, {
      'source_id': 'ema_news',
      'last_attempted_at': '2027-01-15T08:19:00Z',
      'last_succeeded_at': '2027-01-15T08:17:00Z',
      'consecutive_failures': 2,
      'last_item_count': 12,
      'last_error': 'It is down.',
    });
    expect(await visit(items: 3, minutes: 3), 0);
    expect(database.rows('SELECT * FROM source_health').single, {
      'source_id': 'ema_news',
      'last_attempted_at': '2027-01-15T08:20:00Z',
      'last_succeeded_at': '2027-01-15T08:20:00Z',
      'consecutive_failures': 0,
      'last_item_count': 3,
      'last_error': null,
    });
  });

  test('records health for multiple sources in one request', () async {
    database.requests = 0;
    expect(await log.recordSources(const [], now: start), isEmpty);
    expect(database.requests, 0);

    final first = await log.recordSources([
      const SourceHealthUpdate(sourceId: 'ema_news', items: 10),
      const SourceHealthUpdate(sourceId: 'fda_news', problem: 'Down.'),
      const SourceHealthUpdate(sourceId: 'nci_news', items: 4),
    ], now: start);
    expect(database.requests, 1);
    expect(first, {'ema_news': 0, 'fda_news': 1, 'nci_news': 0});

    final second = await log.recordSources([
      const SourceHealthUpdate(sourceId: 'ema_news', problem: 'Timed out.'),
      const SourceHealthUpdate(sourceId: 'fda_news', problem: 'Still down.'),
      const SourceHealthUpdate(sourceId: 'nci_news', items: 6),
    ], now: start.add(const Duration(minutes: 5)));
    expect(database.requests, 2);
    expect(second, {'ema_news': 1, 'fda_news': 2, 'nci_news': 0});

    expect(
      database.rows(
        'SELECT source_id, consecutive_failures, last_item_count, last_error '
        'FROM source_health ORDER BY source_id',
      ),
      [
        {
          'source_id': 'ema_news',
          'consecutive_failures': 1,
          'last_item_count': 10,
          'last_error': 'Timed out.',
        },
        {
          'source_id': 'fda_news',
          'consecutive_failures': 2,
          'last_item_count': 0,
          'last_error': 'Still down.',
        },
        {
          'source_id': 'nci_news',
          'consecutive_failures': 0,
          'last_item_count': 6,
          'last_error': null,
        },
      ],
    );
  });

  group('query plans', () {
    test('failuresInARow uses idx_pipeline_runs_job_started', () async {
      await log.failuresInARow(JobType.daily, except: 'run-now');
      final call = database.calls.last;
      final plan = database.queryPlan(call.sql, call.values);
      expect(plan, anyElement(contains('idx_pipeline_runs_job_started')));
      expect(plan, everyElement(isNot(contains('SCAN pipeline_runs'))));
      expect(
        plan,
        everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
      );
    });

    test('lastSuccess uses idx_pipeline_runs_job_status_finished', () async {
      await log.lastSuccess(JobType.daily);
      final call = database.calls.last;
      final plan = database.queryPlan(call.sql, call.values);
      expect(
        plan,
        anyElement(contains('idx_pipeline_runs_job_status_finished')),
      );
      expect(plan, everyElement(isNot(contains('SCAN pipeline_runs'))));
      expect(
        plan,
        everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
      );
    });

    test('firstStart uses idx_pipeline_runs_started_at', () async {
      await log.firstStart();
      final call = database.calls.last;
      final plan = database.queryPlan(call.sql, call.values);
      expect(plan, anyElement(contains('idx_pipeline_runs_started_at')));
      expect(plan, everyElement(isNot(contains('SCAN pipeline_runs'))));
      expect(
        plan,
        everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))),
      );
    });
  });
}
