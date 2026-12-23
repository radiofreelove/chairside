import 'dart:convert';

import 'package:http/http.dart' as http;

import '../http/api_client.dart';
import '../json/json_at.dart';
import 'alert.dart';

/// Tells the owner about the few things that need a person.
///
/// Alerts become GitHub issues. An alert that cannot be delivered is noted in
/// the log and never stops the work that raised it.
final class AlertDesk {
  /// Creates a desk. Without a [token] alerts only go to [log].
  AlertDesk({
    required http.Client client,
    required this._log,
    required this._token,
    required this._repository,
    Wait? wait,
  }) : _api = ApiClient(client, wait: wait);

  final ApiClient _api;
  final StringSink _log;
  final String? _token;
  final String? _repository;

  /// Opens an issue for [alert], unless there already is one.
  Future<void> raise(Alert alert) async {
    final label = alert.label.wire;
    if (_token == null || _repository == null) {
      _log.writeln('::warning::$label: ${alert.title}');
      return;
    }
    try {
      if (await _isKnown(alert)) return;
      await _call('POST', 'labels', {
        'name': label,
        'color': alert.label.color,
        'description': alert.label.description,
      }, 422);
      await _call('POST', 'issues', {
        'title': alert.title,
        'body': alert.body,
        'labels': [label],
      });
      _log.writeln('::warning::Opened a $label issue.');
    } on _GitHubException catch (error) {
      _log.writeln('::warning::Could not open a $label issue ($error).');
    }
  }

  Future<bool> _isKnown(Alert alert) async {
    final query = Uri(
      queryParameters: {
        'labels': alert.label.wire,
        'state': alert.canRepeat ? 'open' : 'all',
        'per_page': '100',
      },
    ).query;
    final issues = await _call('GET', 'issues?$query');
    return issues is List<Object?> &&
        issues.any((issue) => jsonAt<String>(issue, 'title') == alert.title);
  }

  Future<Object?> _call(
    String method,
    String path, [
    Map<String, Object?>? body,
    int? alsoFine,
  ]) async {
    final ApiResponse response;
    try {
      response = await _api.send(() {
        final request = http.Request(
          method,
          Uri.parse('https://api.github.com/repos/$_repository/$path'),
        );
        request.headers.addAll({
          'Accept': 'application/vnd.github+json',
          'Authorization': 'Bearer $_token',
          'User-Agent': 'chairside-pipeline',
          'X-GitHub-Api-Version': '2022-11-28',
        });
        if (body != null) request.body = jsonEncode(body);
        return request;
      }, attempts: 3);
    } on ApiUnreachableException {
      throw const _GitHubException('no answer');
    }
    final status = response.statusCode;
    if (status >= 300 && status != alsoFine) {
      throw _GitHubException('HTTP $status');
    }
    return response.json;
  }
}

final class _GitHubException implements Exception {
  const _GitHubException(this.message);

  final String message;

  @override
  String toString() => message;
}
