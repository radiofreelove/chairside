import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:http/http.dart' as http;

import '../d1/d1_client.dart';

/// Error thrown for retryable/transient Gemini failures (`timeout`, socket, `429`, `5xx`).
final class GeminiTransientException implements Exception {
  /// Creates a transient Gemini exception.
  const GeminiTransientException(this.message, {this.retryAfterSeconds});

  /// Human-readable transient failure detail.
  final String message;

  /// Optional retry delay hint parsed from HTTP `429` headers or error body.
  final int? retryAfterSeconds;

  @override
  String toString() => 'GeminiTransientException: $message';
}

/// Error thrown for permanent Gemini API config, auth, or billing failures (any non-`200` status except `429`, `5xx`, and content-blocked `400`s, including `402`).
final class GeminiConfigException implements Exception {
  /// Creates a permanent Gemini configuration, authentication, or billing exception.
  const GeminiConfigException(this.message, {this.statusCode});

  /// Human-readable failure detail.
  final String message;

  /// HTTP status code returned by the Gemini endpoint, if available.
  final int? statusCode;

  @override
  String toString() => 'GeminiConfigException: $message';
}

/// Error thrown when Gemini rejects a single candidate on HTTP `400` due to content, safety, or recitation blocking.
final class GeminiContentBlockedException implements Exception {
  /// Creates a content-blocked exception.
  const GeminiContentBlockedException({
    required this.stage,
    required this.statusCode,
    required this.apiStatus,
    required this.sanitizedMessage,
  });

  /// Pipeline stage that triggered the block.
  final String stage;

  /// HTTP status code (typically `400`).
  final int statusCode;

  /// Sanitized API error status string.
  final String apiStatus;

  /// Sanitized API error message with any secret-like values redacted.
  final String sanitizedMessage;

  @override
  String toString() =>
      'GeminiContentBlockedException($stage, HTTP $statusCode, $apiStatus): $sanitizedMessage';
}

/// Error thrown when an HTTP `200` Gemini response returns a status other than `'completed'`.
final class GeminiIncompleteException implements Exception {
  /// Creates an incomplete Gemini interaction exception.
  const GeminiIncompleteException({
    required this.stage,
    required this.status,
    this.costMicroUsd = 0,
  });

  /// Pipeline stage that ended incomplete.
  final String stage;

  /// Status string returned by the Gemini API.
  final String status;

  /// Settled `micro_usd` cost reconciled in D1 before raising.
  final int costMicroUsd;

  @override
  String toString() =>
      'GeminiIncompleteException($stage, status=$status, cost=$costMicroUsd micro_usd)';
}

/// Parsed token usage returned by the Google Gemini Interactions API.
final class GeminiUsage {
  /// Creates a usage record.
  const GeminiUsage({
    required this.inputTokens,
    required this.outputTokens,
    required this.thoughtTokens,
    required this.totalTokens,
  });

  /// Parses `usage` from an Interactions JSON response.
  factory GeminiUsage.fromJson(Map<String, Object?>? json) {
    if (json == null) {
      return const GeminiUsage(
        inputTokens: 0,
        outputTokens: 0,
        thoughtTokens: 0,
        totalTokens: 0,
      );
    }
    return GeminiUsage(
      inputTokens: (json['total_input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['total_output_tokens'] as num?)?.toInt() ?? 0,
      thoughtTokens: (json['total_thought_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
    );
  }

  /// Input prompt tokens.
  final int inputTokens;

  /// Generated output tokens.
  final int outputTokens;

  /// Internal reasoning/thought tokens.
  final int thoughtTokens;

  /// Total reported tokens across all modalities.
  final int totalTokens;

  /// Computes billable output tokens defensively so hidden thought tokens count.
  int get billableOutputTokens => SpendCalculator.reconcileBillableOutput(
    inTokens: inputTokens,
    outTokens: outputTokens,
    thoughtTokens: thoughtTokens,
    totalTokens: totalTokens,
  );
}

/// Response from a Gemini cross-tier Interactions call.
final class GeminiResult {
  /// Creates a Gemini result.
  const GeminiResult({
    required this.modelId,
    required this.text,
    required this.audioBase64,
    required this.usage,
    required this.costMicroUsd,
  });

  /// Model ID called.
  final String modelId;

  /// Trailing model output text, if any.
  final String? text;

  /// Trailing base64 WAV audio data (TTS only).
  final String? audioBase64;

  /// Token usage.
  final GeminiUsage usage;

  /// Settled integer `micro_usd` cost.
  final int costMicroUsd;
}

/// 100% Google Gemini Interactions API client with `store: false`,
/// `x-goog-api-key` headers, 10 RPM pacing, and pre-debited D1 spend gating.
final class GeminiPipelineClient {
  /// Creates a pipeline client.
  GeminiPipelineClient({
    required this.apiKey,
    this.budgetGuard,
    http.Client? httpClient,
    this.minSpacing = const Duration(seconds: 6),
    this.timeout = const Duration(seconds: 180),
    DateTime Function()? clock,
    StringSink? errorSink,
  }) : _http = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now,
       _errorSink = errorSink ?? stderr;

  /// Google AI Studio API key (`'Chairside'`), always passed via header.
  final String apiKey;

  /// Optional fail-closed D1 budget guard.
  final SpendBudgetGuard? budgetGuard;

  /// Minimum spacing between calls enforcing `10 RPM` (`6s` default).
  final Duration minSpacing;

  /// Per-request HTTP timeout (`180s` default).
  final Duration timeout;

  final http.Client _http;
  final DateTime Function() _clock;
  final StringSink _errorSink;
  DateTime? _lastCallAt;

  /// Default prebuilt Gemini TTS voice for grounded resets.
  static const String defaultTtsVoice = 'Vindemiatrix';

  /// Default concise style instruction for grounded reset narration.
  static const String defaultTtsStyle =
      'slow, warm, calm somatic therapist pacing at 72 bpm, soft unhurried cadence, gentle falling intonation, grounded and reassuring, zero theatricality';

  /// Allowed prebuilt Gemini TTS voices for reset synthesis and auditions.
  static const List<String> allowedTtsVoices = [
    'Vindemiatrix',
    'Sulafat',
    'Despina',
    'Achernar',
    'Aoede',
    'Kore',
    'Charon',
  ];

  /// Formats a canonical `audio_assets.voice_id` label for a Gemini voice name.
  static String formatVoiceId(String voice) =>
      'gemini-3.8-${voice.trim().toLowerCase()}-v1';

  /// Builds a compliant Interactions request body with `store: false`.
  static Map<String, Object?> buildTextRequestBody({
    required String modelId,
    required String systemInstruction,
    required String prompt,
    required int maxOutputTokens,
    String? thinkingLevel,
    double? temperature,
  }) {
    final effectiveTemp = thinkingLevel == 'high' ? null : temperature;
    final genConfig = <String, Object?>{
      'max_output_tokens': maxOutputTokens,
      'thinking_level': ?thinkingLevel,
      'temperature': ?effectiveTemp,
    };
    return <String, Object?>{
      'model': modelId,
      'store': false,
      'system_instruction': systemInstruction,
      'input': prompt,
      'generation_config': genConfig,
    };
  }

  /// Builds a compliant Gemini 3.8 TTS `v1beta` request body with `store: false`.
  static Map<String, Object?> buildTtsRequestBody({
    required String transcript,
    String voice = defaultTtsVoice,
    String style = defaultTtsStyle,
  }) {
    return <String, Object?>{
      'model': 'gemini-3.8-flash-tts',
      'store': false,
      'input': [
        {
          'type': 'user_input',
          'content': [
            {
              'type': 'text',
              'text': transcript,
              'annotations': [
                {'type': 'speech_metadata', 'style': style},
              ],
            },
          ],
        },
      ],
      'response_format': {'type': 'audio'},
      'generation_config': {
        'speech_config': [
          {'voice': voice},
        ],
      },
    };
  }

  /// Invokes a text model role (`triage`, `draft`, `audit_grounding`, `audit_clinical_safety`).
  Future<GeminiResult> callTextRole({
    required String runId,
    required String stage,
    required String modelId,
    required String systemInstruction,
    required String prompt,
    required int maxOutputTokens,
    required int perCallCapMicroUsd,
    String? thinkingLevel,
    double? temperature,
  }) async {
    final endpoint = Uri.parse(
      'https://generativelanguage.googleapis.com/v1/interactions',
    );
    final body = buildTextRequestBody(
      modelId: modelId,
      systemInstruction: systemInstruction,
      prompt: prompt,
      maxOutputTokens: maxOutputTokens,
      thinkingLevel: thinkingLevel,
      temperature: temperature,
    );
    final estInputTokens = (systemInstruction.length + prompt.length + 3) ~/ 4;
    final worstCase = SpendCalculator.costForModel(
      modelId: modelId,
      inputTokens: estInputTokens + 256,
      billableOutputTokens: maxOutputTokens,
    );
    return _execute(
      runId: runId,
      stage: stage,
      modelId: modelId,
      endpoint: endpoint,
      body: body,
      worstCaseMicroUsd: worstCase,
      perCallCapMicroUsd: perCallCapMicroUsd,
    );
  }

  /// Invokes `gemini-3.8-flash-tts` on `v1beta` with `store: false` and header auth.
  Future<GeminiResult> callTts({
    required String runId,
    required String transcript,
    required int maxEstimatedSeconds,
    String voice = defaultTtsVoice,
    String style = defaultTtsStyle,
  }) async {
    final endpoint = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/interactions',
    );
    final body = buildTtsRequestBody(
      transcript: transcript,
      voice: voice,
      style: style,
    );
    final estInTokens = (transcript.length + 3) ~/ 4;
    final worstCase = SpendCalculator.flashTtsMicroUsd(
      estInTokens + 64,
      maxEstimatedSeconds,
    );
    return _execute(
      runId: runId,
      stage: 'tts_voice',
      modelId: 'gemini-3.8-flash-tts',
      endpoint: endpoint,
      body: body,
      worstCaseMicroUsd: worstCase,
      perCallCapMicroUsd: SpendCalculator.perCallTtsHardStopMicroUsd,
      estimatedAudioSeconds: maxEstimatedSeconds,
    );
  }

  Future<GeminiResult> _execute({
    required String runId,
    required String stage,
    required String modelId,
    required Uri endpoint,
    required Map<String, Object?> body,
    required int worstCaseMicroUsd,
    required int perCallCapMicroUsd,
    int estimatedAudioSeconds = 0,
  }) async {
    final encodedBody = jsonEncode(body);
    if (body['store'] != false || endpoint.queryParameters.containsKey('key')) {
      throw StateError('Privacy contract violated on Gemini request.');
    }

    int? ledgerId;
    if (budgetGuard != null) {
      ledgerId = await budgetGuard!.reserveBeforeCall(
        runId: runId,
        stage: stage,
        modelId: modelId,
        reservedMicroUsd: worstCaseMicroUsd,
        perCallCapMicroUsd: perCallCapMicroUsd,
        nowUtc: _clock(),
      );
    }

    if (_lastCallAt != null && minSpacing > Duration.zero) {
      final elapsed = _clock().difference(_lastCallAt!);
      if (elapsed < minSpacing) {
        await Future<void>.delayed(minSpacing - elapsed);
      }
    }
    _lastCallAt = _clock();

    final http.Response resp;
    try {
      resp = await _http
          .post(
            endpoint,
            headers: {
              'x-goog-api-key': apiKey,
              'Content-Type': 'application/json',
            },
            body: encodedBody,
          )
          .timeout(timeout);
    } on TimeoutException catch (e) {
      // Keep worst-case reservation debited on timeout so retries cannot overrun caps.
      throw GeminiTransientException(
        'Gemini API timed out for $stage after ${timeout.inSeconds}s: $e',
      );
    } on SocketException catch (e) {
      throw GeminiTransientException(
        'Gemini API socket failure for $stage: $e',
      );
    } on http.ClientException catch (e) {
      throw GeminiTransientException(
        'Gemini API transport failure for $stage: $e',
      );
    }
    if (resp.statusCode == 429) {
      _errorSink.writeln(
        'GEMINI HTTP 429 ($stage, model=$modelId): '
        '${_sanitizeGeminiError(resp.body, apiKey)}',
      );
      if (budgetGuard != null && ledgerId != null) {
        await budgetGuard!.reconcileSuccess(
          ledgerId: ledgerId,
          inputTokens: 0,
          outputTokens: 0,
          thoughtTokens: 0,
          actualCostMicroUsd: 0,
        );
      }
      throw GeminiTransientException(
        'Gemini API returned HTTP 429 for $stage.',
        retryAfterSeconds: _parseRetryAfterSeconds(resp),
      );
    }
    if (resp.statusCode >= 500 && resp.statusCode < 600) {
      throw GeminiTransientException(
        'Gemini API returned HTTP ${resp.statusCode} for $stage.',
      );
    }
    if (resp.statusCode == 400) {
      const blockedCodes = <String>{
        'content_blocked',
        'prohibited_content',
        'safety',
        'recitation',
        'language',
        'spii',
        'blocklist',
        'jailbreak',
      };
      var apiCode = '';
      var loggedCode = '400';
      var apiStatus = '';
      var apiMessage = '';
      var apiDetails = '';
      try {
        final decodedErr = jsonDecode(resp.body);
        if (decodedErr is Map<Object?, Object?>) {
          final errObj = decodedErr['error'];
          if (errObj is Map<Object?, Object?>) {
            if (errObj['code'] != null) {
              final rawCode = _sanitizeGeminiError('${errObj['code']}', apiKey);
              loggedCode = rawCode.isEmpty ? '400' : rawCode;
              if (rawCode != '400') {
                apiCode = rawCode;
              }
            }
            apiStatus = _sanitizeGeminiError(
              '${errObj['status'] ?? ''}',
              apiKey,
            );
            apiMessage = _sanitizeGeminiError(
              '${errObj['message'] ?? ''}',
              apiKey,
            );
            final details = errObj['details'];
            if (details != null) {
              apiDetails = _sanitizeGeminiError(jsonEncode(details), apiKey);
            }
          } else {
            apiMessage = _sanitizeGeminiError(resp.body, apiKey);
          }
        }
      } catch (_) {
        apiMessage = _sanitizeGeminiError(resp.body, apiKey);
      }
      _errorSink.writeln(
        'GEMINI HTTP 400 ($stage, model=$modelId): '
        'code=$loggedCode status=$apiStatus message=$apiMessage',
      );
      final normalizedCode = apiCode.trim().toLowerCase();
      final combined = '$apiCode $apiStatus $apiMessage $apiDetails'
          .toLowerCase();
      final isBlocked =
          blockedCodes.contains(normalizedCode) ||
          RegExp(
            r'(recitation|safety|content_blocked|prohibited_content|block_reason|spii|blocklist|jailbreak)',
          ).hasMatch(combined);
      if (isBlocked) {
        throw GeminiContentBlockedException(
          stage: stage,
          statusCode: 400,
          apiStatus: apiCode.isNotEmpty
              ? apiCode
              : (apiStatus.isEmpty ? 'CONTENT_BLOCKED' : apiStatus),
          sanitizedMessage: apiMessage,
        );
      }
      throw GeminiConfigException(
        'Gemini API returned permanent config/auth/billing HTTP 400 for $stage '
        '(model=$modelId, code=$loggedCode, status=$apiStatus): $apiMessage',
        statusCode: 400,
      );
    }
    if (resp.statusCode != 200) {
      // Keep worst-case reservation debited on error so retries cannot overrun caps.
      throw GeminiConfigException(
        'Gemini API returned permanent config/auth/billing HTTP ${resp.statusCode} for $stage (model=$modelId).',
        statusCode: resp.statusCode,
      );
    }

    final decoded = jsonDecode(resp.body) as Map<String, Object?>;
    final rawUsage = decoded['usage'] as Map<String, Object?>?;
    final usage = GeminiUsage.fromJson(rawUsage);
    final int actualCost;
    if (rawUsage == null || usage.totalTokens <= 0) {
      // Keep worst-case reservation debited when usage metadata is missing or zero.
      actualCost = worstCaseMicroUsd;
    } else if (modelId == 'gemini-3.8-flash-tts') {
      actualCost = usage.outputTokens > 0
          ? SpendCalculator.flashTtsTokensMicroUsd(
              usage.inputTokens,
              usage.outputTokens,
            )
          : worstCaseMicroUsd;
    } else if (usage.inputTokens <= 0) {
      actualCost = worstCaseMicroUsd;
    } else {
      actualCost = SpendCalculator.costForModel(
        modelId: modelId,
        inputTokens: usage.inputTokens,
        billableOutputTokens: usage.billableOutputTokens,
        audioSeconds: estimatedAudioSeconds,
      );
    }

    if (budgetGuard != null && ledgerId != null) {
      await budgetGuard!.reconcileSuccess(
        ledgerId: ledgerId,
        inputTokens: usage.inputTokens,
        outputTokens: usage.outputTokens,
        thoughtTokens: usage.thoughtTokens,
        actualCostMicroUsd: actualCost,
      );
    }

    final status = decoded['status'];
    if (status != null && status != 'completed') {
      throw GeminiIncompleteException(
        stage: stage,
        status: '$status',
        costMicroUsd: actualCost,
      );
    }

    final steps = decoded['steps'] as List<Object?>? ?? const [];
    final textParts = <String>[];
    String? audioData;
    for (final rawStep in steps) {
      if (rawStep is! Map<Object?, Object?>) continue;
      if (rawStep['type'] != 'model_output') continue;
      final content = rawStep['content'] as List<Object?>? ?? const [];
      for (final item in content) {
        if (item is! Map<Object?, Object?>) continue;
        if (item['type'] == 'text' && item['text'] is String) {
          textParts.add(item['text']! as String);
        } else if (item['type'] == 'audio' && item['data'] is String) {
          audioData = item['data']! as String;
        }
      }
    }

    return GeminiResult(
      modelId: modelId,
      text: textParts.isEmpty ? null : textParts.join('\n'),
      audioBase64: audioData,
      usage: usage,
      costMicroUsd: actualCost,
    );
  }

  static String _sanitizeGeminiError(String raw, String apiKey) {
    var sanitized = raw;
    if (apiKey.isNotEmpty) {
      sanitized = sanitized.replaceAll(apiKey, '[REDACTED]');
    }
    sanitized = sanitized
        .replaceAll(RegExp(r'AIza[0-9A-Za-z_-]{16,}'), '[REDACTED]')
        .replaceAll(RegExp(r'''key=[^&\s"']+'''), 'key=[REDACTED]')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (sanitized.length > 240) {
      return sanitized.substring(0, 240);
    }
    return sanitized;
  }

  static int? _parseRetryAfterSeconds(http.Response resp) {
    final headerRaw = (resp.headers['retry-after'] ?? '').trim();
    final fromHeader = int.tryParse(headerRaw);
    if (fromHeader != null && fromHeader > 0) {
      return fromHeader.clamp(5, 60);
    }
    final match = RegExp(r'"retryDelay"\s*:\s*"(\d+)s"').firstMatch(resp.body);
    if (match != null) {
      final fromBody = int.tryParse(match.group(1)!);
      if (fromBody != null && fromBody > 0) {
        return fromBody.clamp(5, 60);
      }
    }
    return null;
  }
}
