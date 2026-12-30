import 'dart:math' as math;

/// Result of a pre-debit budget gate check.
final class SpendCheckResult {
  /// Creates a spend check result.
  const SpendCheckResult({
    required this.allowed,
    required this.reservedMicroUsd,
    required this.warningTriggered,
    this.reason,
  });

  /// Whether the Gemini call is permitted to run.
  final bool allowed;

  /// Worst-case reservation in `micro_usd` (`1e-6` USD).
  final int reservedMicroUsd;

  /// Whether monthly spend crossed the warning threshold.
  final bool warningTriggered;

  /// Blocking reason when [allowed] is `false`.
  final String? reason;
}

/// Zero-float integer `micro_usd` pricing calculator and budget gate.
abstract final class SpendCalculator {
  /// Steady-state daily hard cap (`USD 0.75`).
  static const int dailyHardStopMicroUsd = 750000;

  /// Bootstrap-day hard cap (`USD 2.00`).
  static const int bootstrapDayHardStopMicroUsd = 2000000;

  /// Minimum configured daily hard cap eligible to unlock the bootstrap-day allowance (`USD 0.48`).
  static const int bootstrapEligibleMinDailyCapMicroUsd = 480000;

  /// Monthly warning threshold (`USD 12.00`).
  static const int monthlyWarnMicroUsd = 12000000;

  /// Monthly hard stop (`USD 15.00`).
  static const int monthlyHardStopMicroUsd = 15000000;

  /// Per-call ceiling for drafting and triage text calls (`USD 0.05`).
  static const int perCallTextHardStopMicroUsd = 50000;

  /// Per-call ceiling for auditor calls (`USD 0.12`).
  static const int perCallAuditorHardStopMicroUsd = 120000;

  /// Per-call ceiling for TTS audio calls (`USD 0.15`).
  static const int perCallTtsHardStopMicroUsd = 150000;

  /// Maximum TTS clips synthesized in a single run.
  static const int maxTtsClipsPerRun = 12;

  /// Integer ceiling cost for `gemini-3.5-flash-lite` (`USD 0.30/1M in, USD 2.50/1M out`).
  static int flashLiteMicroUsd(int inTok, int billableOut) {
    if (inTok < 0 || billableOut < 0) {
      throw ArgumentError('Token counts must be non-negative.');
    }
    return ((inTok * 3) + (billableOut * 25) + 9) ~/ 10;
  }

  /// Integer ceiling cost for `gemini-helium` (`USD 1.50/1M in, USD 7.50/1M out`).
  static int heliumMicroUsd(int inTok, int billableOut) {
    if (inTok < 0 || billableOut < 0) {
      throw ArgumentError('Token counts must be non-negative.');
    }
    return ((inTok * 15) + (billableOut * 75) + 9) ~/ 10;
  }

  /// Integer ceiling cost for `gemini-4-neon` (`USD 3.00/1M in, USD 15.00/1M out`).
  static int neonMicroUsd(int inTok, int billableOut) {
    if (inTok < 0 || billableOut < 0) {
      throw ArgumentError('Token counts must be non-negative.');
    }
    return (inTok * 3) + (billableOut * 15);
  }

  /// Integer cost for `gemini-3.8-flash-tts` at post-2027-01-01 rates.
  ///
  /// Uses USD 1.00/1M text input and USD 18.00/1M audio output at 25 tok/sec.
  static int flashTtsMicroUsd(int textInTok, int audioSeconds) {
    if (textInTok < 0 || audioSeconds < 0) {
      throw ArgumentError('Token and duration counts must be non-negative.');
    }
    return textInTok + (audioSeconds * 25 * 18);
  }

  /// Integer cost for `gemini-3.8-flash-tts` from actual reported tokens.
  ///
  /// Uses USD 1.00/1M text input and USD 18.00/1M audio output tokens.
  static int flashTtsTokensMicroUsd(int textInTok, int audioOutTok) {
    if (textInTok < 0 || audioOutTok < 0) {
      throw ArgumentError('Token counts must be non-negative.');
    }
    return textInTok + (audioOutTok * 18);
  }

  /// Computes billable output tokens defensively so hidden thought tokens count.
  static int reconcileBillableOutput({
    required int inTokens,
    required int outTokens,
    required int thoughtTokens,
    required int totalTokens,
  }) {
    final explicitSum = outTokens + thoughtTokens;
    final residual = totalTokens - inTokens;
    return math.max(0, math.max(explicitSum, residual));
  }

  /// Computes integer ceiling cost for any configured [modelId].
  static int costForModel({
    required String modelId,
    required int inputTokens,
    required int billableOutputTokens,
    int audioSeconds = 0,
  }) {
    return switch (modelId) {
      'gemini-3.5-flash-lite' => flashLiteMicroUsd(
        inputTokens,
        billableOutputTokens,
      ),
      'gemini-helium' => heliumMicroUsd(inputTokens, billableOutputTokens),
      'gemini-4-neon' => neonMicroUsd(inputTokens, billableOutputTokens),
      'gemini-3.8-flash-tts' => flashTtsMicroUsd(inputTokens, audioSeconds),
      _ => throw ArgumentError('Unsupported Gemini model ID: $modelId'),
    };
  }

  /// Evaluates per-call, daily, and monthly ceilings before issuing an HTTP call.
  static SpendCheckResult evaluateReservation({
    required int reservedMicroUsd,
    required int currentDailyMicroUsd,
    required int currentMonthlyMicroUsd,
    required int perCallCapMicroUsd,
    bool isBootstrapDay = false,
    int monthlyWarnThreshold = monthlyWarnMicroUsd,
    int monthlyHardCap = monthlyHardStopMicroUsd,
    int dailyHardCap = dailyHardStopMicroUsd,
  }) {
    final effectiveDailyCap = isBootstrapDay
        ? (dailyHardCap >= bootstrapEligibleMinDailyCapMicroUsd
              ? math.max(dailyHardCap, bootstrapDayHardStopMicroUsd)
              : math.min(dailyHardCap, bootstrapDayHardStopMicroUsd))
        : dailyHardCap;
    if (reservedMicroUsd <= 0) {
      return const SpendCheckResult(
        allowed: false,
        reservedMicroUsd: 0,
        warningTriggered: false,
        reason: 'Reservation must be strictly positive.',
      );
    }
    if (reservedMicroUsd > perCallCapMicroUsd) {
      return SpendCheckResult(
        allowed: false,
        reservedMicroUsd: reservedMicroUsd,
        warningTriggered: false,
        reason:
            'Per-call reservation $reservedMicroUsd exceeds $perCallCapMicroUsd.',
      );
    }
    if (currentDailyMicroUsd + reservedMicroUsd > effectiveDailyCap) {
      return SpendCheckResult(
        allowed: false,
        reservedMicroUsd: reservedMicroUsd,
        warningTriggered: false,
        reason: 'Daily spend cap $effectiveDailyCap would be exceeded.',
      );
    }
    if (currentMonthlyMicroUsd + reservedMicroUsd > monthlyHardCap) {
      return SpendCheckResult(
        allowed: false,
        reservedMicroUsd: reservedMicroUsd,
        warningTriggered: true,
        reason: 'Monthly spend cap $monthlyHardCap would be exceeded.',
      );
    }
    final warn =
        currentMonthlyMicroUsd + reservedMicroUsd >= monthlyWarnThreshold;
    return SpendCheckResult(
      allowed: true,
      reservedMicroUsd: reservedMicroUsd,
      warningTriggered: warn,
    );
  }
}
