import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';

void main() {
  late FakeD1 database;
  late SpendLedger ledger;
  setUp(() {
    database = FakeD1();
    ledger = SpendLedger(database.client());
  });
  tearDown(() => database.close());

  final now = DateTime.utc(2027, 1, 15, 8, 20);

  GeminiCharge charge({int input = 1000, int output = 200, int cost = 3000}) =>
      GeminiCharge(
        inputTokens: input,
        outputTokens: output,
        thoughtTokens: 0,
        billableOutputTokens: output,
        costMicroUsd: cost,
      );

  Future<int> reserve({DateTime? at, int cost = 3000}) async {
    final result = await ledger.reserveGeminiIfAllowed(
      runId: 'run-1',
      stage: 'draft',
      modelId: 'gemini-helium',
      thinkingLevel: 'medium',
      worstCase: charge(cost: cost),
      caps: SpendCaps.standard,
      dailyCallCap: 100,
      sharedStageFloors: const {'draft': 0},
      todayFloor: 0,
      monthFloor: 0,
      now: at ?? now,
    );
    expect(result.id, isNotNull);
    return result.id!;
  }

  Future<int> seedNeurons({
    DateTime? at,
    int inputTokens = 1,
    int outputTokens = 1,
    int neurons = 1,
  }) async {
    final result = await ledger.reserveNeuronsIfAllowed(
      runId: 'run-1',
      stage: 'audit_quotes',
      modelId: '@cf/model',
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      neurons: neurons,
      softStopNeurons: NeuronBudgetCaps.standard.softStopNeurons,
      dailyCallCap: 100,
      todayFloor: 0,
      stageFloor: 0,
      now: at ?? now,
    );
    expect(result.id, isNotNull);
    return result.id!;
  }

  Future<({int today, int month})> spent() async {
    final use = await ledger.geminiUse(now: now);
    return (today: use.today, month: use.month);
  }

  test('starts at zero', () async {
    expect(await spent(), (today: 0, month: 0));
    expect((await ledger.geminiUse(now: now)).calls, isEmpty);
    expect((await ledger.neuronUse(now: now)).today, 0);
  });

  test('counts the worst case until the real cost is known', () async {
    final id = await reserve(cost: 40000);
    expect(await spent(), (today: 40000, month: 40000));
    await ledger.settleGemini(
      id,
      charge: const GeminiCharge(
        inputTokens: 900,
        outputTokens: 100,
        thoughtTokens: 50,
        billableOutputTokens: 150,
        costMicroUsd: 2475,
      ),
      status: AiCallStatus.completed,
    );
    expect(await spent(), (today: 2475, month: 2475));
    expect(database.rows('SELECT * FROM ai_spend_ledger').single, {
      'id': id,
      'utc_month': '2027-01',
      'utc_day': '2027-01-15',
      'run_id': 'run-1',
      'provider': 'google_gemini',
      'stage': 'draft',
      'model_id': 'gemini-helium',
      'thinking_level': 'medium',
      'store_flag': 0,
      'input_tokens': 900,
      'output_tokens': 100,
      'thought_tokens': 50,
      'billable_output_tokens': 150,
      'cost_micro_usd': 2475,
      'status': 'completed',
      'created_at': '2027-01-15T08:20:00Z',
    });
  });

  test('a call that never came back stays an error at full cost', () async {
    await reserve(cost: 40000);
    expect(
      database.rows('SELECT status, cost_micro_usd FROM ai_spend_ledger'),
      [
        {'status': 'api_error', 'cost_micro_usd': 40000},
      ],
    );
  });

  test('adds up the UTC day and the UTC month', () async {
    await reserve(at: DateTime.utc(2026, 12, 31, 23, 59), cost: 1);
    await reserve(at: DateTime.utc(2027), cost: 10);
    await reserve(at: DateTime.utc(2027, 1, 14, 23, 59, 59), cost: 100);
    await reserve(at: DateTime.utc(2027, 1, 15), cost: 1000);
    expect(await spent(), (today: 1000, month: 1110));
  });

  test('refuses to guess when a total makes no sense', () async {
    database.execute(
      'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
      'stage, model_id, thinking_level, store_flag, input_tokens, '
      'output_tokens, thought_tokens, billable_output_tokens, cost_micro_usd, '
      "status, created_at) VALUES ('2027-01', '2027-01-15', 'x', 'x', 'x', "
      "'x', 'x', 0, 0, 0, 0, 0, -5, 'x', 'x')",
    );
    await expectLater(
      ledger.geminiUse(now: now),
      throwsA(isA<CloudflareException>()),
    );
  });

  test('keeps the Neurons of each day the same way', () async {
    final id = await seedNeurons(
      inputTokens: 5000,
      outputTokens: 1100,
      neurons: 208,
    );
    expect((await ledger.neuronUse(now: now)).today, 208);
    await ledger.settleNeurons(
      id,
      inputTokens: 2000,
      outputTokens: 300,
      neurons: 73,
    );
    expect((await ledger.neuronUse(now: now)).today, 73);
    final tomorrow = now.add(const Duration(days: 1));
    expect((await ledger.neuronUse(now: tomorrow)).today, 0);
    expect(database.rows('SELECT * FROM neuron_ledger').single, {
      'id': id,
      'utc_day': '2027-01-15',
      'run_id': 'run-1',
      'stage': 'audit_quotes',
      'model_id': '@cf/model',
      'input_tokens': 2000,
      'output_tokens': 300,
      'neurons_used': 73,
      'created_at': '2027-01-15T08:20:00Z',
    });
  });

  test('counts the calls of each stage today', () async {
    await reserve(at: now.subtract(const Duration(days: 1)));
    await reserve();
    await reserve();
    await seedNeurons();
    expect((await ledger.geminiUse(now: now)).calls, {'draft': 2});
    expect((await ledger.neuronUse(now: now)).calls, {'audit_quotes': 1});
  });

  test('sums up a month for the report', () async {
    await reserve(at: DateTime.utc(2027, 1, 3), cost: 500);
    final id = await reserve(at: DateTime.utc(2027, 1, 14), cost: 900);
    await ledger.settleGemini(
      id,
      charge: charge(cost: 700),
      status: AiCallStatus.incomplete,
    );
    await reserve(cost: 1000);
    await reserve(at: DateTime.utc(2027, 2), cost: 7);
    for (final day in [14, 15]) {
      await seedNeurons(neurons: day, at: DateTime.utc(2027, 1, day));
    }
    final month = await ledger.month('2027-01');
    expect(month.microUsd, 2200);
    expect(month.calls, 3);
    expect(month.unfinishedCalls, 3);
    expect(month.byDay, {
      '2027-01-03': 500,
      '2027-01-14': 700,
      '2027-01-15': 1000,
    });
    expect(month.neurons, 29);
    expect(month.neuronsByDay, {'2027-01-14': 14, '2027-01-15': 15});
  });

  test('month scans neuron_ledger through idx_neuron_day', () async {
    await ledger.month('2027-01');
    final call = database.calls.lastWhere(
      (call) => call.sql.contains('FROM neuron_ledger'),
    );
    final plan = database.queryPlan(call.sql, call.values);
    expect(plan, anyElement(contains('idx_neuron_day')));
    expect(plan, everyElement(isNot(contains('SCAN neuron_ledger'))));
    expect(plan, everyElement(isNot(contains('USE TEMP B-TREE FOR ORDER BY'))));
    expect(plan, everyElement(isNot(contains('USE TEMP B-TREE FOR GROUP BY'))));
  });

  group('atomic reservations', () {
    test('reserves Gemini in one request and skips insert over cap', () async {
      database.requests = 0;
      final allowed = await ledger.reserveGeminiIfAllowed(
        runId: 'run-1',
        stage: 'draft',
        modelId: 'gemini-helium',
        thinkingLevel: 'medium',
        worstCase: charge(cost: 30000),
        caps: SpendCaps.standard.loweredBy(perDayMicroUsd: 50000),
        dailyCallCap: 13,
        sharedStageFloors: const {'draft': 0, 'repair': 0},
        stageCap: 10,
        todayFloor: 0,
        monthFloor: 0,
        now: now,
      );
      expect(database.requests, 1);
      expect(allowed.id, isNotNull);
      expect(allowed.today, 0);
      expect(allowed.month, 0);
      expect(allowed.calls, isEmpty);

      database.requests = 0;
      final blocked = await ledger.reserveGeminiIfAllowed(
        runId: 'run-1',
        stage: 'draft',
        modelId: 'gemini-helium',
        thinkingLevel: 'medium',
        worstCase: charge(cost: 30000),
        caps: SpendCaps.standard.loweredBy(perDayMicroUsd: 50000),
        dailyCallCap: 13,
        sharedStageFloors: const {'draft': 1, 'repair': 0},
        stageCap: 10,
        todayFloor: 30000,
        monthFloor: 30000,
        now: now,
      );
      expect(database.requests, 1);
      expect(blocked.id, isNull);
      expect(blocked.today, 30000);
      expect(blocked.calls, {'draft': 1});
      expect(database.rows('SELECT * FROM ai_spend_ledger'), hasLength(1));
    });

    test(
      'inserts no Gemini row when an earlier day in the month is negative',
      () async {
        database.execute(
          'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
          'stage, model_id, thinking_level, store_flag, input_tokens, '
          'output_tokens, thought_tokens, billable_output_tokens, '
          "cost_micro_usd, status, created_at) VALUES ('2027-01', "
          "'2027-01-02', 'x', 'x', 'x', 'x', 'x', 0, 0, 0, 0, 0, -5, 'x', 'x')",
        );
        await expectLater(
          ledger.reserveGeminiIfAllowed(
            runId: 'run-1',
            stage: 'draft',
            modelId: 'gemini-helium',
            thinkingLevel: 'medium',
            worstCase: charge(cost: 1000),
            caps: SpendCaps.standard,
            dailyCallCap: 13,
            sharedStageFloors: const {'draft': 0, 'repair': 0},
            todayFloor: 0,
            monthFloor: 0,
            now: now,
          ),
          throwsA(isA<CloudflareException>()),
        );
        expect(database.rows('SELECT * FROM ai_spend_ledger'), hasLength(1));
      },
    );

    test(
      'reserves Neurons in one request and skips insert on cap or corruption',
      () async {
        database.requests = 0;
        final allowed = await ledger.reserveNeuronsIfAllowed(
          runId: 'run-1',
          stage: 'audit_quotes',
          modelId: '@cf/model',
          inputTokens: 1000,
          outputTokens: 200,
          neurons: 500,
          softStopNeurons: 800,
          dailyCallCap: 8,
          todayFloor: 0,
          stageFloor: 0,
          now: now,
        );
        expect(database.requests, 1);
        expect(allowed.id, isNotNull);
        expect(allowed.today, 0);
        expect(allowed.calls, isEmpty);

        database.requests = 0;
        final blocked = await ledger.reserveNeuronsIfAllowed(
          runId: 'run-1',
          stage: 'audit_quotes',
          modelId: '@cf/model',
          inputTokens: 1000,
          outputTokens: 200,
          neurons: 500,
          softStopNeurons: 800,
          dailyCallCap: 8,
          todayFloor: 500,
          stageFloor: 1,
          now: now,
        );
        expect(database.requests, 1);
        expect(blocked.id, isNull);
        expect(blocked.today, 500);
        expect(blocked.calls, {'audit_quotes': 1});
        expect(database.rows('SELECT * FROM neuron_ledger'), hasLength(1));

        database.execute(
          'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
          'input_tokens, output_tokens, neurons_used, created_at) '
          "VALUES ('2027-01-15', 'x', 'x', 'x', 0, 0, -1, 'x')",
        );
        await expectLater(
          ledger.reserveNeuronsIfAllowed(
            runId: 'run-1',
            stage: 'audit_quotes',
            modelId: '@cf/model',
            inputTokens: 1000,
            outputTokens: 200,
            neurons: 10,
            softStopNeurons: 8000,
            dailyCallCap: 8,
            todayFloor: 0,
            stageFloor: 0,
            now: now,
          ),
          throwsA(isA<CloudflareException>()),
        );
        expect(database.rows('SELECT * FROM neuron_ledger'), hasLength(2));
      },
    );
  });
}
