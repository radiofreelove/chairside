import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/fake_github.dart';
import '../support/sources.dart';

void main() {
  late FakeD1 database;
  late FakeGitHub gitHub;
  late PipelineStores stores;
  late AlertDesk alerts;
  late DateTime now;

  const caps = SpendCaps(
    perCallMicroUsd: 50000,
    perDayMicroUsd: 750000,
    perMonthMicroUsd: 15000000,
    warnMonthMicroUsd: 12000000,
  );

  setUp(() {
    database = FakeD1();
    gitHub = FakeGitHub();
    stores = PipelineStores(database.client(), registry);
    alerts = AlertDesk(
      client: MockClient(gitHub.answer),
      log: StringBuffer(),
      token: testGitHubToken,
      repository: testRepository,
      wait: (_) async {},
    );
    now = DateTime.utc(2027, 1, 15, 22);
  });

  tearDown(() => database.close());

  Watchdog watchdog(String runId) => Watchdog(
    runId: runId,
    stores: stores,
    caps: caps,
    alerts: alerts,
    now: () => now,
  );

  void spend(int microUsd, {String day = '2027-01-14'}) => database.execute(
    'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, stage, '
    'model_id, thinking_level, store_flag, input_tokens, output_tokens, '
    'thought_tokens, billable_output_tokens, cost_micro_usd, status, '
    "created_at) VALUES (?, ?, 'earlier', 'google_gemini', 'draft', 'x', "
    "'low', 0, 1, 1, 0, 1, ?, 'completed', ?)",
    [day.substring(0, 7), day, microUsd, '${day}T08:00:00Z'],
  );

  List<Object?> alertTitles() => [
    for (final issue in gitHub.issues) issue['title'],
  ];

  test('uses exactly 2 D1 read requests on a fresh database', () async {
    database.requests = 0;
    database.statements.clear();

    await watchdog('w-fresh').run();

    // 1 start + 2 concurrent _look reads (ledger.month + runs.health) + 1 finish
    expect(database.requests, 4);
    expect(alertTitles(), isEmpty);
  });

  test('uses exactly 2 D1 read requests in steady state', () async {
    final earlier = now.subtract(const Duration(hours: 6));
    await stores.runs.start('d-1', JobType.daily, now: earlier);
    await stores.runs.finish(
      'd-1',
      RunStatus.succeeded,
      now: earlier,
      counts: const {},
    );
    await stores.runs.start('s-1', JobType.sweep, now: earlier);
    await stores.runs.finish(
      's-1',
      RunStatus.succeeded,
      now: earlier,
      counts: const {},
    );

    database.requests = 0;
    database.statements.clear();

    await watchdog('w-steady').run();

    // 1 start + 2 concurrent _look reads + 1 finish
    expect(database.requests, 4);
    expect(alertTitles(), isEmpty);
  });

  test('raises all alerts in exact order with 2 D1 read requests', () async {
    final old = DateTime.utc(2027, 1, 1, 8);
    await stores.runs.start('d-old', JobType.daily, now: old);
    await stores.runs.finish(
      'd-old',
      RunStatus.succeeded,
      now: old,
      counts: const {},
    );
    await stores.runs.start(
      'd-fail-1',
      JobType.daily,
      now: DateTime.utc(2027, 1, 15, 8),
    );
    await stores.runs.finish(
      'd-fail-1',
      RunStatus.failed,
      now: DateTime.utc(2027, 1, 15, 8, 1),
      counts: const {},
    );
    await stores.runs.start(
      'd-fail-2',
      JobType.daily,
      now: DateTime.utc(2027, 1, 15, 9),
    );
    await stores.runs.finish(
      'd-fail-2',
      RunStatus.failed,
      now: DateTime.utc(2027, 1, 15, 9, 1),
      counts: const {},
    );
    spend(15000000, day: '2027-01-14');

    database.requests = 0;

    await watchdog('w-alerts').run();

    // 1 start + 2 concurrent _look reads + 1 finish
    expect(database.requests, 4);
    expect(alertTitles(), [
      r'Gemini spending passed $12.00 in 2027-01',
      'Gemini calls are stopped for 2027-01',
      'The daily run failed twice in a row',
      'No daily run has worked for two days',
      'No retraction sweep has worked for two weeks',
    ]);
  });
}
