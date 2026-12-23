import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

/// Pauses for a while. Tests pass one that returns at once.
typedef Wait = Future<void> Function(Duration duration);

/// A complete reply from an API.
@immutable
final class ApiResponse {
  /// Creates a reply.
  const ApiResponse({
    required this.statusCode,
    required this.headers,
    required this.bytes,
  });

  /// The HTTP status.
  final int statusCode;

  /// The headers by lowercase name.
  final Map<String, String> headers;

  /// The body.
  final Uint8List bytes;

  /// The body as text. Broken characters are replaced.
  String get text => utf8.decode(bytes, allowMalformed: true);

  /// The body as JSON, or null when it is not JSON.
  Object? get json {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }
}

/// An API could not be reached, or its answer was too slow or too large.
final class ApiUnreachableException implements Exception {
  /// Creates an exception with a [message] that is safe to print.
  const ApiUnreachableException(this.message);

  /// What happened.
  final String message;

  @override
  String toString() => message;
}

/// Sends requests to the few APIs whose addresses are fixed in this package.
///
/// It never follows a redirect, because a redirect could carry a token to
/// another host. Links that come from sources go through a stricter client.
final class ApiClient {
  /// Creates a client that sends through another one.
  ApiClient(
    this._client, {
    this.timeout = const Duration(seconds: 60),
    this.maxResponseBytes = 8 * 1024 * 1024,
    Wait? wait,
  }) : _wait = wait ?? Future<void>.delayed;

  final http.Client _client;
  final Wait _wait;

  /// How long one request may take, with its whole answer.
  final Duration timeout;

  /// The largest answer that is read.
  final int maxResponseBytes;

  /// Sends the request that [build] makes.
  ///
  /// After a broken connection, a 429, or a server error it asks again, up to
  /// [attempts] times in all, with longer waits each time. A `Retry-After`
  /// header is respected up to 30 seconds. The last answer is returned, even
  /// when it is an error.
  Future<ApiResponse> send(
    http.BaseRequest Function() build, {
    int attempts = 1,
  }) async {
    for (var attempt = 1; ; attempt++) {
      ApiResponse? response;
      try {
        response = await _sendOnce(build());
        if (attempt >= attempts || !_isTemporary(response.statusCode)) {
          return response;
        }
      } on ApiUnreachableException {
        if (attempt >= attempts) rethrow;
      }
      await _wait(
        _requestedWait(response) ?? Duration(seconds: 1 << (attempt - 1)),
      );
    }
  }

  Future<ApiResponse> _sendOnce(http.BaseRequest request) async {
    request.followRedirects = false;
    final host = request.url.host;
    try {
      return await _read(request).timeout(timeout);
    } on TimeoutException {
      throw ApiUnreachableException('$host did not answer in time.');
    } on http.ClientException {
      throw ApiUnreachableException('The connection to $host failed.');
    } on IOException {
      // The client passes a failed handshake on as it is.
      throw ApiUnreachableException('The connection to $host failed.');
    } on FormatException {
      throw ApiUnreachableException('$host sent a damaged answer.');
    }
  }

  Future<ApiResponse> _read(http.BaseRequest request) async {
    final response = await _client.send(request);
    final body = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      body.add(chunk);
      if (body.length > maxResponseBytes) {
        throw ApiUnreachableException(
          '${request.url.host} sent more than $maxResponseBytes bytes.',
        );
      }
    }
    return ApiResponse(
      statusCode: response.statusCode,
      headers: {
        for (final MapEntry(:key, :value) in response.headers.entries)
          key.toLowerCase(): value,
      },
      bytes: body.takeBytes(),
    );
  }

  static bool _isTemporary(int status) =>
      const {429, 500, 502, 503, 504}.contains(status);

  static Duration? _requestedWait(ApiResponse? response) {
    final seconds = int.tryParse(response?.headers['retry-after'] ?? '');
    if (seconds == null || seconds < 0) return null;
    return Duration(seconds: seconds.clamp(0, 30));
  }
}
