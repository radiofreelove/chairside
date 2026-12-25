import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/repository.dart';

void main() {
  final models = AiModels.parse(
    File('${repositoryRoot()}/config/ai_models.json').readAsStringSync(),
  );
  final now = DateTime.utc(2027, 1, 15, 8, 20);

  late FakeD1 database;
  setUp(() => database = FakeD1());
  tearDown(() => database.close());

  SpendBudgetGuard guard({SpendCaps? caps}) => SpendBudgetGuard(
    ledger: SpendLedger(database.client()),
    caps: caps ?? models.caps,
    runId: 'run-1',
    now: () => now,
  );

  Future<ReservedCall> ask(
    SpendBudgetGuard guard, {
    GeminiRole? role,
    String stage = 'draft',
    int requestBytes = 12000,
    int? stageCap,
  }) => guard.checkBeforeCall(
    role: role ?? models.draft,
    stage: stage,
    requestBytes: requestBytes,
    stageCap: stageCap,
  );

  /// Money spent earlier, on the UTC [day].
  Future<void> spent(int microUsd, {String day = '2027-01-15'}) async {
    final ledger = SpendLedger(database.client());
    final result = await ledger.reserveGeminiIfAllowed(
      runId: 'earlier',
      stage: 'triage',
      modelId: 'gemini-helium',
      thinkingLevel: 'low',
      worstCase: GeminiCharge(
        inputTokens: 0,
        outputTokens: 0,
        thoughtTokens: 0,
        billableOutputTokens: 0,
        costMicroUsd: microUsd,
      ),
      caps: const SpendCaps(
        perCallMicroUsd: 100000000,
        perDayMicroUsd: 100000000,
        perMonthMicroUsd: 100000000,
        warnMonthMicroUsd: 100000000,
      ),
      dailyCallCap: 100,
      sharedStageFloors: const {'triage': 0},
      todayFloor: 0,
      monthFloor: 0,
      now: DateTime.parse('${day}T00:00:00Z'),
    );
    expect(result.id, isNotNull);
  }

  int total() =>
      database
              .rows('SELECT sum(cost_micro_usd) AS it FROM ai_spend_ledger')
              .single['it']!
          as int;

  Matcher stops(SpendDecision decision) => throwsA(
    isA<BudgetStopException>().having(
      (error) => error.decision,
      'decision',
      decision,
    ),
  );

  test('writes the worst case down before the call', () async {
    final call = await ask(guard());
    // 12,000 bytes are at most 6,000 tokens.
    expect(call.worstCase.costMicroUsd, 6000 * 15 ~/ 10 + 4000 * 75 ~/ 10);
    expect(total(), call.worstCase.costMicroUsd);
  });

  test('corrects the entry once the real use is known', () async {
    final it = guard();
    final call = await ask(it);
    await it.settle(
      call,
      const GeminiUsage(
        totalInputTokens: 1000,
        totalOutputTokens: 100,
        totalThoughtTokens: 100,
        totalTokens: 1200,
      ),
      AiCallStatus.completed,
    );
    expect(total(), 3000);
    expect(it.spentThisMonthMicroUsd, 3000);
  });

  test('a call without a usage report stays at its worst case', () async {
    final it = guard();
    final call = await ask(it);
    await it.settle(call, null, AiCallStatus.apiError);
    expect(total(), call.worstCase.costMicroUsd);
  });

  test('a refused request costs nothing', () async {
    final it = guard();
    await it.settleRefused(await ask(it));
    expect(total(), 0);
    expect(it.spentThisMonthMicroUsd, 0);
  });

  group('sends nothing', () {
    test('over 0.05 USD for one call', () async {
      await expectLater(
        ask(guard(), requestBytes: 50000),
        stops(SpendDecision.overPerCallCap),
      );
      expect(database.rows('SELECT * FROM ai_spend_ledger'), isEmpty);
    });

    test('over 0.75 USD for one day', () async {
      await spent(750000 - 39000);
      await ask(guard());
      await expectLater(ask(guard()), stops(SpendDecision.overDailyCap));
    });

    test('over 15 USD for one month', () async {
      await spent(15000000 - 39000, day: '2027-01-02');
      await ask(guard());
      await expectLater(ask(guard()), stops(SpendDecision.overMonthlyCap));
    });

    test('over a lower cap that the owner set', () async {
      await expectLater(
        ask(guard(caps: models.caps.loweredBy(perDayMicroUsd: 20000))),
        stops(SpendDecision.overDailyCap),
      );
    });

    test('when the database is down', () async {
      database.isDown = true;
      await expectLater(ask(guard()), throwsA(isA<CloudflareException>()));
    });

    test('when the ledger is broken', () async {
      database.execute(
        'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
        'stage, model_id, thinking_level, store_flag, input_tokens, '
        'output_tokens, thought_tokens, billable_output_tokens, '
        "cost_micro_usd, status, created_at) VALUES ('2027-01', '2027-01-15', "
        "'earlier', 'google_gemini', 'triage', 'gemini-helium', 'low', 0, 0, "
        "0, 0, 0, -1, 'api_error', '2027-01-15T00:00:00Z')",
      );
      await expectLater(ask(guard()), throwsA(isA<CloudflareException>()));
    });
  });

  test('two calls at once cannot both take the last of the money', () async {
    await spent(750000 - 39000);
    final it = guard();
    final results = await Future.wait([
      for (var i = 0; i < 3; i++)
        ask(it).then((_) => true, onError: (Object _) => false),
    ]);
    expect(results.where((wasAllowed) => wasAllowed), hasLength(1));
  });

  test('its own memory counts when the ledger forgets', () async {
    final it = guard(caps: models.caps.loweredBy(perDayMicroUsd: 40000));
    await ask(it);
    database.execute('DELETE FROM ai_spend_ledger');
    await expectLater(ask(it), stops(SpendDecision.overDailyCap));
  });

  group('calls a day', () {
    Future<void> earlier(String stage, int calls) async {
      for (var i = 0; i < calls; i++) {
        final result = await SpendLedger(database.client())
            .reserveGeminiIfAllowed(
              runId: 'earlier',
              stage: stage,
              modelId: 'gemini-helium',
              thinkingLevel: 'low',
              worstCase: const GeminiCharge(
                inputTokens: 0,
                outputTokens: 0,
                thoughtTokens: 0,
                billableOutputTokens: 0,
                costMicroUsd: 0,
              ),
              caps: SpendCaps.standard,
              dailyCallCap: 100,
              sharedStageFloors: {stage: 0},
              todayFloor: 0,
              monthFloor: 0,
              now: now,
            );
        expect(result.id, isNotNull);
      }
    }

    test('are capped for each role, also across runs', () async {
      await earlier('triage', 39);
      final it = guard();
      await ask(it, role: models.triage, stage: 'triage');
      await expectLater(
        ask(it, role: models.triage, stage: 'triage'),
        throwsA(isA<CallCapException>()),
      );
      await ask(it);
    });

    test('drafts and repairs share one cap of 13', () async {
      await earlier('draft', 10);
      await earlier('repair', 2);
      final it = guard();
      await expectLater(
        ask(it, stageCap: 10),
        throwsA(isA<CallCapException>()),
      );
      await ask(it, stage: 'repair');
      await expectLater(
        ask(it, stage: 'repair'),
        throwsA(isA<CallCapException>()),
      );
    });
  });

  group('the Neuron guard', () {
    NeuronBudgetGuard neurons() => NeuronBudgetGuard(
      ledger: SpendLedger(database.client()),
      caps: models.neurons,
      runId: 'run-1',
      now: () => now,
    );

    Future<ReservedNeurons> audit(
      NeuronBudgetGuard guard, {
      AuditorRole? role,
    }) => guard.checkBeforeCall(
      role: role ?? models.quoteAuditor,
      model: (role ?? models.quoteAuditor).models.first,
      requestBytes: 12000,
    );

    int used() =>
        database
                .rows('SELECT sum(neurons_used) AS it FROM neuron_ledger')
                .single['it']!
            as int;

    Future<void> usedEarlier(int amount, {String stage = 'smoke'}) async {
      final result = await SpendLedger(database.client())
          .reserveNeuronsIfAllowed(
            runId: 'earlier',
            stage: stage,
            modelId: '@cf/model',
            inputTokens: 0,
            outputTokens: 0,
            neurons: amount,
            softStopNeurons: NeuronBudgetCaps.standard.softStopNeurons,
            dailyCallCap: 100,
            todayFloor: 0,
            stageFloor: 0,
            now: now,
          );
      expect(result.id, isNotNull);
    }

    test('writes down the most a call can use, then the real use', () async {
      final it = neurons();
      final call = await audit(it);
      expect(call.neurons, ((6000 * 24545 + 2400 * 77273) / 1e6).ceil());
      expect(used(), call.neurons);
      await it.settle(call, inputTokens: 2000, outputTokens: 300);
      expect(used(), ((2000 * 24545 + 300 * 77273) / 1e6).ceil());
      expect(it.usedByRunNeurons, used());
      await it.settleRefused(await audit(it));
      expect(used(), it.usedByRunNeurons);
    });

    test('stops at 8,000 Neurons a day', () async {
      await usedEarlier(7800);
      await expectLater(audit(neurons()), throwsA(isA<NeuronStopException>()));
    });

    test('allows 8 calls a day for each auditor', () async {
      for (var i = 0; i < 8; i++) {
        await usedEarlier(0, stage: 'audit_quotes');
      }
      await expectLater(audit(neurons()), throwsA(isA<CallCapException>()));
      await audit(neurons(), role: models.editorialAuditor);
    });

    test('checks caps and reserves in one database request', () async {
      final it = neurons();
      database.requests = 0;
      await audit(it);
      expect(database.requests, 1);
    });

    test('its own memory counts when the neuron ledger forgets', () async {
      final it = NeuronBudgetGuard(
        ledger: SpendLedger(database.client()),
        caps: const NeuronBudgetCaps(
          softStopNeurons: 400,
          dailyFreeQuotaNeurons: 10000,
        ),
        runId: 'run-1',
        now: () => now,
      );
      await audit(it);
      database.execute('DELETE FROM neuron_ledger');
      await expectLater(audit(it), throwsA(isA<NeuronStopException>()));
      expect(database.rows('SELECT * FROM neuron_ledger'), isEmpty);
    });

    test('checks remaining calls for several roles in one request', () async {
      await usedEarlier(0, stage: 'audit_quotes');
      await usedEarlier(0, stage: 'audit_quotes');
      await usedEarlier(0, stage: 'audit_editorial');
      final it = neurons();
      database.requests = 0;
      expect(
        await it.minCallsLeft([models.quoteAuditor, models.editorialAuditor]),
        6,
      );
      expect(database.requests, 1);
    });
  });

  test('checks caps and reserves Gemini in one database request', () async {
    final it = guard();
    database.requests = 0;
    await ask(it);
    expect(database.requests, 1);
  });

  test('stops over the per-call cap without asking the database', () async {
    final it = guard();
    database.requests = 0;
    await expectLater(
      ask(it, requestBytes: 50000),
      stops(SpendDecision.overPerCallCap),
    );
    expect(database.requests, 0);
    expect(database.rows('SELECT * FROM ai_spend_ledger'), isEmpty);
  });
}
