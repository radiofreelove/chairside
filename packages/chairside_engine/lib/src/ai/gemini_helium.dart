import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:http/http.dart' as http;

import '../http/api_client.dart';
import '../json/json_at.dart';
import '../storage/spend_ledger.dart';
import 'ai_answer_exception.dart';
import 'ai_models.dart';
import 'prompt_contract.dart';
import 'spend_guard.dart';

/// The pause between two request starts: 15 requests a minute, with room.
const minGeminiGap = Duration(milliseconds: 4200);

/// Asks Gemini Helium for structured answers through the Interactions API.
///
/// Every call is reserved in the ledger first, switches off storage for later
/// use, has a hard token limit, and is sent once. A repeat would be paid twice.
final class GeminiHelium {
  /// Creates a client. The key goes into one header and nowhere else.
  GeminiHelium({
    required String apiKey,
    required http.Client client,
    required this.guard,
    Wait? wait,
    Duration Function()? elapsed,
  }) : _key = apiKey,
       _api = ApiClient(client, wait: wait),
       _wait = wait ?? Future<void>.delayed,
       _elapsed = elapsed ?? _sinceStart;

  final String _key;
  final ApiClient _api;
  final Wait _wait;
  final Duration Function() _elapsed;

  /// Decides whether a call may be sent.
  final SpendBudgetGuard guard;

  static final _watch = Stopwatch()..start();
  static Duration _sinceStart() => _watch.elapsed;

  Duration _nextStart = Duration.zero;

  /// Sends [input] with the instructions in [prompt] and reads the answer with
  /// [read].
  ///
  /// Throws an [AiAnswerException] when there is no usable answer.
  Future<T> ask<T>({
    required GeminiRole role,
    required String stage,
    required PromptContract prompt,
    required String input,
    required T Function(JsonObject json) read,
    int? stageCap,
  }) async {
    final body = <String, Object?>{
      'model': role.modelId,
      'store': false,
      'system_instruction': prompt.text,
      'input': input,
      'generation_config': {
        'thinking_level': role.thinkingLevel,
        'max_output_tokens': role.maxOutputTokens,
      },
      'response_format': {
        'type': 'text',
        'mime_type': 'application/json',
        'schema': prompt.schema,
      },
    };
    final bytes = utf8.encode(jsonEncode(body));
    final headers = {
      'Content-Type': 'application/json',
      'x-goog-api-key': _key,
    };
    final url = Uri.parse(geminiInteractionsUrl);
    final call = await guard.checkBeforeCall(
      role: role,
      stage: stage,
      requestBytes: bytes.length,
      stageCap: stageCap,
    );
    final problems = checkGeminiRequest(
      url: url,
      headers: headers,
      body: body,
      decision: call.decision,
    );
    if (problems.isNotEmpty) {
      await guard.settleRefused(call);
      throw StateError(problems.first.message);
    }

    await _takeTurn();
    final ApiResponse response;
    try {
      response = await _api.send(
        () => http.Request('POST', url)
          ..headers.addAll(headers)
          ..bodyBytes = bytes,
      );
    } on ApiUnreachableException catch (error) {
      await guard.settle(call, null, AiCallStatus.apiError);
      throw AiAnswerException(error.message, isOutage: true);
    }
    final json = response.json;
    if (response.statusCode != 200) {
      if (response.statusCode < 500) {
        await guard.settleRefused(call);
      } else {
        await guard.settle(call, null, AiCallStatus.apiError);
      }
      final reason = ['HTTP ${response.statusCode}', ?_errorCode(json)];
      throw AiAnswerException(
        'Gemini refused the request (${reason.join(', ')}).',
        isOutage: true,
      );
    }

    final status = jsonAt<String>(json, 'status');
    final isComplete = status == 'completed';
    await guard.settle(
      call,
      GeminiUsage.fromJson(jsonAt<Object>(json, 'usage')),
      isComplete ? AiCallStatus.completed : AiCallStatus.incomplete,
    );
    if (!isComplete) {
      final word = _plainWord(status) ?? 'no status';
      throw AiAnswerException('Gemini stopped early ($word).');
    }
    try {
      return read(JsonObject.of(jsonDecode(_textOf(json))));
    } on EditionFormatException {
      throw _unknownShape;
    } on FormatException {
      throw _unknownShape;
    }
  }

  static const _unknownShape = AiAnswerException(
    'Gemini gave an answer in an unknown shape.',
  );

  Future<void> _takeTurn() async {
    final now = _elapsed();
    final start = _nextStart > now ? _nextStart : now;
    _nextStart = start + minGeminiGap;
    if (start > now) await _wait(start - now);
  }

  /// The text of the last output step. Thinking steps come before it.
  static String _textOf(Object? json) {
    final last = jsonListAt(json, 'steps').lastOrNull;
    if (jsonAt<String>(last, 'type') != 'model_output') return '';
    return [
      for (final part in jsonListAt(last, 'content'))
        if (jsonAt<String>(part, 'type') == 'text')
          jsonAt<String>(part, 'text') ?? '',
    ].join();
  }

  /// The code word of an error.
  ///
  /// The message can quote the request, so it never reaches a log.
  static String? _errorCode(Object? json) {
    for (final path in ['error', '0.error']) {
      for (final name in ['code', 'status']) {
        final word = _plainWord(jsonAt<String>(json, '$path.$name'));
        if (word != null) return word;
      }
    }
    return null;
  }

  static String? _plainWord(String? text) =>
      _word.hasMatch(text ?? '') ? text : null;

  static final _word = RegExp(r'^[A-Za-z_]{1,40}$');
}
