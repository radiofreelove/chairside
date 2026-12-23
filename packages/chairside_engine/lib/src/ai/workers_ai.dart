import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:http/http.dart' as http;

import '../http/cloudflare_api.dart';
import '../json/json_at.dart';
import 'ai_answer_exception.dart';
import 'ai_models.dart';
import 'prompt_contract.dart';
import 'spend_guard.dart';

/// Asks the independent auditors on Cloudflare Workers AI.
final class WorkersAi {
  /// Creates a client.
  WorkersAi({required this._api, required this.guard});

  final CloudflareApi _api;

  /// Decides whether a call may be sent.
  final NeuronBudgetGuard guard;

  /// Sends [input] to the auditor in [role] and reads its answer with [read].
  ///
  /// When the first model gives no usable answer, the second one is asked
  /// once. Throws an [AiAnswerException] when neither helps. It counts as an
  /// outage if at least one of the two could not be reached.
  Future<({String modelId, T value})> ask<T>({
    required AuditorRole role,
    required PromptContract prompt,
    required String input,
    required T Function(JsonObject json) read,
  }) async {
    AiAnswerException? outage;
    for (final model in [role.primary, role.fallback]) {
      try {
        final json = await _askModel(role, model, prompt, input);
        return (modelId: model.modelId, value: read(JsonObject.of(json)));
      } on AiAnswerException catch (error) {
        outage = error;
      } on EditionFormatException {
        continue;
      }
    }
    throw outage ??
        const AiAnswerException('The auditor gave no readable answer.');
  }

  Future<Object?> _askModel(
    AuditorRole role,
    AuditorModel model,
    PromptContract prompt,
    String input,
  ) async {
    final body = utf8.encode(
      jsonEncode({
        'messages': [
          {'role': 'system', 'content': prompt.text},
          {'role': 'user', 'content': input},
        ],
        'temperature': 0,
        'max_tokens': role.maxOutputTokens,
        ..._answerFormat(model.style, prompt),
      }),
    );
    final call = await guard.checkBeforeCall(
      role: role,
      model: model,
      requestBytes: body.length,
    );
    final Object? result;
    try {
      result = await _api.call(
        'run an auditor',
        () => http.Request('POST', _api.url('ai/run/${model.modelId}'))
          ..headers['Content-Type'] = 'application/json'
          ..bodyBytes = body,
        attempts: 1,
      );
    } on CloudflareException catch (error) {
      final status = error.statusCode;
      if (status != null && status >= 400 && status < 500) {
        await guard.settleRefused(call);
      }
      // Cloudflare's message can quote the request, so only codes are kept.
      final reason = [
        status == null ? 'no answer' : 'HTTP $status',
        for (final code in error.codes.take(3)) 'code $code',
      ];
      throw AiAnswerException(
        'An auditor could not be reached (${reason.join(', ')}).',
        isOutage: true,
      );
    }
    final usage = _usageIn(result);
    if (usage != null) {
      await guard.settle(
        call,
        inputTokens: usage.input,
        outputTokens: usage.output,
      );
    }
    return _answerIn(result);
  }

  static Map<String, Object?> _answerFormat(
    AnswerFormatStyle style,
    PromptContract prompt,
  ) => switch (style) {
    AnswerFormatStyle.jsonSchema => {
      'response_format': {'type': 'json_schema', 'json_schema': prompt.schema},
    },
    AnswerFormatStyle.guidedJson => {'guided_json': prompt.schema},
    AnswerFormatStyle.chatCompletion => {
      'reasoning_effort': 'low',
      'response_format': {
        'type': 'json_schema',
        'json_schema': {
          'name': prompt.name.split('.').first,
          'schema': prompt.schema,
          'strict': true,
        },
      },
    },
  };

  static ({int input, int output})? _usageIn(Object? result) {
    final usage = jsonAt<Map<String, Object?>>(result, 'usage');
    final input = usage?['prompt_tokens'] ?? usage?['input_tokens'];
    final output = usage?['completion_tokens'] ?? usage?['output_tokens'];
    bool isCount(Object? value) =>
        value is int && value >= 0 && value <= maxTokensPerCall;
    return isCount(input) && isCount(output)
        ? (input: input! as int, output: output! as int)
        : null;
  }

  /// Finds the JSON in the three shapes that Workers AI answers with.
  static Object? _answerIn(Object? result) {
    if (jsonAt<Map<String, Object?>>(result, 'response') case final json?) {
      return json;
    }
    final text =
        jsonAt<String>(result, 'response') ??
        jsonAt<String>(result, 'choices.0.message.content') ??
        [
          for (final item in jsonListAt(result, 'output'))
            for (final part in jsonListAt(item, 'content'))
              if (jsonAt<String>(part, 'type') == 'output_text')
                jsonAt<String>(part, 'text') ?? '',
        ].join();
    final inside = _codeBlock.firstMatch(text.trim())?[1] ?? text;
    try {
      return jsonDecode(inside);
    } on FormatException {
      return null;
    }
  }

  static final _codeBlock = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$');
}
