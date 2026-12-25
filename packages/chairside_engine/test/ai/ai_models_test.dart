import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/repository.dart';

void main() {
  final committed = File('${repositoryRoot()}/config/ai_models.json')
      .readAsStringSync();

  /// The committed settings with [value] at [path], or without that setting.
  AiModels changed(String path, [Object? value]) {
    final json = jsonDecode(committed) as Map<String, Object?>;
    final steps = path.split('.');
    var place = json;
    for (final step in steps.take(steps.length - 1)) {
      place = place[step]! as Map<String, Object?>;
    }
    expect(place, contains(steps.last));
    if (value == null) {
      place.remove(steps.last);
    } else {
      place[steps.last] = value;
    }
    return AiModels.parse(jsonEncode(json));
  }

  test('readers can be told the name of every model in use', () {
    final models = AiModels.parse(committed);
    expect(
      modelNames.keys,
      unorderedEquals({
        models.triage.modelId,
        models.draft.modelId,
        for (final role in [models.quoteAuditor, models.editorialAuditor])
          for (final model in role.models) model.modelId,
      }),
    );
  });

  test('the committed settings are the ones in the plan', () {
    final models = AiModels.parse(committed);
    expect(models.triage.modelId, 'gemini-helium');
    expect(models.triage.thinkingLevel, 'low');
    expect(models.triage.maxOutputTokens, 1600);
    expect(models.triage.dailyCallCap, 40);
    expect(models.draft.thinkingLevel, 'low');
    expect(models.draft.maxOutputTokens, 4000);
    expect(models.draft.dailyCallCap, 13);
    expect(
      geminiCostFor(
        usage: null,
        estimatedMaxInputTokens: estimateMaxInputTokens(24000),
        maxOutputTokens: models.draft.maxOutputTokens,
        pricing: models.draft.pricing,
      ).costMicroUsd,
      lessThanOrEqualTo(models.caps.perCallMicroUsd),
    );
    expect(models.draft.pricing.microUsdPerMillionInput, 1500000);
    expect(models.draft.pricing.microUsdPerMillionOutputAndThought, 7500000);
    expect(models.caps, SpendCaps.standard);
    expect(models.neurons.softStopNeurons, 8000);

    final quotes = models.quoteAuditor;
    expect(quotes.stage, 'audit_quotes');
    expect(quotes.maxOutputTokens, 2400);
    expect(quotes.dailyCallCap, 8);
    expect(
      quotes.models.first.modelId,
      '@cf/meta/llama-4-scout-17b-16e-instruct',
    );
    expect(quotes.models.first.pricing.neuronsPerMillionInput, 24545);
    expect(quotes.models.first.style, AnswerFormatStyle.jsonSchema);
    expect(
      quotes.models.last.modelId,
      '@cf/meta/llama-3.3-70b-instruct-fp8-fast',
    );
    expect(quotes.models.last.pricing.neuronsPerMillionOutput, 204805);

    final editorial = models.editorialAuditor;
    expect(editorial.maxOutputTokens, 1200);
    expect(editorial.models.first.style, AnswerFormatStyle.guidedJson);
    expect(editorial.models.last.style, AnswerFormatStyle.chatCompletion);
    expect(editorial.models.last.pricing.neuronsPerMillionInput, 18182);
  });

  test('the drafter and the two auditors come from three model families', () {
    final models = AiModels.parse(committed);
    final makers = {
      models.draft.modelId.split('-').first,
      models.quoteAuditor.models.first.modelId.split('/')[1],
      models.editorialAuditor.models.first.modelId.split('/')[1],
    };
    expect(makers, {'gemini', 'meta', 'mistralai'});
  });

  test('settings can lower a spending cap and never raise it', () {
    for (final (name, cap) in <(String, int Function(SpendCaps caps))>[
      ('per_call_hard_stop_micro_usd', (caps) => caps.perCallMicroUsd),
      ('daily_hard_stop_micro_usd', (caps) => caps.perDayMicroUsd),
      ('monthly_hard_stop_micro_usd', (caps) => caps.perMonthMicroUsd),
      ('monthly_warn_micro_usd', (caps) => caps.warnMonthMicroUsd),
    ]) {
      int after(int microUsd) =>
          cap(changed('gemini_spend_caps_micro_usd.$name', microUsd).caps);
      expect(after(100), 100, reason: name);
      expect(after(99000000), cap(SpendCaps.standard), reason: name);
    }
    expect(
      changed(
        'cloudflare_neuron_budget.daily_soft_stop_neurons',
        9999,
      ).neurons.softStopNeurons,
      NeuronBudgetCaps.standard.softStopNeurons,
    );
  });

  group('refuses to start when', () {
    for (final (name, path, value) in <(String, String, Object?)>[
      ('storage is on', 'roles.draft.store', true),
      (
        'the address is another one',
        'roles.draft.endpoint',
        'https://example.org/',
      ),
      ('thinking has no limit', 'roles.draft.thinking_level', 'high'),
      (
        'an answer could be longer than planned',
        'roles.draft.max_output_tokens',
        4001,
      ),
      ('a price is missing', 'roles.triage.price_micro_usd_per_1m_input', null),
      ('an auditor would improvise', 'roles.audit_quotes.temperature', 0.7),
      (
        'an auditor has no fallback',
        'roles.audit_quotes.fallback_model_id',
        null,
      ),
      (
        'an answer format is unknown',
        'roles.audit_quotes.answer_format',
        'prose',
      ),
    ]) {
      test(name, () {
        expect(
          () => changed(path, value),
          throwsA(isA<EditionFormatException>()),
        );
      });
    }

    test('the file is not valid JSON', () {
      for (final text in ['', '{not json', '[]']) {
        expect(
          () => AiModels.parse(text),
          throwsA(isA<EditionFormatException>()),
          reason: text,
        );
      }
    });
  });
}
