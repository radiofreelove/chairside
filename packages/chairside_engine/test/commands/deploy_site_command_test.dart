import 'dart:convert';
import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';
import '../support/run_engine.dart';

const _token = 'site-token-that-must-stay-secret';
const _environment = {
  'CLOUDFLARE_ACCOUNT_ID': 'account-1',
  'CLOUDFLARE_API_TOKEN': _token,
};

void main() {
  late Directory root;
  late List<http.Request> requests;

  setUp(() {
    root = copyOfRepository(['edge']);
    requests = [];
    addTearDown(() => root.deleteSync(recursive: true));
  });

  void write(String path, String text) => File(p.join(root.path, path))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  void writeSite() {
    File(p.join(root.path, 'edge/site_headers')).copySync(
      (File(
        p.join(root.path, 'build/site/_headers'),
      )..parent.createSync(recursive: true)).path,
    );
    write('build/site/index.html', '<h1>Home</h1>');
    write('build/site/404.html', '<h1>Not here</h1>');
  }

  /// Cloudflare's API and the live website in one.
  Future<http.Response> answer(http.Request request) async {
    requests.add(request);
    if (request.url.host == 'api.cloudflare.com') {
      return http.Response(
        jsonEncode({
          'success': true,
          'errors': <Object?>[],
          'result': {'jwt': 'jwt', 'buckets': <Object?>[]},
        }),
        200,
      );
    }
    final isHome = request.url.path == '/';
    final rules = HeaderRules.parse(
      File(p.join(root.path, 'edge/site_headers')).readAsStringSync(),
    );
    return http.Response(
      isHome ? '<h1>Home</h1>' : '<h1>Not here</h1>',
      isHome ? 200 : 404,
      headers: {'content-type': 'text/html', ...rules.headersFor(request.url)},
    );
  }

  Future<EngineResult> deploy({
    List<String> arguments = const [],
    Map<String, String> environment = _environment,
    Future<http.Response> Function(http.Request request)? answers,
  }) => runInProcess(
    ['deploy-site', '--folder', 'build/site', ...arguments],
    root: root,
    environment: environment,
    answer: answers ?? answer,
  );

  test('publishes the folder and then checks the live site', () async {
    writeSite();
    final result = await deploy();
    expect(result.err, isEmpty);
    expect(result.exitCode, 0);
    expect(result.out, contains('2 files'));
    expect(requests.map((request) => request.url.host).toSet(), {
      'api.cloudflare.com',
      'readchairside.com',
      'preview.readchairside.com',
    });
    expect(
      requests.first.url.path,
      '/client/v4/accounts/account-1/workers/scripts/chairside-site/'
      'assets-upload-session',
    );
  });

  test('sends the Cloudflare token only to Cloudflare', () async {
    writeSite();
    await deploy();
    for (final request in requests) {
      expect(
        request.headers.containsKey('Authorization'),
        request.url.host == 'api.cloudflare.com',
        reason: '${request.url}',
      );
    }
  });

  test('only looks at the live site with --check-only', () async {
    writeSite();
    final result = await deploy(
      arguments: ['--check-only'],
      environment: const {},
    );
    expect(result.exitCode, 0);
    expect(
      requests.map((request) => request.url.host),
      isNot(contains('api.cloudflare.com')),
    );
  });

  test('fails when the live site is not what was published', () async {
    writeSite();
    final result = await deploy(
      answers: (request) async {
        final response = await answer(request);
        return request.url.host == 'api.cloudflare.com'
            ? response
            : http.Response('$response<script>', 200);
      },
    );
    expect(result.exitCode, 1);
    expect(result.err, contains('there is a script'));
  });

  test('names a missing variable and sends nothing', () async {
    writeSite();
    for (final name in _environment.keys) {
      final result = await deploy(environment: {..._environment, name: ' '});
      expect(result.exitCode, 1);
      expect(result.err, contains(name));
      expect(result.err, isNot(contains(_token)));
    }
    expect(requests, isEmpty);
  });

  test('refuses header rules that are not the reviewed ones', () async {
    writeSite();
    write('build/site/_headers', '/*\n  X-Frame-Options: DENY\n');
    final result = await deploy();
    expect(result.exitCode, 1);
    expect(result.err, contains('edge/site_headers'));
    expect(requests, isEmpty);
  });

  test('refuses a page with a script', () async {
    writeSite();
    write('build/site/about.html', '<h1>About</h1><Script>alert(1)</script>');
    final result = await deploy();
    expect(result.exitCode, 1);
    expect(result.err, contains('/about.html'));
    expect(requests, isEmpty);
  });

  test('says what to do when nothing was built', () async {
    final result = await deploy();
    expect(result.exitCode, 1);
    expect(result.err, contains('dart run chairside_site'));
    expect(requests, isEmpty);
  });

  test('names an unexpected error but never prints what it says', () async {
    writeSite();
    final result = await deploy(
      answers: (_) => throw StateError('the token is $_token'),
    );
    expect(result.exitCode, 1);
    expect(result.err, contains('StateError'));
    expect(result.err, contains('deploy_site_command'));
    expect('${result.out}${result.err}', isNot(contains(_token)));
  });

  test('reports a refusal without the token', () async {
    writeSite();
    final result = await deploy(
      answers: (_) async => http.Response(
        jsonEncode({
          'success': false,
          'errors': [
            {'code': 10000, 'message': 'Bad token $_token'},
          ],
          'result': null,
        }),
        403,
      ),
    );
    expect(result.exitCode, 1);
    expect(result.err, contains('403'));
    expect('${result.out}${result.err}', isNot(contains(_token)));
  });
}
