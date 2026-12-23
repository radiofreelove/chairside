import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

/// How a model on Workers AI is told which JSON to answer with.
enum AnswerFormatStyle {
  /// `response_format` with a bare JSON schema.
  jsonSchema('json_schema'),

  /// `guided_json` with a JSON schema.
  guidedJson('guided_json'),

  /// The chat completion form of `response_format`, with a named schema.
  chatCompletion('chat_completion');

  const AnswerFormatStyle(this.wire);

  /// The name in the settings.
  final String wire;

  /// Finds the style for [wire], or null when there is none.
  static AnswerFormatStyle? tryParse(String wire) =>
      values.where((style) => style.wire == wire).firstOrNull;
}

/// One stage that Gemini works on.
@immutable
final class GeminiRole {
  /// Creates a role.
  const GeminiRole({
    required this.modelId,
    required this.thinkingLevel,
    required this.maxOutputTokens,
    required this.dailyCallCap,
    required this.pricing,
  });

  factory GeminiRole._from(JsonObject json) {
    json
      ..constantText('provider', 'google_gemini')
      ..constantText('endpoint', geminiInteractionsUrl);
    if (json.flag('store')) json.fail('store', 'storage must stay off');
    final thinking = json.text('thinking_level');
    if (!allowedThinkingLevels.contains(thinking)) {
      json.fail('thinking_level', 'expected low or medium');
    }
    final maxTokens = json.count('max_output_tokens');
    if (maxTokens < 1 || maxTokens > maxGeminiOutputTokens) {
      json.fail('max_output_tokens', 'expected 1 to $maxGeminiOutputTokens');
    }
    return GeminiRole(
      modelId: json.text('model_id'),
      thinkingLevel: thinking,
      maxOutputTokens: maxTokens,
      dailyCallCap: json.count('daily_call_cap'),
      pricing: GeminiPricing(
        microUsdPerMillionInput: json.count('price_micro_usd_per_1m_input'),
        microUsdPerMillionOutputAndThought: json.count(
          'price_micro_usd_per_1m_output_and_thought',
        ),
      ),
    );
  }

  /// The model.
  final String modelId;

  /// How long it may think.
  final String thinkingLevel;

  /// The most tokens for thinking and answering together.
  final int maxOutputTokens;

  /// How many calls one UTC day may have.
  final int dailyCallCap;

  /// What the model costs.
  final GeminiPricing pricing;
}

/// One model that can work as an auditor.
@immutable
final class AuditorModel {
  /// Creates a model.
  const AuditorModel({
    required this.modelId,
    required this.pricing,
    required this.style,
  });

  factory AuditorModel._from(JsonObject json, {String prefix = ''}) =>
      AuditorModel(
        modelId: json.text('${prefix}model_id'),
        pricing: NeuronPricing(
          neuronsPerMillionInput: json.count('${prefix}neurons_per_m_input'),
          neuronsPerMillionOutput: json.count('${prefix}neurons_per_m_output'),
        ),
        style: json.choice(
          '${prefix}answer_format',
          AnswerFormatStyle.tryParse,
        ),
      );

  /// The model.
  final String modelId;

  /// What it uses up.
  final NeuronPricing pricing;

  /// How it is asked for JSON.
  final AnswerFormatStyle style;
}

/// One auditor, with a second model for days when the first gives no answer.
@immutable
final class AuditorRole {
  /// Creates a role.
  const AuditorRole({
    required this.stage,
    required this.models,
    required this.maxOutputTokens,
    required this.dailyCallCap,
  });

  factory AuditorRole._from(String stage, JsonObject json) {
    json.constantText('provider', 'cloudflare_workers_ai');
    if (json.number('temperature') != 0) {
      json.fail('temperature', 'an auditor must not improvise');
    }
    final maxTokens = json.count('max_output_tokens');
    if (maxTokens < 1) json.fail('max_output_tokens', 'expected 1 or more');
    return AuditorRole(
      stage: stage,
      models: [
        AuditorModel._from(json),
        AuditorModel._from(json, prefix: 'fallback_'),
      ],
      maxOutputTokens: maxTokens,
      dailyCallCap: json.count('daily_call_cap'),
    );
  }

  /// The name in the ledger.
  final String stage;

  /// The models in the order in which they are asked. The next one gets its
  /// turn when the one before gives no usable answer.
  final List<AuditorModel> models;

  /// The most tokens in one answer.
  final int maxOutputTokens;

  /// How many calls one UTC day may have.
  final int dailyCallCap;
}

/// Every model the pipeline uses, with its limits.
@immutable
final class AiModels {
  /// Creates a roster.
  const AiModels({
    required this.triage,
    required this.draft,
    required this.quoteAuditor,
    required this.editorialAuditor,
    required this.caps,
    required this.neurons,
  });

  /// Reads `config/ai_models.json`.
  ///
  /// Throws an [EditionFormatException] for a setting that would break the
  /// privacy or spending contract. The file can lower a cap, never raise it.
  factory AiModels.parse(String text) {
    final json = JsonObject.of(jsonDecode(text));
    final roles = json.object('roles');
    final caps = json.object('gemini_spend_caps_micro_usd');
    final neurons = json.object('cloudflare_neuron_budget');
    const most = NeuronBudgetCaps.standard;
    final softStop = neurons.count('daily_soft_stop_neurons');
    return AiModels(
      triage: GeminiRole._from(roles.object('triage')),
      draft: GeminiRole._from(roles.object('draft')),
      quoteAuditor: AuditorRole._from(
        'audit_quotes',
        roles.object('audit_quotes'),
      ),
      editorialAuditor: AuditorRole._from(
        'audit_editorial',
        roles.object('audit_editorial'),
      ),
      caps: SpendCaps.standard.loweredBy(
        perCallMicroUsd: caps.count('per_call_hard_stop_micro_usd'),
        perDayMicroUsd: caps.count('daily_hard_stop_micro_usd'),
        perMonthMicroUsd: caps.count('monthly_hard_stop_micro_usd'),
        warnMonthMicroUsd: caps.count('monthly_warn_micro_usd'),
      ),
      neurons: NeuronBudgetCaps(
        softStopNeurons: softStop < most.softStopNeurons
            ? softStop
            : most.softStopNeurons,
        dailyFreeQuotaNeurons: most.dailyFreeQuotaNeurons,
      ),
    );
  }

  /// The same models with other spending [caps].
  AiModels withCaps(SpendCaps caps) => AiModels(
    triage: triage,
    draft: draft,
    quoteAuditor: quoteAuditor,
    editorialAuditor: editorialAuditor,
    caps: caps,
    neurons: neurons,
  );

  /// Sorts candidates.
  final GeminiRole triage;

  /// Writes and repairs story cards.
  final GeminiRole draft;

  /// Matches each claim to a quote.
  final AuditorRole quoteAuditor;

  /// Looks for spin and missing limits.
  final AuditorRole editorialAuditor;

  /// The Gemini spending caps.
  final SpendCaps caps;

  /// The Workers AI budget.
  final NeuronBudgetCaps neurons;
}
