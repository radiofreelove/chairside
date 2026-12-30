import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  test('computes exact integer ceiling micro_usd formulas including post-Jan-2027 TTS', () {
    expect(SpendCalculator.flashLiteMicroUsd(1000, 100), equals(550));
    expect(SpendCalculator.flashLiteMicroUsd(1, 0), equals(1));
    expect(SpendCalculator.heliumMicroUsd(1000, 100), equals(2250));
    expect(SpendCalculator.neonMicroUsd(1000, 100), equals(4500));
    expect(
      SpendCalculator.flashTtsMicroUsd(200, 120),
      equals(200 + 120 * 25 * 18),
    );
    expect(
      SpendCalculator.reconcileBillableOutput(
        inTokens: 500,
        outTokens: 100,
        thoughtTokens: 50,
        totalTokens: 700,
      ),
      equals(200),
    );
  });

  test('enforces per-call, daily, warn, and monthly hard caps', () {
    final ok = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 25000,
      currentDailyMicroUsd: 100000,
      currentMonthlyMicroUsd: 1000000,
      perCallCapMicroUsd: SpendCalculator.perCallTextHardStopMicroUsd,
    );
    expect(ok.allowed, isTrue);
    expect(ok.warningTriggered, isFalse);

    final warn = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 25000,
      currentDailyMicroUsd: 100000,
      currentMonthlyMicroUsd: 12000000,
      perCallCapMicroUsd: SpendCalculator.perCallTextHardStopMicroUsd,
    );
    expect(warn.allowed, isTrue);
    expect(warn.warningTriggered, isTrue);

    final blockedDaily = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 40000,
      currentDailyMicroUsd: 720000,
      currentMonthlyMicroUsd: 1000000,
      perCallCapMicroUsd: SpendCalculator.perCallTextHardStopMicroUsd,
    );
    expect(blockedDaily.allowed, isFalse);

    final blockedBootstrap = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 120000,
      currentDailyMicroUsd: 720000,
      currentMonthlyMicroUsd: 1000000,
      perCallCapMicroUsd: SpendCalculator.perCallTtsHardStopMicroUsd,
      isBootstrapDay: true,
    );
    expect(blockedBootstrap.allowed, isTrue);

    final blockedMonthly = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 25000,
      currentDailyMicroUsd: 0,
      currentMonthlyMicroUsd: 14990000,
      perCallCapMicroUsd: SpendCalculator.perCallTextHardStopMicroUsd,
    );
    expect(blockedMonthly.allowed, isFalse);

    final loweredBootstrap = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 100000,
      currentDailyMicroUsd: 150000,
      currentMonthlyMicroUsd: 1000000,
      perCallCapMicroUsd: SpendCalculator.perCallTtsHardStopMicroUsd,
      dailyHardCap: 200000,
      isBootstrapDay: true,
    );
    expect(loweredBootstrap.allowed, isFalse);

    final steadyStateBootstrap = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 120000,
      currentDailyMicroUsd: 720000,
      currentMonthlyMicroUsd: 1000000,
      perCallCapMicroUsd: SpendCalculator.perCallTtsHardStopMicroUsd,
      dailyHardCap: 560000,
      isBootstrapDay: true,
    );
    expect(steadyStateBootstrap.allowed, isTrue);

    final steadyStateNonBootstrap = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 120000,
      currentDailyMicroUsd: 500000,
      currentMonthlyMicroUsd: 1000000,
      perCallCapMicroUsd: SpendCalculator.perCallTtsHardStopMicroUsd,
      dailyHardCap: 560000,
      isBootstrapDay: false,
    );
    expect(steadyStateNonBootstrap.allowed, isFalse);

    final loweredCapUnderThreshold = SpendCalculator.evaluateReservation(
      reservedMicroUsd: 100000,
      currentDailyMicroUsd: 350000,
      currentMonthlyMicroUsd: 1000000,
      perCallCapMicroUsd: SpendCalculator.perCallTtsHardStopMicroUsd,
      dailyHardCap: 400000,
      isBootstrapDay: true,
    );
    expect(loweredCapUnderThreshold.allowed, isFalse);
  });
}
