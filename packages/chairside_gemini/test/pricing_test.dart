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

  test('costs a call in micro-dollars, rounded up without float drift', () {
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

    // 100 * 0.14 * 0.5 = 7.0 exactly (float 0.14 * 100 * 0.5 would drift > 7).
    final exactTable = PriceTable.fromJson(_config(cheapInput: 0.14));
    expect(
      exactTable.costMicros(
        'cheap',
        const TokenUsage(promptTokens: 100, outputTokens: 0),
        batch: true,
      ),
      7,
    );
  });

  test(
    'prices unknown models at the fallback unless modelVersion is known',
    () {
      final table = PriceTable.fromJson(_config());
      const usage = TokenUsage(promptTokens: 1000, outputTokens: 1000);
      expect(table.costMicros('unknown-model', usage), 22000);
      expect(
        table.costMicros('alias-latest', usage, modelVersion: 'cheap'),
        1750,
      );
      expect(
        table.costMicros('alias-latest', usage, modelVersion: 'still-unknown'),
        22000,
      );
    },
  );

  test('bills cached prompt tokens at the full input price', () {
    final table = PriceTable.fromJson(_config());
    const usage = TokenUsage(
      promptTokens: 1000,
      outputTokens: 0,
      cachedPromptTokens: 1000,
    );
    expect(table.costMicros('cheap', usage), 250);
  });

  test('config/gemini_models.json verifies every role model', () {
    final config = GeminiModelConfig.load('../../config/gemini_models.json');
    expect(config.pricing.verified, isTrue);
    for (final MapEntry(:key, :value) in config.roles.entries) {
      expect(config.pricing.knows(value), isTrue, reason: key);
      expect(value.endsWith('-latest'), isFalse, reason: key);
    }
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
