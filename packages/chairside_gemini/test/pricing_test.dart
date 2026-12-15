import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:test/test.dart';

Map<String, Object?> _config({Object? discount = 0.5, num cheapInput = 0.25}) =>
    {
      'pricing': {
        'checked_on': '2026-12-15',
        'verified': false,
        'batch_discount': discount,
        'models': {
          'cheap': <String, Object?>{
            'input_usd_per_million': cheapInput,
            'output_usd_per_million': 1.5,
          },
        },
        'fallback': {'input_usd_per_million': 4, 'output_usd_per_million': 18},
      },
    };

void main() {
  test('parses the table', () {
    final table = PriceTable.fromJson(_config());
    expect(table.models, ['cheap']);
    expect(table.knows('cheap'), isTrue);
    expect(table.knows('models/cheap'), isTrue);
    expect(table.knows('other'), isFalse);
    expect(table.batchDiscount, 0.5);
    expect(table.verified, isFalse);
    expect(table.checkedOn, '2026-12-15');
  });

  test('costs a call in micro-dollars, rounded up', () {
    final table = PriceTable.fromJson(_config());
    const usage = TokenUsage(
      promptTokens: 1000,
      outputTokens: 100,
      thinkingTokens: 100,
    );
    // 1000 * 0.25 + 200 * 1.5 = 550 micro-dollars.
    expect(table.costMicros('cheap', usage), 550);
    expect(table.costMicros('cheap', usage, batch: true), 275);
    // One token at 0.25 rounds up to 1.
    expect(
      table.costMicros(
        'cheap',
        const TokenUsage(promptTokens: 1, outputTokens: 0),
      ),
      1,
    );
  });

  test('prices unknown models at the fallback', () {
    final table = PriceTable.fromJson(_config());
    const usage = TokenUsage(promptTokens: 1000, outputTokens: 1000);
    expect(table.costMicros('unknown-model', usage), 22000);
  });

  test('bills cached prompt tokens at the full input price', () {
    final table = PriceTable.fromJson(_config());
    const usage = TokenUsage(
      promptTokens: 1000,
      outputTokens: 0,
      cachedPromptTokens: 1000,
    );
    expect(table.costMicros('cheap', usage), 250);
  });

  test('rejects bad config', () {
    expect(() => PriceTable.fromJson({}), throwsFormatException);
    expect(
      () => PriceTable.fromJson(_config(discount: 'half')),
      throwsFormatException,
    );
    expect(
      () => PriceTable.fromJson(_config(discount: 1)),
      throwsArgumentError,
    );
    expect(
      () => PriceTable.fromJson(_config(cheapInput: -1)),
      throwsFormatException,
    );
  });
}
