@Tags(['loopback'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/fake_api_server.dart';

final _public4 = InternetAddress('93.184.215.14');
final _public6 = InternetAddress('2606:2800:21f:cb07:6820:80da:af6b:8b2c');

void main() {
  late FakeApiServer server;
  late List<({String address, String host})> connections;
  late List<Duration> waits;
  late Duration now;

  /// A client whose every connection ends at a server on this machine.
  Future<SafeHttpClient> start(
    FutureOr<FakeReply> Function(ReceivedRequest request) answer, {
    Map<String, List<InternetAddress>> hosts = const {},
    Set<String> unreachable = const {},
    Duration timeout = const Duration(seconds: 5),
    int maxBytes = 1000,
  }) async {
    server = await FakeApiServer.start(answer);
    addTearDown(server.close);
    connections = [];
    waits = [];
    now = Duration.zero;
    final client = SafeHttpClient(
      timeout: timeout,
      maxBytes: maxBytes,
      lookup: (host) async => hosts[host] ?? [_public4],
      connect: (address, host) {
        connections.add((address: address.address, host: host));
        if (unreachable.contains(address.address)) {
          throw const SocketException('Network is unreachable');
        }
        return Socket.startConnect(server.base.host, server.base.port);
      },
      wait: (duration) async {
        waits.add(duration);
        now += duration;
      },
      elapsed: () => now,
    );
    addTearDown(client.close);
    return client;
  }

  Matcher refuses(String words) => throwsA(
    isA<PageFetchException>().having((e) => '$e', 'message', contains(words)),
  );

  group('a page', () {
    test('comes back with its status, address, headers, and text', () async {
      final client = await start(
        (_) => reply(200, 'Hello', headers: {'X-Thing': 'yes'}),
      );
      final url = Uri.parse('https://www.fda.gov/a/b?c=d');
      final page = await client.fetch(url);
      expect(page.statusCode, 200);
      expect(page.url, url);
      expect(page.headers['x-thing'], 'yes');
      expect(page.text, 'Hello');
      expect(server.lines, ['GET /a/b?c=d']);
    });

    test('is asked for by name, with no cookies and no secrets', () async {
      final client = await start((_) => reply(200, 'ok'));
      await client.fetch(Uri.parse('https://www.fda.gov/'));
      final headers = server.requests.single.headers;
      expect(
        headers['user-agent'],
        'chairside-pipeline/3.0 '
        '(+https://readchairside.com; editorial@readchairside.com)',
      );
      expect(headers['host'], 'www.fda.gov');
      expect(headers.keys, isNot(contains('cookie')));
      expect(headers.keys, isNot(contains('authorization')));
    });

    test('in an older character set is read with that set', () async {
      final client = await start(
        (_) => reply(
          200,
          latin1.decode(utf8.encode('caf\u00e9')),
          headers: {'content-type': 'text/html; charset=iso-8859-1'},
        ),
      );
      final page = await client.fetch(Uri.parse('https://www.fda.gov/'));
      expect(page.text, 'caf\u00c3\u00a9');
    });

    test('with an error status is still returned', () async {
      final client = await start((_) => reply(404, 'gone'));
      final page = await client.fetch(Uri.parse('https://www.fda.gov/x'));
      expect(page.statusCode, 404);
      expect(server.requests, hasLength(1));
    });

    test('over the size limit is cut off', () async {
      final client = await start((_) => reply(200, 'x' * 1001));
      await expectLater(
        client.fetch(Uri.parse('https://www.fda.gov/x')),
        refuses('www.fda.gov sent more than 1000 bytes'),
      );
    });

    test('that is too large only after unpacking is cut off', () async {
      final packed = gzip.encode(List.filled(200000, 0x20));
      expect(packed.length, lessThan(1000));
      final raw = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => raw.close(force: true));
      raw.listen((request) async {
        request.response.headers.set('content-encoding', 'gzip');
        request.response.add(packed);
        await request.response.close();
      });
      final client = SafeHttpClient(
        maxBytes: 1000,
        lookup: (_) async => [_public4],
        connect: (_, _) => Socket.startConnect(raw.address, raw.port),
      );
      addTearDown(client.close);
      await expectLater(
        client.fetch(Uri.parse('https://www.fda.gov/x')),
        refuses('more than 1000 bytes'),
      );
    });

    test('that was damaged on the way is given up', () async {
      final client = await start(
        (_) => reply(
          200,
          'This was never packed.',
          headers: {'content-encoding': 'gzip'},
        ),
      );
      await expectLater(
        client.fetch(Uri.parse('https://www.fda.gov/x')),
        refuses('www.fda.gov sent a damaged page'),
      );
    });

    test('that never ends is given up', () async {
      final never = Completer<FakeReply>();
      final client = await start(
        (_) => never.future,
        timeout: const Duration(milliseconds: 80),
      );
      await expectLater(
        client.fetch(Uri.parse('https://www.fda.gov/x')),
        refuses('www.fda.gov did not answer in time'),
      );
      never.complete(reply(200, 'late'));
    });
  });

  group('refuses to open', () {
    for (final (url, words) in [
      ('http://www.fda.gov/', 'not https'),
      ('ftp://www.fda.gov/', 'not https'),
      ('https://www.fda.gov:8443/', 'port'),
      ('https://user@www.fda.gov/', 'user name'),
      ('https://user:pass@www.fda.gov/', 'user name'),
      ('https://127.0.0.1/', 'not a public name'),
      ('https://[::1]/', 'not a public name'),
      ('https://93.184.215.14/', 'not a public name'),
      ('https://2130706433/', 'not a public name'),
      ('https://127.1/', 'not a public name'),
      ('https://0x7f.0x1/', 'not a public name'),
      ('https://localhost/', 'not a public name'),
      ('https://a.localhost/', 'not a public name'),
      ('https://printer.local/', 'not a public name'),
      ('https://metadata.google.internal/', 'not a public name'),
      ('https://router.home.arpa/', 'not a public name'),
      ('https://intranet/', 'not a public name'),
      ('https://www.fda.gov./', 'not a public name'),
    ]) {
      test(url, () async {
        final client = await start((_) => reply(200, 'ok'));
        await expectLater(client.fetch(Uri.parse(url)), refuses(words));
        expect(connections, isEmpty);
      });
    }

    test('a name with even one private address', () async {
      final client = await start(
        (_) => reply(200, 'ok'),
        hosts: {
          'rebind.example.org': [_public4, InternetAddress('10.0.0.5')],
        },
      );
      await expectLater(
        client.fetch(Uri.parse('https://rebind.example.org/')),
        refuses('rebind.example.org has an address that is not public'),
      );
      expect(connections, isEmpty);
    });

    test('a name with no address', () async {
      final client = await start(
        (_) => reply(200, 'ok'),
        hosts: {'gone.example.org': []},
      );
      await expectLater(
        client.fetch(Uri.parse('https://gone.example.org/')),
        refuses('gone.example.org has no address'),
      );
    });
  });

  group('a connection', () {
    test('goes to the checked address and names the host', () async {
      final client = await start((_) => reply(200, 'ok'));
      await client.fetch(Uri.parse('https://www.fda.gov/'));
      expect(connections, [(address: '93.184.215.14', host: 'www.fda.gov')]);
    });

    test('tries the next address when one cannot be reached', () async {
      final client = await start(
        (_) => reply(200, 'ok'),
        hosts: {
          'www.ema.europa.eu': [_public6, _public4],
        },
        unreachable: {_public6.address},
      );
      final page = await client.fetch(Uri.parse('https://www.ema.europa.eu/'));
      expect(page.statusCode, 200);
      expect(
        [for (final connection in connections) connection.address],
        [_public6.address, _public4.address],
      );
    });

    test('gives up when no address can be reached', () async {
      final client = await start(
        (_) => reply(200, 'ok'),
        unreachable: {_public4.address},
      );
      await expectLater(
        client.fetch(Uri.parse('https://www.fda.gov/')),
        refuses('The connection to www.fda.gov failed'),
      );
    });

    test(
      'reuses one keep-alive socket across repeated requests to one host',
      () async {
        final client = await start((request) => reply(200, request.uri.path));
        for (var i = 1; i <= 4; i++) {
          final page = await client.fetch(
            Uri.parse('https://www.fda.gov/page-$i'),
          );
          expect(page.statusCode, 200);
          expect(page.text, '/page-$i');
        }
        expect(server.requests, hasLength(4));
        expect(connections, [(address: _public4.address, host: 'www.fda.gov')]);
      },
    );

    test('closes cleanly before and after requests', () async {
      final client = await start((_) => reply(200, 'ok'));
      client.close();
      final page = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(page.statusCode, 200);
      client.close();
    });
  });

  group('redirects', () {
    test('are followed and checked one by one', () async {
      final client = await start(
        (request) => switch (request.uri.path) {
          '/a' => reply(301, null, headers: {'location': '/b'}),
          '/b' => reply(
            302,
            null,
            headers: {'location': 'https://www.cancer.gov/c'},
          ),
          _ => reply(200, 'there'),
        },
      );
      final page = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(page.text, 'there');
      expect('${page.url}', 'https://www.cancer.gov/c');
      expect(server.lines, ['GET /a', 'GET /b', 'GET /c']);
      expect(
        [for (final connection in connections) connection.host],
        ['www.fda.gov', 'www.cancer.gov'],
      );
    });

    for (final (target, words) in [
      ('http://www.fda.gov/b', 'not https'),
      ('https://169.254.169.254/latest/meta-data', 'not a public name'),
      ('https://inside.example.org/', 'an address that is not public'),
      ('//localhost/x', 'not a public name'),
    ]) {
      test('to $target are refused', () async {
        final client = await start(
          (_) => reply(302, null, headers: {'location': target}),
          hosts: {
            'inside.example.org': [InternetAddress('192.168.0.4')],
          },
        );
        await expectLater(
          client.fetch(Uri.parse('https://www.fda.gov/a')),
          refuses(words),
        );
        expect(connections, hasLength(1));
      });
    }

    test('stop after five', () async {
      final client = await start(
        (request) => reply(302, null, headers: {'location': '/again'}),
      );
      await expectLater(
        client.fetch(Uri.parse('https://www.fda.gov/a')),
        refuses('www.fda.gov redirected more than 5 times'),
      );
      expect(server.requests, hasLength(6));
    });
  });

  group('a busy server', () {
    for (final status in [429, 502, 503, 504]) {
      test('that answers $status is asked twice more', () async {
        final client = await start((_) => reply(status, null));
        final page = await client.fetch(Uri.parse('https://www.fda.gov/a'));
        expect(page.statusCode, status);
        expect(server.requests, hasLength(3));
      });
    }

    test('gets the pause it asks for', () async {
      final client = await start(
        (_) => server.requests.length == 1
            ? reply(503, null, headers: {'retry-after': '7'})
            : reply(200, 'ok'),
      );
      final page = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(page.statusCode, 200);
      expect(waits, [const Duration(seconds: 7)]);
    });

    test('that wants more than 30 seconds is left alone', () async {
      final client = await start(
        (_) => reply(429, null, headers: {'retry-after': '31'}),
      );
      final page = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(page.statusCode, 429);
      expect(server.requests, hasLength(1));
      expect(waits, isEmpty);
    });
  });

  group('two requests to one host', () {
    test('are kept apart, and other hosts do not wait', () async {
      final client = await start((_) => reply(200, 'ok'));
      const spacing = Duration(milliseconds: 400);
      await client.fetch(
        Uri.parse('https://eutils.ncbi.nlm.nih.gov/a'),
        spacing: spacing,
      );
      await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(waits, isEmpty);
      await client.fetch(
        Uri.parse('https://eutils.ncbi.nlm.nih.gov/b'),
        spacing: spacing,
      );
      expect(waits, [spacing]);
    });

    test('are 250 ms apart unless told otherwise', () async {
      final client = await start((_) => reply(200, 'ok'));
      await client.fetch(Uri.parse('https://www.fda.gov/a'));
      now += const Duration(milliseconds: 100);
      await client.fetch(Uri.parse('https://www.fda.gov/b'));
      expect(waits, [const Duration(milliseconds: 150)]);
    });

    test('wait their turn before looking up the host address', () async {
      final localServer = await FakeApiServer.start(
        (_) => reply(200, 'ok', headers: {'connection': 'close'}),
      );
      addTearDown(localServer.close);
      var clock = Duration.zero;
      final lookupTimes = <Duration>[];
      final waitQueue = <({Duration wakeAt, Completer<void> done})>[];
      final client = SafeHttpClient(
        lookup: (_) async {
          lookupTimes.add(clock);
          return [_public4];
        },
        connect: (_, _) =>
            Socket.startConnect(localServer.base.host, localServer.base.port),
        wait: (duration) {
          final done = Completer<void>();
          waitQueue.add((wakeAt: clock + duration, done: done));
          return done.future;
        },
        elapsed: () => clock,
      );
      addTearDown(client.close);

      const spacing = Duration(milliseconds: 250);
      final futures = [
        client.fetch(Uri.parse('https://api.crossref.org/a'), spacing: spacing),
        client.fetch(Uri.parse('https://api.crossref.org/b'), spacing: spacing),
        client.fetch(Uri.parse('https://api.crossref.org/c'), spacing: spacing),
      ];

      // Only the first request should have started DNS lookup before waits fire.
      await Future<void>.delayed(Duration.zero);
      expect(lookupTimes, [Duration.zero]);
      expect(waitQueue, hasLength(2));

      waitQueue.sort((a, b) => a.wakeAt.compareTo(b.wakeAt));
      for (final entry in waitQueue) {
        clock = entry.wakeAt;
        entry.done.complete();
        await Future<void>.delayed(Duration.zero);
      }

      await Future.wait(futures);
      expect(lookupTimes, [
        Duration.zero,
        const Duration(milliseconds: 250),
        const Duration(milliseconds: 500),
      ]);
    });
  });

  group('an FDA page refused over IPv6', () {
    for (final status in [401, 403]) {
      test('with $status is asked once more over IPv4', () async {
        final client = await start(
          (_) => connections.last.address == _public6.address
              ? reply(status, null)
              : reply(200, 'ok'),
          hosts: {
            'www.fda.gov': [_public6, _public4],
          },
        );
        final page = await client.fetch(Uri.parse('https://www.fda.gov/a'));
        expect(page.statusCode, 200);
        expect(
          [for (final connection in connections) connection.address],
          [_public6.address, _public4.address],
        );
      });
    }

    test('is not asked again when IPv4 refuses it too', () async {
      final client = await start(
        (_) => reply(403, null),
        hosts: {
          'www.fda.gov': [_public6, _public4],
        },
      );
      final page = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(page.statusCode, 403);
      expect(connections, hasLength(2));
    });

    test('is the only host that gets a second try', () async {
      final client = await start(
        (_) => reply(403, null),
        hosts: {
          'www.ema.europa.eu': [_public6, _public4],
        },
      );
      await client.fetch(Uri.parse('https://www.ema.europa.eu/a'));
      expect(connections, hasLength(1));
    });

    for (final status in [401, 403]) {
      test('remembers IPv4 after $status, skips IPv6, takes one spacing turn, '
          'and reuses the IPv4 pool', () async {
        final client = await start(
          (request) => connections.last.address == _public6.address
              ? reply(status, null)
              : reply(200, request.uri.path),
          hosts: {
            'www.fda.gov': [_public6, _public4],
          },
        );
        final first = await client.fetch(Uri.parse('https://www.fda.gov/a'));
        final second = await client.fetch(Uri.parse('https://www.fda.gov/b'));
        final third = await client.fetch(Uri.parse('https://www.fda.gov/c'));

        expect(first.statusCode, 200);
        expect(first.text, '/a');
        expect(second.statusCode, 200);
        expect(second.text, '/b');
        expect(third.statusCode, 200);
        expect(third.text, '/c');
        expect(server.requests, hasLength(4));
        expect(
          [for (final connection in connections) connection.address],
          [_public6.address, _public4.address],
        );
        expect(waits, [defaultSpacing, defaultSpacing, defaultSpacing]);
      });
    }

    test('returns the fallback and does not remember IPv4 when no IPv4 address '
        'exists', () async {
      final client = await start(
        (request) =>
            request.uri.path == '/a' ? reply(403, null) : reply(200, 'ok'),
        hosts: {
          'www.fda.gov': [_public6],
        },
      );
      final first = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      final second = await client.fetch(Uri.parse('https://www.fda.gov/b'));

      expect(first.statusCode, 403);
      expect(second.statusCode, 200);
      expect(
        [for (final connection in connections) connection.address],
        [_public6.address],
      );
    });

    test('rejects private IPv4 addresses on pooled IPv4 connections', () async {
      final localServer = await FakeApiServer.start(
        (request) => connections.last.address == _public6.address
            ? reply(403, null)
            : reply(200, request.uri.path, headers: {'connection': 'close'}),
      );
      addTearDown(localServer.close);
      connections = [];
      var answers = [_public6, _public4];
      final client = SafeHttpClient(
        lookup: (_) async => answers,
        connect: (address, host) {
          connections.add((address: address.address, host: host));
          return Socket.startConnect(
            localServer.base.host,
            localServer.base.port,
          );
        },
        wait: (_) async {},
        elapsed: () => Duration.zero,
      );
      addTearDown(client.close);

      final first = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(first.statusCode, 200);
      expect(connections, hasLength(2));

      answers = [_public6, InternetAddress('10.0.0.5')];
      await expectLater(
        client.fetch(Uri.parse('https://www.fda.gov/b')),
        refuses('www.fda.gov has an address that is not public'),
      );
      expect(connections, hasLength(2));
    });

    test('closes the pooled IPv4 client cleanly on close()', () async {
      final client = await start(
        (request) => connections.last.address == _public6.address
            ? reply(403, null)
            : reply(200, request.uri.path),
        hosts: {
          'www.fda.gov': [_public6, _public4],
        },
      );
      final first = await client.fetch(Uri.parse('https://www.fda.gov/a'));
      expect(first.statusCode, 200);

      client.close();

      final second = await client.fetch(Uri.parse('https://www.fda.gov/b'));
      expect(second.statusCode, 200);
      expect(second.text, '/b');
      expect(
        [for (final connection in connections) connection.address],
        [_public6.address, _public4.address, _public4.address],
      );
      client.close();
    });

    test(
      'benchmark: reduces HTTP attempts, spacing turns, and connections across '
      '63 sequential FDA requests',
      () async {
        const requestCount = 63;
        const beforeHttpAttempts = requestCount * 2;
        const beforeSpacingTurns = requestCount * 2;
        const beforeConnections = 1 + requestCount;

        final client = await start(
          (request) => connections.last.address == _public6.address
              ? reply(403, null)
              : reply(200, request.uri.path),
          hosts: {
            'www.fda.gov': [_public6, _public4],
          },
        );

        for (var i = 1; i <= requestCount; i++) {
          final page = await client.fetch(
            Uri.parse('https://www.fda.gov/item-$i'),
          );
          expect(page.statusCode, 200);
          expect(page.text, '/item-$i');
        }

        final afterHttpAttempts = server.requests.length;
        final afterSpacingTurns = 1 + waits.length;
        final afterConnections = connections.length;

        expect(afterHttpAttempts, requestCount + 1);
        expect(afterHttpAttempts, lessThan(beforeHttpAttempts));
        expect(afterSpacingTurns, requestCount + 1);
        expect(afterSpacingTurns, lessThan(beforeSpacingTurns));
        expect(afterConnections, 2);
        expect(afterConnections, lessThan(beforeConnections));
        expect(
          [for (final connection in connections) connection.address],
          [_public6.address, _public4.address],
        );
        expect(now, defaultSpacing * requestCount);
      },
    );
  });
}
