import 'dart:math' as math;

import 'package:meta/meta.dart';

/// What the budget guard decided about a call that has not been sent.
enum SpendDecision {
  /// The call fits under every cap.
  allowed('allowed'),

  /// The call alone could cost more than the per-call cap.
  overPerCallCap('over_per_call_cap'),

  /// The call could push the UTC day over its cap.
  overDailyCap('over_daily_cap'),

  /// The call could push the UTC month over its cap.
  overMonthlyCap('over_monthly_cap');

  const SpendDecision(this.wire);

  /// The name used in logs and run records.
  final String wire;
}

/// The Gemini spending caps, in whole micro USD.
@immutable
final class SpendCaps {
  /// Creates a set of caps.
  const SpendCaps({
    required this.perCallMicroUsd,
    required this.perDayMicroUsd,
    required this.perMonthMicroUsd,
    required this.warnMonthMicroUsd,
  });

  /// The approved caps: 0.05 USD a call, 0.75 USD a day, and 15 USD a month,
  /// with a warning at 12 USD. Raising one needs a decision record.
  static const standard = SpendCaps(
    perCallMicroUsd: 50000,
    perDayMicroUsd: 750000,
    perMonthMicroUsd: 15000000,
    warnMonthMicroUsd: 12000000,
  );

  /// The most one call may cost.
  final int perCallMicroUsd;

  /// The most one UTC day may cost.
  final int perDayMicroUsd;

  /// The most one UTC calendar month may cost.
  final int perMonthMicroUsd;

  /// The monthly total that opens a warning.
  final int warnMonthMicroUsd;

  /// Decides whether a call may be sent, assuming it costs [worstCaseMicroUsd].
  SpendDecision decide({
    required int spentTodayMicroUsd,
    required int spentThisMonthMicroUsd,
    required int worstCaseMicroUsd,
  }) {
    _checkNotNegative('spentTodayMicroUsd', spentTodayMicroUsd);
    _checkNotNegative('spentThisMonthMicroUsd', spentThisMonthMicroUsd);
    _checkNotNegative('worstCaseMicroUsd', worstCaseMicroUsd);
    if (worstCaseMicroUsd > perCallMicroUsd) {
      return SpendDecision.overPerCallCap;
    }
    if (spentThisMonthMicroUsd + worstCaseMicroUsd > perMonthMicroUsd) {
      return SpendDecision.overMonthlyCap;
    }
    if (spentTodayMicroUsd + worstCaseMicroUsd > perDayMicroUsd) {
      return SpendDecision.overDailyCap;
    }
    return SpendDecision.allowed;
  }

  /// Returns caps that are the lower of these and the given values.
  ///
  /// The settings file and the repository variables go through here, so a
  /// mistyped or hostile value can stop spending but can never raise a cap.
  SpendCaps loweredBy({
    int? perCallMicroUsd,
    int? perDayMicroUsd,
    int? perMonthMicroUsd,
    int? warnMonthMicroUsd,
  }) {
    int lower(String name, int current, int? requested) {
      if (requested == null) return current;
      _checkNotNegative(name, requested);
      return math.min(current, requested);
    }

    return SpendCaps(
      perCallMicroUsd: lower(
        'perCallMicroUsd',
        this.perCallMicroUsd,
        perCallMicroUsd,
      ),
      perDayMicroUsd: lower(
        'perDayMicroUsd',
        this.perDayMicroUsd,
        perDayMicroUsd,
      ),
      perMonthMicroUsd: lower(
        'perMonthMicroUsd',
        this.perMonthMicroUsd,
        perMonthMicroUsd,
      ),
      warnMonthMicroUsd: lower(
        'warnMonthMicroUsd',
        this.warnMonthMicroUsd,
        warnMonthMicroUsd,
      ),
    );
  }

  /// Whether the month's total has reached the warning line.
  bool isAtWarning(int spentThisMonthMicroUsd) =>
      spentThisMonthMicroUsd >= warnMonthMicroUsd;

  /// Whether the month's total has reached the hard stop.
  bool isAtHardStop(int spentThisMonthMicroUsd) =>
      spentThisMonthMicroUsd >= perMonthMicroUsd;

  @override
  bool operator ==(Object other) =>
      other is SpendCaps &&
      other.perCallMicroUsd == perCallMicroUsd &&
      other.perDayMicroUsd == perDayMicroUsd &&
      other.perMonthMicroUsd == perMonthMicroUsd &&
      other.warnMonthMicroUsd == warnMonthMicroUsd;

  @override
  int get hashCode => Object.hash(
    perCallMicroUsd,
    perDayMicroUsd,
    perMonthMicroUsd,
    warnMonthMicroUsd,
  );
}

/// What Cloudflare Workers AI charges for a model, in whole Neurons.
@immutable
final class NeuronPricing {
  /// Creates a price list.
  const NeuronPricing({
    required this.neuronsPerMillionInput,
    required this.neuronsPerMillionOutput,
  });

  /// Neurons for one million input tokens.
  final int neuronsPerMillionInput;

  /// Neurons for one million output tokens.
  final int neuronsPerMillionOutput;

  /// The Neurons used by a call, rounded up.
  int neuronsFor({required int inputTokens, required int outputTokens}) {
    _checkNotNegative('inputTokens', inputTokens);
    _checkNotNegative('outputTokens', outputTokens);
    return (inputTokens * neuronsPerMillionInput +
            outputTokens * neuronsPerMillionOutput +
            999999) ~/
        1000000;
  }
}

/// The daily Workers AI budget.
@immutable
final class NeuronBudgetCaps {
  /// Creates a budget.
  const NeuronBudgetCaps({
    required this.softStopNeurons,
    required this.dailyFreeQuotaNeurons,
  });

  /// Stop at 8,000 of the 10,000 free Neurons that Cloudflare gives each day.
  static const standard = NeuronBudgetCaps(
    softStopNeurons: 8000,
    dailyFreeQuotaNeurons: 10000,
  );

  /// Where Chairside stops itself.
  final int softStopNeurons;

  /// Where Cloudflare stops everyone.
  final int dailyFreeQuotaNeurons;

  /// Whether a call that could use [worstCase] Neurons may be sent.
  bool allows({required int usedToday, required int worstCase}) {
    _checkNotNegative('usedToday', usedToday);
    _checkNotNegative('worstCase', worstCase);
    return usedToday + worstCase <= softStopNeurons;
  }
}

void _checkNotNegative(String name, int value) {
  if (value < 0) throw ArgumentError('$name must not be negative: $value.');
}
