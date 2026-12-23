import 'package:http/http.dart' as http;

import '../logging/public_exception.dart';
import '../logging/public_text.dart';
import 'api_client.dart';

/// Cloudflare refused a call or gave an answer that makes no sense.
final class CloudflareException implements PublicException {
  /// Creates an exception with a [message] that is safe to print.
  const CloudflareException(
    this.message, {
    this.statusCode,
    this.codes = const [],
  });

  /// What happened, with no secrets in it.
  final String message;

  /// The HTTP status, or null when there was no answer.
  final int? statusCode;

  /// The error codes that Cloudflare gave.
  final List<int> codes;

  @override
  String toString() => message;
}

/// Calls the Cloudflare REST API for one account.
final class CloudflareApi {
  /// Creates a client for the account [accountId].
  CloudflareApi({
    required this.accountId,
    required String apiToken,
    required http.Client client,
    Uri? apiBase,
    Wait? wait,
  }) : _token = apiToken,
       _api = ApiClient(client, wait: wait),
       _base = apiBase ?? Uri.https('api.cloudflare.com', '/client/v4');

  /// The account that every call is for.
  final String accountId;

  final String _token;
  final ApiClient _api;
  final Uri _base;

  /// The address of [path] below this account.
  Uri url(String path, {Map<String, String>? query}) => _base.replace(
    path: '${_base.path}/accounts/$accountId/$path',
    queryParameters: query,
  );

  /// Sends the request that [build] makes and returns its `result`.
  ///
  /// [task] completes the sentence "Cloudflare could not ...". The request
  /// carries the API token unless [bearer] gives another one.
  ///
  /// An error quotes what Cloudflare says about it. That can repeat words from
  /// the request, so a call with [hasPrivateText] keeps only the code.
  Future<Object?> call(
    String task,
    http.BaseRequest Function() build, {
    String? bearer,
    int attempts = 4,
    bool hasPrivateText = false,
  }) async {
    final token = bearer ?? _token;
    final ApiResponse response;
    try {
      response = await _api.send(
        () => build()..headers['Authorization'] = 'Bearer $token',
        attempts: attempts,
      );
    } on ApiUnreachableException catch (error) {
      throw CloudflareException('Cloudflare could not $task. ${error.message}');
    }
    final status = response.statusCode;
    final json = response.json;
    final isFine = status >= 200 && status < 300;
    if (json case {'success': true, 'result': final Object? result}
        when isFine) {
      return result;
    }
    final errors = switch (json) {
      {'errors': final List<Object?> errors} => errors,
      _ => const <Object?>[],
    };
    final details = [
      for (final error in errors.take(3))
        if (error case {'code': final int code, 'message': final String text})
          hasPrivateText
              ? 'Code $code.'
              : '$code ${publicText(text, secrets: [_token, token])}',
    ];
    throw CloudflareException(
      ['Cloudflare could not $task (HTTP $status).', ...details].join(' '),
      statusCode: status,
      codes: [
        for (final error in errors)
          if (error case {'code': final int code}) code,
      ],
    );
  }
}
