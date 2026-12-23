@Tags(['loopback'])
library;

import 'dart:async';
import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import '../support/fake_api_server.dart';

void main() {
  late FakeApiServer server;
  late http.Client client;
  late List<Duration> waits;

  Future<ApiClient> start(
    FutureOr<FakeReply> Function(ReceivedRequest request) answer, {
    Duration timeout = const Duration(seconds: 5),
    int maxResponseBytes = 1000,
  }) async {
    server = await FakeApiServer.start(answer);
    client = http.Client();
    waits = [];
    addTearDown(() async {
      client.close();
      await server.close();
    });
    return ApiClient(
      client,
      timeout: timeout,
      maxResponseBytes: maxResponseBytes,
      wait: (duration) async => waits.add(duration),
    );
  }

  http.Request get() => http.Request('GET', server.base.resolve('/x'));

  test('returns the status, headers, and body', () async {
    final api = await start(
      (_) => reply(404, {'a': 1}, headers: {'X-Thing': 'yes'}),
    );
    final response = await api.send(get);
    expect(response.statusCode, 404);
    expect(response.headers['x-thing'], 'yes');
    expect(response.json, {'a': 1});
  });

  test('gives no JSON for a body that is not JSON', () async {
    final api = await start((_) => reply(200, '<html>'));
    final response = await api.send(get);
    expect(response.json, isNull);
    expect(response.text, '<html>');
  });

  test('sends one request unless told otherwise', () async {
    final api = await start((_) => reply(503, null));
    expect((await api.send(get)).statusCode, 503);
    expect(server.requests, hasLength(1));
  });

  test('tries again after 429 and server errors only', () async {
    for (final status in [429, 500, 502, 503, 504]) {
      final api = await start((_) => reply(status, null));
      expect((await api.send(get, attempts: 3)).statusCode, status);
      expect(server.requests, hasLength(3), reason: '$status');
      expect(waits, const [Duration(seconds: 1), Duration(seconds: 2)]);
    }
    for (final status in [200, 301, 400, 401, 403, 404, 422]) {
      final api = await start((_) => reply(status, null));
      expect((await api.send(get, attempts: 3)).statusCode, status);
      expect(server.requests, hasLength(1), reason: '$status');
    }
  });

  test('waits as long as the server asks, up to 30 seconds', () async {
    for (final (header, seconds) in [
      ('12', 12),
      ('3600', 30),
      ('-5', 1),
      ('soon', 1),
    ]) {
      final api = await start(
        (_) => reply(429, null, headers: {'Retry-After': header}),
      );
      await api.send(get, attempts: 2);
      expect(waits, [Duration(seconds: seconds)], reason: header);
    }
  });

  test('never follows a redirect, which could carry a token away', () async {
    final api = await start(
      (_) => reply(302, null, headers: {'Location': '/elsewhere'}),
    );
    expect((await api.send(get)).statusCode, 302);
    expect(server.lines, ['GET /x']);
  });

  test('stops reading a body that is too large', () async {
    final api = await start((_) => reply(200, 'x' * 1001));
    await expectLater(api.send(get), throwsA(isA<ApiUnreachableException>()));
  });

  test('gives up on a server that does not answer in time', () async {
    final never = Completer<FakeReply>();
    addTearDown(() => never.complete(reply(200, null)));
    final api = await start(
      (_) => never.future,
      timeout: const Duration(milliseconds: 100),
    );
    await expectLater(api.send(get), throwsA(isA<ApiUnreachableException>()));
  });

  group('reports an answer that nobody can read', () {
    Future<void> isReported(Uri url) async {
      final client = http.Client();
      addTearDown(client.close);
      final waits = <Duration>[];
      final api = ApiClient(client, wait: (it) async => waits.add(it));
      await expectLater(
        api.send(() => http.Request('GET', url), attempts: 2),
        throwsA(isA<ApiUnreachableException>()),
      );
      expect(waits, hasLength(1), reason: 'the next try may work');
    }

    test('because it was damaged on the way', () async {
      final raw = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => raw.close(force: true));
      raw.listen((request) async {
        request.response.headers.set('content-encoding', 'gzip');
        request.response.write('This was never packed.');
        await request.response.close();
      });
      await isReported(Uri.parse('http://127.0.0.1:${raw.port}/x'));
    });

    test('because no secure connection came about', () async {
      final raw = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(raw.close);
      raw.listen((socket) {
        socket.write('This is no secure connection.');
        unawaited(socket.close());
      });
      await isReported(Uri.parse('https://127.0.0.1:${raw.port}/x'));
    });
  });

  test('tries again after a broken connection, then reports it', () async {
    final api = await start((_) => reply(200, null));
    await server.close();
    await expectLater(
      api.send(get, attempts: 2),
      throwsA(isA<ApiUnreachableException>()),
    );
    expect(waits, hasLength(1));
  });
}
