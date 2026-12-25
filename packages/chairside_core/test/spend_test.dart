import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  group('calculateGeminiCostMicroUsd', () {
    int cost(int input, int output) => calculateGeminiCostMicroUsd(
      inputTokens: input,
      billableOutputTokens: output,
    );

    test('matches the worked example of 24,000 micro USD', () {
      expect(cost(4000, 2400), 24000);
    });

    test('zero tokens cost nothing', () {
      expect(cost(0, 0), 0);
    });

    test('rounds every fraction of a micro USD up', () {
      expect(cost(1, 0), 2, reason: '1.5 becomes 2');
      expect(cost(2, 0), 3, reason: '3.0 stays 3');
      expect(cost(0, 1), 8, reason: '7.5 becomes 8');
      expect(cost(1, 1), 9, reason: '9.0 stays 9');
      expect(cost(3, 0), 5, reason: '4.5 becomes 5');
    });

    test('agrees with the simplified formula for a wide range', () {
      for (var input = 0; input < 400; input += 7) {
        for (var output = 0; output < 400; output += 11) {
          expect(cost(input, output), (input * 15 + output * 75 + 9) ~/ 10);
        }
      }
    });

    test('stays exact at the largest allowed token counts', () {
      final exact =
          (BigInt.from(maxTokensPerCall) * BigInt.from(9000000) +
              BigInt.from(999999)) ~/
          BigInt.from(1000000);
      expect(cost(maxTokensPerCall, maxTokensPerCall), exact.toInt());
    });

    test('refuses negative or absurd token counts', () {
      expect(() => cost(-1, 0), throwsArgumentError);
      expect(() => cost(0, -1), throwsArgumentError);
      expect(() => cost(maxTokensPerCall + 1, 0), throwsArgumentError);
    });

    test('uses the configured prices when they change', () {
      expect(
        calculateGeminiCostMicroUsd(
          inputTokens: 1000,
          billableOutputTokens: 1000,
          pricing: const GeminiPricing(
            microUsdPerMillionInput: 2000000,
            microUsdPerMillionOutputAndThought: 10000001,
          ),
        ),
        12001,
      );
    });
  });

  group('billable output tokens', () {
    int billable({int? input, int? output, int? thought, int? total}) =>
        GeminiUsage(
          totalInputTokens: input,
          totalOutputTokens: output,
          totalThoughtTokens: thought,
          totalTokens: total,
        ).billableOutputTokens(estimatedMaxInputTokens: 5000);

    test('adds thinking tokens to output tokens', () {
      expect(billable(input: 100, output: 40, thought: 900, total: 1040), 940);
    });

    test('uses the total when it implies more than the parts admit', () {
      expect(billable(input: 100, output: 40, thought: 10, total: 500), 400);
      expect(billable(input: 100, output: 40, total: 500), 400);
    });

    test('never goes below the explicit parts or below zero', () {
      expect(billable(input: 100, output: 40, thought: 10, total: 90), 50);
      expect(billable(input: 100), 0);
      expect(billable(), 0);
      expect(billable(total: 4000), 0, reason: 'total is under the estimate');
      expect(billable(total: 6000), 1000);
    });

    test('a call with no usage block costs the full worst case', () {
      expect(
        geminiCostFor(
          usage: null,
          estimatedMaxInputTokens: 1000,
          maxOutputTokens: 400,
        ).costMicroUsd,
        calculateGeminiCostMicroUsd(
          inputTokens: 1000,
          billableOutputTokens: 400,
        ),
      );
    });

    test('a call with usage costs what the usage says', () {
      final charge = geminiCostFor(
        usage: const GeminiUsage(
          totalInputTokens: 800,
          totalOutputTokens: 100,
          totalThoughtTokens: 60,
          totalTokens: 960,
        ),
        estimatedMaxInputTokens: 1000,
        maxOutputTokens: 400,
      );
      expect(charge.inputTokens, 800);
      expect(charge.outputTokens, 100);
      expect(charge.thoughtTokens, 60);
      expect(charge.billableOutputTokens, 160);
      expect(charge.costMicroUsd, 2400);
    });

    test('reads usage from the response and refuses broken numbers', () {
      final usage = GeminiUsage.fromJson(const {
        'total_input_tokens': 12,
        'total_output_tokens': 3,
        'total_thought_tokens': 4,
        'total_tokens': 19,
        'total_cached_tokens': 0,
      });
      expect(usage!.totalThoughtTokens, 4);
      expect(GeminiUsage.fromJson(null), isNull);
      expect(GeminiUsage.fromJson('x'), isNull);
      expect(GeminiUsage.fromJson(const <String, Object?>{}), isNull);
      expect(GeminiUsage.fromJson(const {'total_input_tokens': -4}), isNull);
      expect(GeminiUsage.fromJson(const {'total_input_tokens': '12'}), isNull);
    });
  });

  group('worst-case cost with estimateMaxInputTokens and geminiCostFor', () {
    test('assumes one token for every two bytes and a full output', () {
      expect(estimateMaxInputTokens(0), 0);
      expect(estimateMaxInputTokens(1), 1);
      expect(estimateMaxInputTokens(2), 1);
      expect(estimateMaxInputTokens(3), 2);
      expect(
        geminiCostFor(
          usage: null,
          estimatedMaxInputTokens: estimateMaxInputTokens(8000),
          maxOutputTokens: 2400,
        ).costMicroUsd,
        24000,
      );
    });

    test('is never below the real cost of the same call', () {
      for (final bytes in [1, 999, 12000, 40000]) {
        final estimate = geminiCostFor(
          usage: null,
          estimatedMaxInputTokens: estimateMaxInputTokens(bytes),
          maxOutputTokens: 400,
        ).costMicroUsd;
        final real = calculateGeminiCostMicroUsd(
          inputTokens: bytes ~/ 4,
          billableOutputTokens: 400,
        );
        expect(estimate, greaterThanOrEqualTo(real));
      }
    });
  });

  group('SpendCaps', () {
    const caps = SpendCaps.standard;

    SpendDecision decide({
      int today = 0,
      int month = 0,
      int worst = 1000,
      SpendCaps using = caps,
    }) => using.decide(
      spentTodayMicroUsd: today,
      spentThisMonthMicroUsd: month,
      worstCaseMicroUsd: worst,
    );

    test('hold the approved amounts', () {
      expect(caps.perCallMicroUsd, 50000);
      expect(caps.perDayMicroUsd, 750000);
      expect(caps.perMonthMicroUsd, 15000000);
      expect(caps.warnMonthMicroUsd, 12000000);
    });

    test('allow a call that lands exactly on a cap', () {
      expect(decide(worst: 50000), SpendDecision.allowed);
      expect(decide(today: 749000), SpendDecision.allowed);
      expect(decide(month: 14999000), SpendDecision.allowed);
    });

    test('stop one micro USD above each cap', () {
      expect(decide(worst: 50001), SpendDecision.overPerCallCap);
      expect(decide(today: 749001), SpendDecision.overDailyCap);
      expect(decide(month: 14999001), SpendDecision.overMonthlyCap);
    });

    test('refuse impossible ledger numbers', () {
      expect(() => decide(today: -1), throwsArgumentError);
      expect(() => decide(month: -1), throwsArgumentError);
      expect(() => decide(worst: -1), throwsArgumentError);
    });

    test('a repository variable can lower a cap and never raise it', () {
      final lowered = caps.loweredBy(
        perCallMicroUsd: 20000,
        perDayMicroUsd: 100000,
      );
      expect(lowered.perCallMicroUsd, 20000);
      expect(lowered.perDayMicroUsd, 100000);
      final raised = caps.loweredBy(
        perCallMicroUsd: 9000000,
        perDayMicroUsd: 9000000,
        perMonthMicroUsd: 90000000,
        warnMonthMicroUsd: 90000000,
      );
      expect(raised, caps);
      expect(caps.loweredBy(perMonthMicroUsd: 0).perMonthMicroUsd, 0);
      expect(() => caps.loweredBy(perDayMicroUsd: -1), throwsArgumentError);
    });

    test('report when the month reaches the warning line', () {
      expect(caps.isAtWarning(11999999), isFalse);
      expect(caps.isAtWarning(12000000), isTrue);
      expect(caps.isAtHardStop(14999999), isFalse);
      expect(caps.isAtHardStop(15000000), isTrue);
    });
  });

  group('Neurons', () {
    const scout = NeuronPricing(
      neuronsPerMillionInput: 24545,
      neuronsPerMillionOutput: 77273,
    );

    test('round up and never touch floating point', () {
      expect(scout.neuronsFor(inputTokens: 0, outputTokens: 0), 0);
      expect(scout.neuronsFor(inputTokens: 1, outputTokens: 0), 1);
      expect(scout.neuronsFor(inputTokens: 1000000, outputTokens: 0), 24545);
      expect(scout.neuronsFor(inputTokens: 4000, outputTokens: 1000), 176);
      expect(
        () => scout.neuronsFor(inputTokens: -1, outputTokens: 0),
        throwsArgumentError,
      );
    });

    test('stop before the soft cap is crossed', () {
      const caps = NeuronBudgetCaps.standard;
      expect(caps.softStopNeurons, 8000);
      expect(caps.dailyFreeQuotaNeurons, 10000);
      expect(caps.allows(usedToday: 7900, worstCase: 100), isTrue);
      expect(caps.allows(usedToday: 7900, worstCase: 101), isFalse);
      expect(
        () => caps.allows(usedToday: -1, worstCase: 1),
        throwsArgumentError,
      );
    });
  });

  test('micro USD print as dollars without rounding away spend', () {
    expect(formatMicroUsd(0), '\$0.000000');
    expect(formatMicroUsd(24000), '\$0.024000');
    expect(formatMicroUsd(15000000), '\$15.000000');
    expect(formatMicroUsd(1), '\$0.000001');
    expect(formatMicroUsd(-24000), '-\$0.024000');
  });
}
