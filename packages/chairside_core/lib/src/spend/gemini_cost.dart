import 'dart:math' as math;

import 'package:meta/meta.dart';

/// The most tokens one call may report before the number is treated as broken.
///
/// The limit is far above any real call. Its job is to keep every product in
/// the cost formula inside a 64-bit integer.
const maxTokensPerCall = 10000000;

const _maxPrice = 1000000000;
const _million = 1000000;

/// What the Gemini API charges, in whole micro USD per million tokens.
@immutable
final class GeminiPricing {
  /// Creates a price list.
  const GeminiPricing({
    required this.microUsdPerMillionInput,
    required this.microUsdPerMillionOutputAndThought,
  });

  /// The price of one million input tokens.
  final int microUsdPerMillionInput;

  /// The price of one million output tokens, which includes thinking tokens.
  final int microUsdPerMillionOutputAndThought;

  /// Published Gemini Helium prices, checked on 2026-12-23 at
  /// https://aistudio.google.com/docs/pricing.
  static const helium = GeminiPricing(
    microUsdPerMillionInput: 1500000,
    microUsdPerMillionOutputAndThought: 7500000,
  );
}

/// The exact cost of a call in micro USD, rounded up.
///
/// One US dollar is 1,000,000 micro USD. At Gemini Helium prices this equals
/// `(input * 15 + output * 75 + 9) ~/ 10`. There is no floating point here, so
/// a month of small calls cannot drift.
int calculateGeminiCostMicroUsd({
  required int inputTokens,
  required int billableOutputTokens,
  GeminiPricing pricing = GeminiPricing.helium,
}) {
  _checkRange('inputTokens', inputTokens, maxTokensPerCall);
  _checkRange('billableOutputTokens', billableOutputTokens, maxTokensPerCall);
  _checkRange('input price', pricing.microUsdPerMillionInput, _maxPrice);
  _checkRange(
    'output price',
    pricing.microUsdPerMillionOutputAndThought,
    _maxPrice,
  );
  return _ceilDivide(
    inputTokens * pricing.microUsdPerMillionInput +
        billableOutputTokens * pricing.microUsdPerMillionOutputAndThought,
    _million,
  );
}

/// The most input tokens that [requestUtf8Bytes] could turn into.
///
/// Real text runs at three to four bytes a token. Assuming two keeps the
/// estimate above the real count.
int estimateMaxInputTokens(int requestUtf8Bytes) {
  _checkRange('requestUtf8Bytes', requestUtf8Bytes, maxTokensPerCall);
  return _ceilDivide(requestUtf8Bytes, 2);
}

/// The most that a call could cost, worked out before it is sent.
///
/// The whole request body counts as input, and the full [maxOutputTokens]
/// ceiling counts as output and thinking.
int estimateMaxGeminiCostMicroUsd({
  required int requestUtf8Bytes,
  required int maxOutputTokens,
  GeminiPricing pricing = GeminiPricing.helium,
}) => calculateGeminiCostMicroUsd(
  inputTokens: estimateMaxInputTokens(requestUtf8Bytes),
  billableOutputTokens: maxOutputTokens,
  pricing: pricing,
);

/// The token counts Google reports for one call. Any of them may be missing.
@immutable
final class GeminiUsage {
  /// Creates a usage report.
  const GeminiUsage({
    this.totalInputTokens,
    this.totalOutputTokens,
    this.totalThoughtTokens,
    this.totalTokens,
  });

  /// Reads the `usage` object of a response.
  ///
  /// Returns null when the object is missing, empty, or holds anything that is
  /// not a believable count. The caller then charges the worst case.
  static GeminiUsage? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final counts = [
      json['total_input_tokens'],
      json['total_output_tokens'],
      json['total_thought_tokens'],
      json['total_tokens'],
    ];
    if (counts.every((count) => count == null)) return null;
    for (final count in counts) {
      if (count == null) continue;
      if (count is! int || count < 0 || count > maxTokensPerCall) return null;
    }
    return GeminiUsage(
      totalInputTokens: counts[0] as int?,
      totalOutputTokens: counts[1] as int?,
      totalThoughtTokens: counts[2] as int?,
      totalTokens: counts[3] as int?,
    );
  }

  /// Tokens in the prompt and input.
  final int? totalInputTokens;

  /// Tokens in the visible answer.
  final int? totalOutputTokens;

  /// Tokens the model spent thinking, billed as output.
  final int? totalThoughtTokens;

  /// Every token in the call.
  final int? totalTokens;

  /// Output and thinking tokens to charge for.
  ///
  /// This takes the larger of the two counts Google reports separately and
  /// whatever the total implies, so thinking is never undercounted.
  int billableOutputTokens({required int estimatedMaxInputTokens}) {
    final input = totalInputTokens ?? estimatedMaxInputTokens;
    final explicit = (totalOutputTokens ?? 0) + (totalThoughtTokens ?? 0);
    final total = totalTokens ?? 0;
    final implied = total > input ? total - input : 0;
    return math.max(explicit, implied);
  }
}

/// One line for the spend ledger.
@immutable
final class GeminiCharge {
  /// Creates a charge.
  const GeminiCharge({
    required this.inputTokens,
    required this.outputTokens,
    required this.thoughtTokens,
    required this.billableOutputTokens,
    required this.costMicroUsd,
  });

  /// Input tokens charged.
  final int inputTokens;

  /// Visible output tokens reported.
  final int outputTokens;

  /// Thinking tokens reported.
  final int thoughtTokens;

  /// Output and thinking tokens charged.
  final int billableOutputTokens;

  /// The cost in micro USD, rounded up.
  final int costMicroUsd;
}

/// Works out what to record for a finished call.
///
/// When Google returned no readable [usage], the call is charged at its worst
/// case, because it may have run and been billed.
GeminiCharge geminiCostFor({
  required GeminiUsage? usage,
  required int estimatedMaxInputTokens,
  required int maxOutputTokens,
  GeminiPricing pricing = GeminiPricing.helium,
}) {
  final input = usage?.totalInputTokens ?? estimatedMaxInputTokens;
  final billable =
      usage?.billableOutputTokens(
        estimatedMaxInputTokens: estimatedMaxInputTokens,
      ) ??
      maxOutputTokens;
  return GeminiCharge(
    inputTokens: input,
    outputTokens: usage?.totalOutputTokens ?? 0,
    thoughtTokens: usage?.totalThoughtTokens ?? 0,
    billableOutputTokens: billable,
    costMicroUsd: calculateGeminiCostMicroUsd(
      inputTokens: input,
      billableOutputTokens: billable,
      pricing: pricing,
    ),
  );
}

/// Writes micro USD as dollars with all six decimal places.
String formatMicroUsd(int microUsd) {
  final sign = microUsd < 0 ? '-' : '';
  final amount = microUsd.abs();
  final fraction = (amount % _million).toString().padLeft(6, '0');
  return '$sign\$${amount ~/ _million}.$fraction';
}

int _ceilDivide(int value, int divisor) => (value + divisor - 1) ~/ divisor;

void _checkRange(String name, int value, int max) {
  if (value < 0 || value > max) {
    throw ArgumentError('$name must be from 0 to $max, not $value.');
  }
}
