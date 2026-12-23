import 'dart:convert';

import 'package:http/http.dart' as http;

/// A token that must never leave the authorization header.
const testGitHubToken = 'github-test-token-0123456789';

/// An invented repository.
const testRepository = 'example/chairside';

/// The issues and labels of an invented repository.
final class FakeGitHub {
  /// Every issue, open or closed.
  final List<Map<String, Object?>> issues = [];

  /// Every label.
  final Set<String> labels = {};

  /// Every request that arrived.
  final List<http.Request> requests = [];

  /// Set this to a status to make every request fail with it.
  int failWith = 0;

  /// Answers one request.
  Future<http.Response> answer(http.Request request) async {
    requests.add(request);
    if (failWith != 0) return http.Response('{"message": "No."}', failWith);
    final path = request.url.path;
    if (!path.startsWith('/repos/$testRepository/')) {
      throw StateError('Another repository: ${request.url}');
    }
    final body = request.body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(request.body) as Map<String, Object?>;
    switch ((request.method, path.split('/').last)) {
      case ('GET', 'issues'):
        final query = request.url.queryParameters;
        return http.Response(
          jsonEncode([
            for (final issue in issues)
              if ((issue['labels']! as List).contains(query['labels']) &&
                  (query['state'] == 'all' || query['state'] == issue['state']))
                issue,
          ]),
          200,
        );
      case ('POST', 'labels'):
        final isNew = labels.add(body['name']! as String);
        return http.Response('{}', isNew ? 201 : 422);
      case ('POST', 'issues'):
        issues.add({...body, 'state': 'open'});
        return http.Response('{}', 201);
      default:
        throw StateError('Not expected: ${request.method} ${request.url}');
    }
  }
}
