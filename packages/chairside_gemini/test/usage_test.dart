import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:test/test.dart';

void main() {
  group('TokenUsage.fromUsageMetadata', () {
    test('reads every count', () {
      final usage = TokenUsage.fromUsageMetadata({
        'promptTokenCount': 120,
        'candidatesTokenCount': 40,
        'thoughtsTokenCount': 15,
        'cachedContentTokenCount': 100,
        'totalTokenCount': 175,
      });
      expect(usage.promptTokens, 120);
      expect(usage.outputTokens, 40);
      expect(usage.thinkingTokens, 15);
      expect(usage.cachedPromptTokens, 100);
      expect(usage.billedOutputTokens, 55);
    });

    test('treats missing counts as zero', () {
      expect(TokenUsage.fromUsageMetadata({}), TokenUsage.zero);
    });

    test('rejects negative or non-integer counts', () {
      expect(
        () => TokenUsage.fromUsageMetadata({'promptTokenCount': -1}),
        throwsFormatException,
      );
      expect(
        () => TokenUsage.fromUsageMetadata({'candidatesTokenCount': '12'}),
        throwsFormatException,
      );
      expect(
        () => TokenUsage.fromUsageMetadata({'thoughtsTokenCount': 1.5}),
        throwsFormatException,
      );
    });
  });

  test('adds usages and serializes them', () {
    const a = TokenUsage(promptTokens: 1, outputTokens: 2, thinkingTokens: 3);
    const b = TokenUsage(
      promptTokens: 10,
      outputTokens: 20,
      cachedPromptTokens: 5,
    );
    final sum = a + b;
    expect(
      sum,
      const TokenUsage(
        promptTokens: 11,
        outputTokens: 22,
        thinkingTokens: 3,
        cachedPromptTokens: 5,
      ),
    );
    expect(sum.toJson(), {
      'prompt_tokens': 11,
      'output_tokens': 22,
      'thinking_tokens': 3,
      'cached_prompt_tokens': 5,
    });
    expect(sum.hashCode, (a + b).hashCode);
  });
}
