/// Token counts the Gemini API reports for one call, read from the
/// `usageMetadata` object of a `generateContent` response.
///
/// Thinking tokens are billed at the output rate, so [billedOutputTokens]
/// adds them to the visible output.
final class TokenUsage {
  const TokenUsage({
    required this.promptTokens,
    required this.outputTokens,
    this.thinkingTokens = 0,
    this.cachedPromptTokens = 0,
  }) : assert(promptTokens >= 0),
       assert(outputTokens >= 0),
       assert(thinkingTokens >= 0),
       assert(cachedPromptTokens >= 0);

  /// Reads a `usageMetadata` map. Missing counts are treated as zero;
  /// a count that is present but not a non-negative integer is an error.
  factory TokenUsage.fromUsageMetadata(Map<String, Object?> json) {
    return TokenUsage(
      promptTokens: _count(json, 'promptTokenCount'),
      outputTokens: _count(json, 'candidatesTokenCount'),
      thinkingTokens: _count(json, 'thoughtsTokenCount'),
      cachedPromptTokens: _count(json, 'cachedContentTokenCount'),
    );
  }

  /// A usage with every count at zero.
  static const TokenUsage zero = TokenUsage(promptTokens: 0, outputTokens: 0);

  /// Input tokens, including any served from a context cache.
  final int promptTokens;

  /// Visible output tokens across all candidates.
  final int outputTokens;

  /// Internal reasoning tokens, billed as output.
  final int thinkingTokens;

  /// The part of [promptTokens] served from a context cache.
  final int cachedPromptTokens;

  /// Output tokens as billed: visible output plus thinking.
  int get billedOutputTokens => outputTokens + thinkingTokens;

  /// Sum of two usages, for totals across several calls.
  TokenUsage operator +(TokenUsage other) => TokenUsage(
    promptTokens: promptTokens + other.promptTokens,
    outputTokens: outputTokens + other.outputTokens,
    thinkingTokens: thinkingTokens + other.thinkingTokens,
    cachedPromptTokens: cachedPromptTokens + other.cachedPromptTokens,
  );

  /// JSON form used in ledger lines.
  Map<String, int> toJson() => {
    'prompt_tokens': promptTokens,
    'output_tokens': outputTokens,
    'thinking_tokens': thinkingTokens,
    'cached_prompt_tokens': cachedPromptTokens,
  };

  @override
  bool operator ==(Object other) =>
      other is TokenUsage &&
      other.promptTokens == promptTokens &&
      other.outputTokens == outputTokens &&
      other.thinkingTokens == thinkingTokens &&
      other.cachedPromptTokens == cachedPromptTokens;

  @override
  int get hashCode => Object.hash(
    promptTokens,
    outputTokens,
    thinkingTokens,
    cachedPromptTokens,
  );

  @override
  String toString() =>
      'TokenUsage(prompt: $promptTokens, output: $outputTokens, '
      'thinking: $thinkingTokens, cached: $cachedPromptTokens)';

  static int _count(Map<String, Object?> json, String key) {
    final value = json[key];
    if (value == null) {
      return 0;
    }
    if (value is int && value >= 0) {
      return value;
    }
    throw FormatException('usageMetadata.$key must be a non-negative integer');
  }
}
