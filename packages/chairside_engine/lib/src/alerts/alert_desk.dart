import 'dart:convert';

import 'package:http/http.dart' as http;

import '../http/api_client.dart';
import '../json/json_at.dart';
import '../pipeline/worker_queue.dart';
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
  Future<void> raise(Alert alert) => raiseAll([alert]);

  /// Opens issues for [alerts], grouping lookups and labels within this batch.
  ///
  /// Requests run with bounded concurrency and isolate GitHub failures so one
  /// error never stops other alerts from being delivered.
  Future<void> raiseAll(Iterable<Alert> alerts) async {
    final batch = alerts.toList();
    if (batch.isEmpty) return;
    if (_token == null || _repository == null) {
      for (final alert in batch) {
        _log.writeln('::warning::${alert.label.wire}: ${alert.title}');
      }
      return;
    }

    final groups = <(AlertLabel, bool), List<Alert>>{};
    for (final alert in batch) {
      (groups[(alert.label, alert.canRepeat)] ??= []).add(alert);
    }

    final groupEntries = groups.entries.toList();
    final knownByGroup = await runBounded(groupEntries, (entry) async {
      final (label, canRepeat) = entry.key;
      try {
        return await _knownTitles(label, canRepeat);
      } on _GitHubException catch (error) {
        for (var i = 0; i < entry.value.length; i++) {
          _log.writeln(
            '::warning::Could not open a ${label.wire} issue ($error).',
          );
        }
        return null;
      }
    }, limit: studiesAtOnce);

    final knownForKey = <(AlertLabel, bool), Set<String>>{
      for (final (index, entry) in groupEntries.indexed)
        entry.key: ?knownByGroup[index],
    };

    final toOpen = <Alert>[];
    final seen = <(AlertLabel, String)>{};
    for (final alert in batch) {
      final known = knownForKey[(alert.label, alert.canRepeat)];
      if (known == null || known.contains(alert.title)) continue;
      if (seen.add((alert.label, alert.title))) {
        toOpen.add(alert);
      }
    }
    if (toOpen.isEmpty) return;

    final labels = {for (final alert in toOpen) alert.label}.toList();
    final labelErrors = await runBounded(labels, (label) async {
      try {
        await _call('POST', 'labels', {
          'name': label.wire,
          'color': label.color,
          'description': label.description,
        }, 422);
        return null;
      } on _GitHubException catch (error) {
        return error;
      }
    }, limit: studiesAtOnce);

    final failedLabels = <AlertLabel, _GitHubException>{
      for (final (index, label) in labels.indexed) label: ?labelErrors[index],
    };

    final readyToOpen = <Alert>[];
    for (final alert in toOpen) {
      if (failedLabels[alert.label] case final error?) {
        _log.writeln(
          '::warning::Could not open a ${alert.label.wire} issue ($error).',
        );
      } else {
        readyToOpen.add(alert);
      }
    }

    await runBounded(readyToOpen, (alert) async {
      final label = alert.label.wire;
      try {
        await _call('POST', 'issues', {
          'title': alert.title,
          'body': alert.body,
          'labels': [label],
        });
        _log.writeln('::warning::Opened a $label issue.');
      } on _GitHubException catch (error) {
        _log.writeln('::warning::Could not open a $label issue ($error).');
      }
    }, limit: studiesAtOnce);
  }

  Future<Set<String>> _knownTitles(AlertLabel label, bool canRepeat) async {
    final query = Uri(
      queryParameters: {
        'labels': label.wire,
        'state': canRepeat ? 'open' : 'all',
        'per_page': '100',
      },
    ).query;
    final issues = await _call('GET', 'issues?$query');
    return {
      if (issues is List<Object?>)
        for (final issue in issues) ?jsonAt<String>(issue, 'title'),
    };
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
