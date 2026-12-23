@Tags(['loopback'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fake_api_server.dart';

const _headersText = '/*\n  X-Content-Type-Options: nosniff\n';
const _token = 'test-token-that-must-stay-secret';
const _session =
    '/client/v4/accounts/account-1/workers/scripts/'
    'chairside-site/assets-upload-session';
const _upload =
    '/client/v4/accounts/account-1/workers/assets/upload?base64=true';
const _script = '/client/v4/accounts/account-1/workers/scripts/chairside-site';

Uint8List _bytes(String text) => utf8.encode(text);

final _html = _bytes('<h1>Rest easy.</h1>\n');
final _css = _bytes(':root{color-scheme:light dark}\n');

FakeReply _ok(Object? result, {int status = 200}) =>
    reply(status, {'success': true, 'errors': <Object?>[], 'result': result});

FakeReply _failed(int status, String message, {Map<String, String>? headers}) =>
    reply(status, {
      'success': false,
      'errors': [
        {'code': 10021, 'message': message},
      ],
      'result': null,
    }, headers: headers);

void main() {
  group('assetHash', () {
    // Expected values come from the Python `blake3` package.
    test('matches another BLAKE3 implementation', () {
      expect(
        assetHash('/index.html', _html),
        '080fe2209b02c7e6279285238d7e7bf9',
      );
      expect(
        assetHash(
          '/fonts/a.woff2',
          Uint8List.fromList([for (var i = 0; i < 5120; i++) i % 256]),
        ),
        '5488b713a029e2f1b9a22d3685abe83c',
      );
    });

    test('depends on the extension and not on the folder', () {
      expect(
        assetHash('/deep/er/other.html', _html),
        assetHash('/index.html', _html),
      );
      expect(
        assetHash('/index.css', _html),
        'c0c2879ddd0b4cd6725b9c9d7efbafe7',
      );
    });

    test('works without an extension', () {
      expect(
        assetHash('/.well-known/x', _bytes('x')),
        'c89c27f28e24f706b72c408fe1d6537a',
      );
    });
  });

  group('deploy', () {
    late FakeApiServer server;
    late http.Client client;
    late List<Duration> waits;

    Future<void> start(
      FakeReply Function(ReceivedRequest request) answer,
    ) async {
      server = await FakeApiServer.start(answer);
      client = http.Client();
      waits = [];
      addTearDown(() async {
        client.close();
        await server.close();
      });
    }

    DirectUpload uploader() => DirectUpload(
      accountId: 'account-1',
      apiToken: _token,
      client: client,
      apiBase: server.base.replace(path: '/client/v4'),
      wait: (duration) async => waits.add(duration),
    );

    final files = {
      '/index.html': _html,
      '/about.html': _html,
      '/assets/styles.css': _css,
    };

    test('sends the manifest, each bucket, and then only metadata', () async {
      final html = assetHash('/index.html', _html);
      final css = assetHash('/assets/styles.css', _css);
      await start(
        (request) => switch (request.uri.toString()) {
          _session => _ok({
            'jwt': 'upload-jwt',
            'buckets': [
              [html],
              [css],
            ],
          }),
          _upload when request.text.contains(css) => _ok({
            'jwt': 'completion-jwt',
          }, status: 201),
          _upload => _ok(<String, Object?>{}, status: 202),
          _script => _ok({'id': 'chairside-site'}),
          _ => _failed(404, 'No route'),
        },
      );

      final report = await uploader().deploy(
        StaticWorker.site,
        StaticFiles(files: files, headers: _headersText),
      );
      expect(report.fileCount, 3);
      expect(report.uploadedCount, 2);
      expect(server.lines, [
        'POST $_session',
        'POST $_upload',
        'POST $_upload',
        'PUT $_script',
      ]);

      final [session, first, second, script] = server.requests;
      expect(session.headers['authorization'], 'Bearer $_token');
      expect(session.json, {
        'manifest': {
          '/index.html': {'hash': html, 'size': _html.length},
          '/about.html': {'hash': html, 'size': _html.length},
          '/assets/styles.css': {'hash': css, 'size': _css.length},
        },
      });

      expect(first.headers['authorization'], 'Bearer upload-jwt');
      final page = first.parts.single;
      expect(page.name, html);
      expect(page.filename, html);
      expect(page.contentType, 'text/html; charset=utf-8');
      expect(base64Decode(page.text), _html);
      expect(second.parts.single.contentType, 'text/css; charset=utf-8');

      expect(script.headers['authorization'], 'Bearer $_token');
      final metadata = script.parts.single;
      expect(metadata.name, 'metadata');
      expect(jsonDecode(metadata.text), {
        'assets': {
          'jwt': 'completion-jwt',
          'config': {
            'html_handling': 'auto-trailing-slash',
            'not_found_handling': '404-page',
            '_headers': _headersText,
          },
        },
      });
    });

    test('serves the edition with no HTML handling', () async {
      await start(
        (request) => request.uri.path.endsWith('assets-upload-session')
            ? _ok({'jwt': 'all-known', 'buckets': <Object?>[]})
            : _ok(null),
      );
      await uploader().deploy(
        StaticWorker.edition,
        StaticFiles(
          files: {'/edition/v1/latest.json': _bytes('{}')},
          headers: _headersText,
        ),
      );
      final script = server.requests.last;
      expect(
        script.uri.path,
        '/client/v4/accounts/account-1/workers/scripts/chairside-edition',
      );
      expect(jsonDecode(script.parts.single.text), {
        'assets': {
          'jwt': 'all-known',
          'config': {
            'html_handling': 'none',
            'not_found_handling': 'none',
            '_headers': _headersText,
          },
        },
      });
    });

    test('uploads nothing when Cloudflare has every file', () async {
      await start(
        (request) => request.uri.path.endsWith('assets-upload-session')
            ? _ok({'jwt': 'first-jwt', 'buckets': <Object?>[]})
            : _ok(null),
      );
      final report = await uploader().deploy(
        StaticWorker.site,
        StaticFiles(files: files, headers: _headersText),
      );
      expect(report.uploadedCount, 0);
      expect(server.lines, ['POST $_session', 'PUT $_script']);
      expect(server.requests.last.text, contains('"jwt":"first-jwt"'));
    });

    test('stops at a refusal and keeps the token out of the message', () async {
      await start(
        (_) => _failed(403, 'Token $_token is not allowed.\u001b[31m'),
      );
      await expectLater(
        uploader().deploy(
          StaticWorker.site,
          StaticFiles(files: files, headers: _headersText),
        ),
        throwsA(
          isA<DeployException>()
              .having((e) => e.message, 'message', contains('403'))
              .having((e) => e.message, 'message', contains('10021'))
              .having((e) => e.message, 'message', isNot(contains(_token)))
              .having((e) => e.message, 'message', isNot(contains('\u001b'))),
        ),
      );
      expect(server.lines, ['POST $_session']);
      expect(waits, isEmpty);
    });

    test('tries again after a server error', () async {
      var calls = 0;
      await start((request) {
        calls++;
        if (calls == 1) return _failed(500, 'Try later');
        if (calls == 2) {
          return _failed(429, 'Slow down', headers: {'retry-after': '7'});
        }
        return request.method == 'PUT'
            ? _ok(null)
            : _ok({'jwt': 'jwt', 'buckets': <Object?>[]});
      });
      await uploader().deploy(
        StaticWorker.site,
        StaticFiles(files: files, headers: _headersText),
      );
      expect(server.requests, hasLength(4));
      expect(waits, [const Duration(seconds: 1), const Duration(seconds: 7)]);
    });

    test('gives up when the server keeps failing', () async {
      await start((_) => _failed(503, 'Down'));
      await expectLater(
        uploader().deploy(
          StaticWorker.site,
          StaticFiles(files: files, headers: _headersText),
        ),
        throwsA(isA<DeployException>()),
      );
      expect(server.requests, hasLength(4));
    });

    test('never goes live after a failed upload', () async {
      final html = assetHash('/index.html', _html);
      await start(
        (request) => request.uri.path.endsWith('assets-upload-session')
            ? _ok({
                'jwt': 'upload-jwt',
                'buckets': [
                  [html],
                ],
              })
            : _failed(400, 'Bad hash'),
      );
      await expectLater(
        uploader().deploy(
          StaticWorker.site,
          StaticFiles(files: files, headers: _headersText),
        ),
        throwsA(isA<DeployException>()),
      );
      expect(server.lines, ['POST $_session', 'POST $_upload']);
    });

    test('refuses a request for a file that it does not have', () async {
      await start(
        (_) => _ok({
          'jwt': 'upload-jwt',
          'buckets': [
            ['0' * 32],
          ],
        }),
      );
      await expectLater(
        uploader().deploy(
          StaticWorker.site,
          StaticFiles(files: files, headers: _headersText),
        ),
        throwsA(isA<DeployException>()),
      );
      expect(server.requests, hasLength(1));
    });

    test('refuses to finish without a completion token', () async {
      final html = assetHash('/index.html', _html);
      await start(
        (request) => request.uri.path.endsWith('assets-upload-session')
            ? _ok({
                'jwt': 'upload-jwt',
                'buckets': [
                  [html],
                ],
              })
            : _ok(<String, Object?>{}, status: 202),
      );
      await expectLater(
        uploader().deploy(
          StaticWorker.site,
          StaticFiles(files: files, headers: _headersText),
        ),
        throwsA(isA<DeployException>()),
      );
      expect(server.lines.where((line) => line.startsWith('PUT')), isEmpty);
    });

    test('refuses an answer that is not the documented shape', () async {
      for (final json in <Object?>[
        '<html>Gateway</html>',
        {'success': true, 'result': null},
        {
          'success': true,
          'result': {'jwt': '', 'buckets': <Object?>[]},
        },
        {
          'success': true,
          'result': {'jwt': 'x', 'buckets': 'none'},
        },
        {
          'success': false,
          'result': {'jwt': 'x', 'buckets': <Object?>[]},
        },
      ]) {
        await start((_) => reply(200, json));
        await expectLater(
          uploader().deploy(
            StaticWorker.site,
            StaticFiles(files: files, headers: _headersText),
          ),
          throwsA(isA<DeployException>()),
          reason: '$json',
        );
        expect(server.requests, hasLength(1));
      }
    });
  });

  group('StaticFiles', () {
    late Directory folder;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('chairside_deploy_');
      addTearDown(() => folder.deleteSync(recursive: true));
    });

    void write(String path, String text) => File(p.join(folder.path, path))
      ..createSync(recursive: true)
      ..writeAsStringSync(text);

    test('reads a folder and takes the header rules out of it', () {
      write('_headers', _headersText);
      write('index.html', '<h1>Rest easy.</h1>\n');
      write('.well-known/security.txt', 'Contact: x');
      final files = StaticFiles.readFolder(folder);
      expect(files.headers, _headersText);
      expect(files.files.keys, ['/.well-known/security.txt', '/index.html']);
    });

    test('refuses a folder with no header rules', () {
      write('index.html', 'x');
      expect(
        () => StaticFiles.readFolder(folder),
        throwsA(isA<DeployException>()),
      );
    });

    test('refuses a file type that the site never uses', () {
      write('_headers', _headersText);
      write('app.js', 'alert(1)');
      expect(
        () => StaticFiles.readFolder(folder),
        throwsA(
          isA<DeployException>().having(
            (e) => e.message,
            'message',
            contains('/app.js'),
          ),
        ),
      );
    });

    test('refuses a link to a file somewhere else', () {
      write('_headers', _headersText);
      write('index.html', 'x');
      Link(p.join(folder.path, 'passwd.txt')).createSync('/etc/passwd');
      expect(
        () => StaticFiles.readFolder(folder),
        throwsA(isA<DeployException>()),
      );
    });

    test('refuses an empty set of files or empty header rules', () {
      expect(
        () => StaticFiles(files: const {}, headers: _headersText),
        throwsA(isA<DeployException>()),
      );
      expect(
        () => StaticFiles(files: {'/index.html': _html}, headers: ' \n'),
        throwsA(isA<DeployException>()),
      );
      expect(
        () => StaticFiles(files: {'index.html': _html}, headers: _headersText),
        throwsA(isA<DeployException>()),
      );
    });
  });
}
