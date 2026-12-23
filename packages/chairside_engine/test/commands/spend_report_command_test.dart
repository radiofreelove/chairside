import 'package:test/test.dart';

import '../support/control_room.dart';

void main() {
  late ControlRoom room;
  setUp(() async {
    room = await ControlRoom.open();
    await room.run(['run', '--intake-only']);
    room.now = DateTime.utc(2027, 1, 15, 22);
  });
  tearDown(() => room.close());

  test('adds up the month and looks ahead to its end', () async {
    room
      ..spend(200000, day: '2027-01-14')
      ..spend(100001)
      ..database.execute(
        'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
        'input_tokens, output_tokens, neurons_used, created_at) VALUES '
        "('2027-01-14', 'x', 'audit_quotes', 'x', 1, 1, 1500, 'x'), "
        "('2027-01-15', 'x', 'audit_quotes', 'x', 1, 1, 501, 'x')",
      );
    final result = await room.run(['spend-report']);
    expect(result.err, isEmpty);
    expect(result.exitCode, 0);
    expect(
      result.out,
      'Gemini in 2027-01: 300001 micro_usd (\$0.300001) in 2 calls.\n'
      'Calls without a complete answer: 0.\n'
      'Costliest day: 2027-01-14 with 200000 micro_usd (\$0.200000).\n'
      'Average on a day with calls: 150001 micro_usd (\$0.150001).\n'
      'At this pace the month ends at 620003 micro_usd (\$0.620003).\n'
      'Warning line: \$12.000000. Hard stop: \$15.000000.\n'
      'Workers AI in 2027-01: 2001 Neurons.\n'
      'Busiest day: 2027-01-14 with 1500 Neurons.\n'
      'Average on a day with calls: 1001 Neurons.\n',
    );
    expect(room.alerts(), isEmpty);
  });

  test('a month that is over has no forecast', () async {
    room.spend(200000, day: '2026-12-30');
    final result = await room.run(['spend-report', '--month', '2026-12']);
    expect(result.out, contains('Gemini in 2026-12: 200000 micro_usd'));
    expect(result.out, isNot(contains('At this pace')));
  });

  test('a month without calls costs nothing', () async {
    final result = await room.run(['spend-report', '--month', '2026-11']);
    expect(
      result.out,
      'Gemini in 2026-11: 0 micro_usd (\$0.000000) in 0 calls.\n'
      'Workers AI in 2026-11: 0 Neurons.\n',
    );
  });

  test('refuses something that is not a month, or is still to come', () async {
    for (final month in ['2027-13', '2027-1', 'January', '2027-02']) {
      final result = await room.run(['spend-report', '--month', month]);
      expect(result.exitCode, 64, reason: month);
    }
  });

  group('--check-thresholds', () {
    Future<void> check() async {
      final result = await room.run(['spend-report', '--check-thresholds']);
      expect(result.err, isEmpty);
      expect(result.exitCode, 0);
      expect(room.lastRun()['job_type'], 'watchdog');
      expect(room.lastRun()['status'], 'succeeded');
    }

    test('is quiet on a good day', () async {
      room.spend(11999999, day: '2027-01-14');
      await check();
      expect(room.alerts(), isEmpty);
    });

    test('warns at the warning line and once a month', () async {
      room.spend(12000000, day: '2027-01-14');
      await check();
      await check();
      expect(room.alerts(), [r'Gemini spending passed $12.00 in 2027-01']);
    });

    test('says when the hard stop is reached', () async {
      room.spend(15000000, day: '2027-01-14');
      await check();
      expect(room.alerts(), [
        r'Gemini spending passed $12.00 in 2027-01',
        'Gemini calls are stopped for 2027-01',
      ]);
    });

    test('uses a lower line from the variables', () async {
      room.environment['GEMINI_MONTHLY_WARN_MICRO_USD'] = '5000000';
      room.spend(5000000, day: '2027-01-14');
      await check();
      expect(room.alerts(), [r'Gemini spending passed $5.00 in 2027-01']);
    });

    test('notices that no daily run worked for two days', () async {
      room.now = DateTime.utc(2027, 1, 17, 8);
      await check();
      expect(room.alerts(), isEmpty);
      room.now = DateTime.utc(2027, 1, 17, 9);
      await check();
      expect(room.alerts(), ['No daily run has worked for two days']);
    });

    test('notices that the sweep stopped working', () async {
      expect((await room.run(['sweep'])).exitCode, 0);
      room.now = DateTime.utc(2027, 1, 28, 22);
      await room.run(['run', '--intake-only']);
      await check();
      expect(room.alerts(), isEmpty);
      room.now = DateTime.utc(2027, 1, 30, 22);
      await room.run(['run', '--intake-only']);
      await check();
      expect(room.alerts(), ['No retraction sweep has worked for two weeks']);
    });

    test('notices a sweep that never worked at all', () async {
      room.now = DateTime.utc(2027, 1, 30, 22);
      await room.run(['run', '--intake-only']);
      await check();
      expect(room.alerts(), ['No retraction sweep has worked for two weeks']);
    });

    test('notices runs that were cut off', () async {
      for (final id in ['a', 'b']) {
        room.database.execute(
          'INSERT INTO pipeline_runs (run_id, job_type, started_at, status, '
          "counts_json) VALUES (?, 'daily', '2027-01-15T09:00:00Z', "
          "'running', '{}')",
          [id],
        );
      }
      await check();
      expect(room.alerts(), ['The daily run failed twice in a row']);
    });

    test('looks only at the month that is running', () async {
      final result = await room.run([
        'spend-report',
        '--check-thresholds',
        '--month',
        '2026-12',
      ]);
      expect(result.exitCode, 64);
    });
  });
}
