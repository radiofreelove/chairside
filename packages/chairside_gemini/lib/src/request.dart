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
  /// (`responseMimeType: application/json` with `responseSchema` built from
  /// this JSON Schema via [toResponseSchema]).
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
        'responseSchema': toResponseSchema(schema),
      },
      if (thinkingLevel case final level?)
        'thinkingConfig': {'thinkingLevel': level.wire},
    },
  };

  /// A deliberately high estimate of the input tokens: one token for every
  /// three characters of prompt, instruction and schema. Real English text
  /// runs closer to four characters a token, so estimates err high.
  int get estimatedInputTokens {
    final schema = responseJsonSchema;
    final characters =
        prompt.length +
        (systemInstruction?.length ?? 0) +
        (schema == null ? 0 : jsonEncode(toResponseSchema(schema)).length);
    return (characters / 3).ceil() + 16;
  }
}

const _schemaTypes = {
  'string': 'STRING',
  'number': 'NUMBER',
  'integer': 'INTEGER',
  'boolean': 'BOOLEAN',
  'array': 'ARRAY',
  'object': 'OBJECT',
};

/// Converts a JSON Schema map into Gemini `v1beta` `GenerationConfig.responseSchema`
/// (`Schema` object).
///
/// Gemini Batch (`batchGenerateContent`) enforces `responseSchema` with
/// uppercase OpenAPI `Type` names, strips JSON Schema-only keywords like
/// `$schema` and `additionalProperties`, and accepts `propertyOrdering` on objects.
Map<String, Object?> toResponseSchema(Map<String, Object?> jsonSchema) {
  final out = <String, Object?>{};
  for (final MapEntry(:key, :value) in jsonSchema.entries) {
    switch (key) {
      case r'$schema':
      case 'additionalProperties':
        continue;
      case 'type':
        if (value is String) {
          out['type'] =
              _schemaTypes[value.toLowerCase()] ?? value.toUpperCase();
        } else if (value is List<Object?>) {
          final nonNull = [
            for (final t in value)
              if (t is String && t.toLowerCase() != 'null') t,
          ];
          if (nonNull.length != 1 || nonNull.length == value.length) {
            throw FormatException('Unsupported JSON Schema type list: $value');
          }
          final scalar = nonNull.single;
          out['type'] =
              _schemaTypes[scalar.toLowerCase()] ?? scalar.toUpperCase();
          out['nullable'] = true;
        } else {
          throw const FormatException(
            'JSON Schema type must be string or list',
          );
        }
      case 'properties':
        if (value is! Map<String, Object?>) {
          throw const FormatException('properties must be an object');
        }
        final converted = <String, Object?>{};
        for (final MapEntry(key: propName, value: propSchema)
            in value.entries) {
          if (propSchema is! Map<String, Object?>) {
            throw FormatException('properties.$propName must be an object');
          }
          converted[propName] = toResponseSchema(propSchema);
        }
        out['properties'] = converted;
        if (!jsonSchema.containsKey('propertyOrdering') &&
            converted.isNotEmpty) {
          out['propertyOrdering'] = converted.keys.toList();
        }
      case 'items':
        if (value is! Map<String, Object?>) {
          throw const FormatException('items must be an object');
        }
        out['items'] = toResponseSchema(value);
      case 'anyOf':
        if (value is! List<Object?>) {
          throw const FormatException('anyOf must be a list');
        }
        out['anyOf'] = [
          for (final branch in value)
            if (branch is Map<String, Object?>)
              toResponseSchema(branch)
            else
              throw const FormatException('anyOf entries must be objects'),
        ];
      default:
        out[key] = value;
    }
  }
  return out;
}
