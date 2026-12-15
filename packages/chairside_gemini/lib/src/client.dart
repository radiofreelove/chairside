import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'usage.dart';

/// An error returned by the Gemini API or raised while talking to it.
///
/// The message never contains the API key: the client removes it before
/// the exception is created.
final class GeminiException implements Exception {
  const GeminiException(this.message, {this.statusCode, this.status});

  /// HTTP status code, when the API answered.
  final int? statusCode;

  /// The API's error status, for example `RESOURCE_EXHAUSTED`.
  final String? status;

  final String message;

  @override
  String toString() {
    final parts = [
      'GeminiException',
      if (statusCode != null) 'HTTP $statusCode',
      ?status,
    ];
    return '${parts.join(' ')}: $message';
  }
}

/// The text and usage returned by one `generateContent` call.
final class GenerateResult {
  const GenerateResult({
    required this.text,
    required this.usage,
    this.finishReason,
    this.modelVersion,
  });

  /// Text of the first candidate, with its parts joined.
  final String text;

  final TokenUsage usage;

  /// For example `STOP` or `MAX_TOKENS`.
  final String? finishReason;

  /// The exact model version that served the call, as reported by the API.
  final String? modelVersion;
}

/// One entry from the `models` list endpoint.
final class ModelInfo {
  const ModelInfo({
    required this.id,
    required this.displayName,
    required this.methods,
  });

  /// Model ID without the `models/` prefix.
  final String id;

  final String displayName;

  /// Supported generation methods, for example `generateContent`.
  final List<String> methods;
}

/// A minimal client for the Gemini Developer API (REST, `v1beta`).
///
/// Only the calls Chairside needs are here. Every request sends the key in
/// the `x-goog-api-key` header, never in the URL, so it cannot appear in
/// logged request lines.
final class GeminiClient {
  GeminiClient({
    required String apiKey,
    http.Client? httpClient,
    Uri? baseUri,
    this.timeout = const Duration(seconds: 90),
  }) : _apiKey = apiKey.trim(),
       _http = httpClient ?? http.Client(),
       _ownsHttp = httpClient == null,
       baseUri =
           baseUri ??
           Uri.parse('https://generativelanguage.googleapis.com/v1beta/') {
    if (_apiKey.isEmpty) {
      throw ArgumentError('apiKey must not be empty');
    }
    if (!this.baseUri.path.endsWith('/')) {
      throw ArgumentError.value(baseUri, 'baseUri', 'must end with a slash');
    }
  }

  final String _apiKey;
  final http.Client _http;
  final bool _ownsHttp;

  /// API root, for example `https://generativelanguage.googleapis.com/v1beta/`.
  final Uri baseUri;

  /// Time allowed for each request.
  final Duration timeout;

  static final RegExp _modelId = RegExp(r'^[a-z0-9][a-z0-9.\-]{0,99}$');

  /// Checks a model ID and removes any `models/` prefix.
  static String normalizeModelId(String model) {
    final id = model.startsWith('models/')
        ? model.substring('models/'.length)
        : model;
    if (!_modelId.hasMatch(id)) {
      throw ArgumentError.value(model, 'model', 'is not a valid model ID');
    }
    return id;
  }

  /// Sends one text prompt and returns the first candidate's text and usage.
  Future<GenerateResult> generateText({
    required String model,
    required String prompt,
    int maxOutputTokens = 256,
    double temperature = 0,
    String? systemInstruction,
  }) async {
    if (maxOutputTokens < 1) {
      throw ArgumentError.value(
        maxOutputTokens,
        'maxOutputTokens',
        'must be at least 1',
      );
    }
    final id = normalizeModelId(model);
    final body = <String, Object?>{
      if (systemInstruction != null)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction},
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
        'temperature': temperature,
      },
    };
    final json = await _post('models/$id:generateContent', body);
    final usageJson = json['usageMetadata'];
    final usage = usageJson is Map<String, Object?>
        ? TokenUsage.fromUsageMetadata(usageJson)
        : TokenUsage.zero;
    final candidates = json['candidates'];
    var text = '';
    String? finishReason;
    if (candidates is List<Object?> && candidates.isNotEmpty) {
      final first = candidates.first;
      if (first is Map<String, Object?>) {
        final reason = first['finishReason'];
        finishReason = reason is String ? reason : null;
        final content = first['content'];
        if (content is Map<String, Object?>) {
          final parts = content['parts'];
          if (parts is List<Object?>) {
            text = parts
                .whereType<Map<String, Object?>>()
                .where((part) => part['thought'] != true)
                .map((part) => part['text'])
                .whereType<String>()
                .join();
          }
        }
      }
    }
    final version = json['modelVersion'];
    return GenerateResult(
      text: text,
      usage: usage,
      finishReason: finishReason,
      modelVersion: version is String ? version : null,
    );
  }

  /// Counts the input tokens [prompt] would use on [model]. This call is free.
  Future<int> countTokens({
    required String model,
    required String prompt,
  }) async {
    final id = normalizeModelId(model);
    final json = await _post('models/$id:countTokens', {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
          ],
        },
      ],
    });
    final total = json['totalTokens'];
    if (total is int && total >= 0) {
      return total;
    }
    throw const GeminiException('countTokens response had no totalTokens');
  }

  /// Lists the models this key can use, following pagination.
  Future<List<ModelInfo>> listModels({int maxPages = 20}) async {
    final models = <ModelInfo>[];
    String? pageToken;
    for (var page = 0; page < maxPages; page++) {
      final json = await _get('models', {
        'pageSize': '1000',
        'pageToken': ?pageToken,
      });
      final list = json['models'];
      if (list is List<Object?>) {
        for (final entry in list.whereType<Map<String, Object?>>()) {
          final name = entry['name'];
          if (name is! String) {
            continue;
          }
          final display = entry['displayName'];
          final methods = entry['supportedGenerationMethods'];
          models.add(
            ModelInfo(
              id: name.startsWith('models/') ? name.substring(7) : name,
              displayName: display is String ? display : name,
              methods: methods is List<Object?>
                  ? methods.whereType<String>().toList(growable: false)
                  : const [],
            ),
          );
        }
      }
      final next = json['nextPageToken'];
      if (next is! String || next.isEmpty) {
        return models;
      }
      pageToken = next;
    }
    return models;
  }

  /// Closes the underlying HTTP client if this object created it.
  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }

  Map<String, String> get _headers => {
    'x-goog-api-key': _apiKey,
    'content-type': 'application/json; charset=utf-8',
    'accept': 'application/json',
  };

  Future<Map<String, Object?>> _post(String path, Map<String, Object?> body) {
    return _send(
      () => _http.post(
        baseUri.resolve(path),
        headers: _headers,
        body: jsonEncode(body),
      ),
    );
  }

  Future<Map<String, Object?>> _get(String path, Map<String, String> query) {
    final uri = baseUri.resolve(path).replace(queryParameters: query);
    return _send(() => _http.get(uri, headers: _headers));
  }

  Future<Map<String, Object?>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      throw GeminiException('No answer within ${timeout.inSeconds} seconds');
    } on http.ClientException catch (error) {
      throw GeminiException(_redact('Network error: ${error.message}'));
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw GeminiException(
        'Response was not JSON',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Request failed';
      String? status;
      if (decoded is Map<String, Object?>) {
        final error = decoded['error'];
        if (error is Map<String, Object?>) {
          final text = error['message'];
          final code = error['status'];
          if (text is String) {
            message = text;
          }
          if (code is String) {
            status = code;
          }
        }
      }
      throw GeminiException(
        _redact(_truncate(message)),
        statusCode: response.statusCode,
        status: status,
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw GeminiException(
        'Response was not a JSON object',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  String _redact(String text) => text.replaceAll(_apiKey, '[redacted]');

  static String _truncate(String text) =>
      text.length <= 500 ? text : '${text.substring(0, 500)}...';
}
