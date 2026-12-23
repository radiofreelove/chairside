import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/sample_stories.dart';

const _token = 'github-test-token-0123456789';

/// The issues and labels of an invented repository.
final class FakeGitHub {
  final List<Map<String, Object?>> issues = [];
  final Set<String> labels = {};
  final List<http.Request> requests = [];
  int failWith = 0;

  Future<http.Response> answer(http.Request request) async {
    requests.add(request);
    if (failWith != 0) return http.Response('{"message": "No."}', failWith);
    final path = request.url.path;
    if (!path.startsWith('/repos/example/chairside/')) {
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

void main() {
  late FakeGitHub gitHub;
  late StringBuffer log;
  setUp(() {
    gitHub = FakeGitHub();
    log = StringBuffer();
  });

  AlertDesk desk({String? token = _token}) => AlertDesk(
    client: MockClient(gitHub.answer),
    log: log,
    token: token,
    repository: token == null ? null : 'example/chairside',
    wait: (_) async {},
  );

  final warning = Alert.spendWarning(
    month: '2027-01',
    spentMicroUsd: 12345678,
    caps: SpendCaps.standard,
  );

  test('opens an issue with its label', () async {
    await desk().raise(warning);
    expect(gitHub.labels, {'spend-warning'});
    expect(gitHub.issues.single, {
      'title': r'Gemini spending passed $12.00 in 2027-01',
      'body':
          'Gemini has cost more than the warning line this month.\n\n'
          r'- Spent in 2027-01: $12.345678'
          '\n'
          r'- Warning line: $12.000000'
          '\n'
          r'- Hard stop: $15.000000'
          '\n\n'
          'Run the spend report to see which days cost most. Calls stop by '
          'themselves at the hard stop.',
      'labels': ['spend-warning'],
      'state': 'open',
    });
    final request = gitHub.requests.first;
    expect(request.headers['Authorization'], 'Bearer $_token');
    expect(request.headers['X-GitHub-Api-Version'], '2022-11-28');
    expect('$log', '::warning::Opened a spend-warning issue.\n');
  });

  test('says a thing once, even after the issue was closed', () async {
    await desk().raise(warning);
    await desk().raise(warning);
    gitHub.issues.single['state'] = 'closed';
    await desk().raise(warning);
    expect(gitHub.issues, hasLength(1));
  });

  test('a new breakdown is reported again once the last is closed', () async {
    final broken = Alert.pipelineHealth(PipelineProblem.repeatedFailure);
    await desk().raise(broken);
    await desk().raise(broken);
    expect(gitHub.issues, hasLength(1));
    gitHub.issues.single['state'] = 'closed';
    await desk().raise(broken);
    expect(gitHub.issues, hasLength(2));
  });

  test('a label that exists is used as it is', () async {
    gitHub.labels.add('spend-warning');
    await desk().raise(warning);
    expect(gitHub.issues, hasLength(1));
  });

  test('a failure at GitHub is noted and stops nothing', () async {
    gitHub.failWith = 500;
    await desk().raise(warning);
    expect(
      '$log',
      '::warning::Could not open a spend-warning issue (HTTP 500).\n',
    );
  });

  test('without GitHub the alert goes to the log', () async {
    await desk(token: null).raise(warning);
    expect(gitHub.requests, isEmpty);
    expect(
      '$log',
      '::warning::spend-warning: Gemini spending passed '
          r'$12.00 in 2027-01'
          '\n',
    );
  });

  group('says only public things about', () {
    test('a held FDA notice', () {
      final alert = Alert.tier1Quarantine(
        url: 'https://www.fda.gov/drugs/example-approval',
        rules: const {RuleId.numberNotInSource, RuleId.wordLimit},
      );
      expect(alert.label, AlertLabel.tier1Quarantine);
      expect(
        alert.title,
        'FDA notice held back: https://www.fda.gov/drugs/example-approval',
      );
      expect(
        alert.body,
        'An FDA notice did not pass every check, so no story was published '
        'about it.\n\n'
        '- Notice: https://www.fda.gov/drugs/example-approval\n'
        '- Failed checks: numberNotInSource, wordLimit\n\n'
        'Read the notice. Nothing has to be done. The story stays '
        'unpublished.',
      );
    });

    test('a notice that needs a person', () {
      final alert = Alert.needsHumanReview(
        story: inventedStory(1),
        notices: const {IntegritySignal.expressionOfConcern},
      );
      expect(alert.title, 'Read a notice about story ${storyId(1)}');
      expect(
        alert.body,
        'A journal or registry published something about the study behind a '
        'live story. The story is still live.\n\n'
        '- Story: ${storyId(1)}\n'
        '- Notice: the journal published an expression of concern\n'
        '- Paper: https://doi.org/10.5555/example.1\n\n'
        'Read the notice. Then run the editorial override workflow with this '
        'story id and choose correct, retract, or dismiss-flag.',
      );
    });

    test('a retraction', () {
      final alert = Alert.retractionExecuted(
        story: inventedStory(1),
        status: RetractionStatus.withdrawn,
      );
      expect(alert.title, 'Took down story ${storyId(1)}');
      expect(alert.label.wire, 'P0-retraction-executed');
      expect(alert.body, contains('- Reason: the paper was withdrawn\n'));
    });

    test('a stop for the rest of the month', () {
      final alert = Alert.spendHalted(
        month: '2027-01',
        spentMicroUsd: 14990000,
        caps: SpendCaps.standard,
      );
      expect(alert.title, 'Gemini calls are stopped for 2027-01');
      expect(alert.body, contains(r'- Spent in 2027-01: $14.990000'));
    });
  });
}
