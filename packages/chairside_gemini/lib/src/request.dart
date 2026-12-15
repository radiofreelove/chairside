import 'dart:convert';

/// How much internal reasoning a model may do before it answers.
///
/// Thinking tokens are billed at the output rate and count toward the
/// request's output limit. Not every model supports every level: on
/// 15 December 2026 Google's thinking guide listed `minimal` for
/// gemini-3.5-flash-lite (its default) but not for gemini-3.8-flash,
/// which supports `low`, `medium` (its default) and `high`.
enum ThinkingLevel {
  minimal('MINIMAL'),
  low('LOW'),
  medium('MEDIUM'),
  high('HIGH');

  const ThinkingLevel(this.wire);

  /// The value sent in `generationConfig.thinkingConfig.thinkingLevel`.
  final String wire;
}

/// One `generateContent` request: a single user turn, optionally with a
/// system instruction and a JSON schema the answer must follow.
final class GenerateRequest {
  GenerateRequest({
    required this.prompt,
    this.systemInstruction,
    this.maxOutputTokens = 256,
    this.temperature,
    this.responseJsonSchema,
    this.thinkingLevel,
  }) {
    if (maxOutputTokens < 1) {
      throw ArgumentError.value(
        maxOutputTokens,
        'maxOutputTokens',
        'must be at least 1',
      );
    }
    if (prompt.isEmpty) {
      throw ArgumentError.value(prompt, 'prompt', 'must not be empty');
    }
  }

  final String prompt;
  final String? systemInstruction;

  /// The most output tokens, thinking included. Cost estimates assume every
  /// request uses all of them.
  final int maxOutputTokens;

  /// Left out when null. Google's reference says newer models (Gemini 3.6
  /// Flash and later) ignore it.
  final double? temperature;

  /// When set, the answer is JSON that follows this schema
  /// (`responseMimeType: application/json` with `responseJsonSchema`).
  final Map<String, Object?>? responseJsonSchema;

  final ThinkingLevel? thinkingLevel;

  /// The request body, as sent to `generateContent` or inside a batch.
  Map<String, Object?> toJson() => {
    if (systemInstruction case final instruction?)
      'systemInstruction': {
        'parts': [
          {'text': instruction},
        ],
      },
    'contents': [
      {
        'role': 'user',
        'parts': [
          {'text': prompt},
        ],
      },
    ],
    'generationConfig': {
      'maxOutputTokens': maxOutputTokens,
      'temperature': ?temperature,
      if (responseJsonSchema case final schema?) ...{
        'responseMimeType': 'application/json',
        'responseJsonSchema': schema,
      },
      if (thinkingLevel case final level?)
        'thinkingConfig': {'thinkingLevel': level.wire},
    },
  };

  /// A deliberately high estimate of the input tokens: one token for every
  /// three characters of prompt, instruction and schema. Real English text
  /// runs closer to four characters a token, so estimates err high.
  int get estimatedInputTokens {
    final characters =
        prompt.length +
        (systemInstruction?.length ?? 0) +
        (responseJsonSchema == null
            ? 0
            : jsonEncode(responseJsonSchema).length);
    return (characters / 3).ceil() + 16;
  }
}
