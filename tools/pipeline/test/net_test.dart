import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

import 'support/fake_net.dart';

InternetAddress _v4(List<int> bytes) =>
    InternetAddress.fromRawAddress(Uint8List.fromList(bytes));

void main() {
  group('isPublicAddress', () {
    test('allows ordinary public addresses', () {
      for (final address in [
        '93.184.216.34',
        '8.8.8.8',
        '151.101.1.69',
        '2606:4700:4700::1111',
        '2a00:1450:4001:80b::200e',
      ]) {
        expect(
          isPublicAddress(InternetAddress(address)),
          isTrue,
          reason: address,
        );
      }
    });

    test('refuses private, local, shared and reserved addresses', () {
      for (final address in [
        '0.0.0.0',
        '10.1.2.3',
        '100.64.0.1',
        '100.127.255.255',
        '127.0.0.1',
        '169.254.169.254',
        '172.16.0.1',
        '172.31.255.255',
        '192.0.0.8',
        '192.0.2.1',
        '192.88.99.1',
        '192.168.1.1',
        '198.18.0.1',
        '198.19.255.255',
        '198.51.100.7',
        '203.0.113.9',
        '224.0.0.1',
        '240.0.0.1',
        '255.255.255.255',
        '::',
        '::1',
        '::ffff:127.0.0.1',
        '::ffff:93.184.216.34',
        '64:ff9b::7f00:1',
        'fc00::1',
        'fd12:3456::1',
        'fe80::1',
        'ff02::1',
        '2001::1',
        '2001:db8::1',
        '2002:7f00:1::1',
        '3fff::1',
      ]) {
        expect(
          isPublicAddress(InternetAddress(address)),
          isFalse,
          reason: address,
        );
      }
    });

    test('allows the edges of private ranges that are public', () {
      expect(isPublicAddress(_v4([172, 15, 255, 255])), isTrue);
      expect(isPublicAddress(_v4([172, 32, 0, 0])), isTrue);
      expect(isPublicAddress(_v4([100, 63, 255, 255])), isTrue);
      expect(isPublicAddress(_v4([100, 128, 0, 0])), isTrue);
      expect(isPublicAddress(_v4([223, 255, 255, 255])), isTrue);
    });
  });

  group('SafeFetcher', () {
    late FakeTransport transport;
    late FakeResolver resolver;
    late List<Duration> sleeps;
    late SafeFetcher fetcher;

    setUp(() {
      transport = FakeTransport();
      resolver = FakeResolver();
      sleeps = [];
      fetcher = fakeFetcher(transport, resolver: resolver, sleeps: sleeps);
    });

    test('fetches https and connects to the checked address', () async {
      transport.on(
        'https://www.example.gov/a',
        FakeResponse(
          200,
          body: 'hello',
          headers: {'content-type': 'text/plain; charset=utf-8'},
        ),
      );
      final result = await fetcher.get(Uri.parse('https://www.example.gov/a'));
      expect(result.text, 'hello');
      expect(result.contentType, 'text/plain');
      expect(result.charset, 'utf-8');
      expect(transport.seen.single.address?.address, '93.184.216.34');
      expect(transport.seen.single.headers['user-agent'], 'chairside-test/1.0');
      expect(resolver.lookups, ['www.example.gov']);
    });

    test('refuses anything but https on port 443 to a host name', () async {
      for (final url in [
        'http://www.example.gov/a',
        'ftp://www.example.gov/a',
        'https://www.example.gov:8443/a',
        'https://user:pw@www.example.gov/a',
        'https://93.184.216.34/a',
        'https://[2606:4700:4700::1111]/a',
        'https://localhost/a',
        'https://printer.local/a',
        'https://metadata.internal/a',
        'https://intranet/a',
      ]) {
        await expectLater(
          fetcher.get(Uri.parse(url)),
          throwsA(isA<FetchException>()),
          reason: url,
        );
      }
      expect(transport.seen, isEmpty);
    });

    test('refuses a host with any non-public address', () async {
      resolver.answers['mixed.example.gov'] = [
        InternetAddress('93.184.216.34'),
        InternetAddress('10.0.0.5'),
      ];
      resolver.answers['empty.example.gov'] = [];
      await expectLater(
        fetcher.get(Uri.parse('https://mixed.example.gov/a')),
        throwsA(
          isA<FetchException>().having(
            (e) => e.message,
            'message',
            contains('non-public'),
          ),
        ),
      );
      await expectLater(
        fetcher.get(Uri.parse('https://empty.example.gov/a')),
        throwsA(isA<FetchException>()),
      );
      expect(transport.seen, isEmpty);
    });

    test('checks every redirect hop again', () async {
      transport
        ..on(
          'https://www.example.gov/old',
          FakeResponse(301, headers: {'location': '/new'}),
        )
        ..on(
          'https://www.example.gov/new',
          FakeResponse(
            302,
            headers: {'location': 'https://evil.example.net/x'},
          ),
        );
      resolver.answers['evil.example.net'] = [InternetAddress('127.0.0.1')];
      await expectLater(
        fetcher.get(Uri.parse('https://www.example.gov/old')),
        throwsA(isA<FetchException>()),
      );
      expect(transport.seen.map((s) => s.uri.path), ['/old', '/new']);
      expect(resolver.lookups, contains('evil.example.net'));
    });

    test('follows a good redirect and reports the final URL', () async {
      transport
        ..on(
          'https://www.example.gov/old',
          FakeResponse(301, headers: {'location': '/new'}),
        )
        ..on('https://www.example.gov/new', FakeResponse(200, body: 'ok'));
      final result = await fetcher.get(
        Uri.parse('https://www.example.gov/old'),
      );
      expect(result.finalUri.toString(), 'https://www.example.gov/new');
      expect(result.requested.toString(), 'https://www.example.gov/old');
    });

    test('refuses a redirect to plain http', () async {
      transport.on(
        'https://www.example.gov/old',
        FakeResponse(301, headers: {'location': 'http://www.example.gov/new'}),
      );
      await expectLater(
        fetcher.get(Uri.parse('https://www.example.gov/old')),
        throwsA(isA<FetchException>()),
      );
    });

    test('stops after too many redirects', () async {
      transport.on(
        'https://www.example.gov/loop',
        FakeResponse(302, headers: {'location': '/loop'}),
      );
      await expectLater(
        fetcher.get(Uri.parse('https://www.example.gov/loop')),
        throwsA(
          isA<FetchException>().having(
            (e) => e.message,
            'message',
            'Too many redirects',
          ),
        ),
      );
      expect(transport.seen, hasLength(6));
    });

    test('retries 429 and 503, honoring Retry-After up to a cap', () async {
      transport
        ..on(
          'https://www.example.gov/busy',
          FakeResponse(429, headers: {'retry-after': '3'}),
        )
        ..on(
          'https://www.example.gov/busy',
          FakeResponse(503, headers: {'retry-after': '600'}),
        )
        ..on('https://www.example.gov/busy', FakeResponse(200, body: 'ok'));
      final result = await fetcher.get(
        Uri.parse('https://www.example.gov/busy'),
      );
      expect(result.text, 'ok');
      expect(sleeps, [const Duration(seconds: 3), const Duration(seconds: 30)]);
    });

    test('gives up after the retry limit and reports the status', () async {
      transport.on('https://www.example.gov/down', FakeResponse(503));
      await expectLater(
        fetcher.get(Uri.parse('https://www.example.gov/down')),
        throwsA(
          isA<FetchException>().having((e) => e.statusCode, 'status', 503),
        ),
      );
      expect(transport.seen, hasLength(3));
    });

    test('does not retry a 404', () async {
      await expectLater(
        fetcher.get(Uri.parse('https://www.example.gov/missing')),
        throwsA(
          isA<FetchException>().having((e) => e.statusCode, 'status', 404),
        ),
      );
      expect(transport.seen, hasLength(1));
    });

    test('refuses bodies over the size limit', () async {
      final small = fakeFetcher(
        transport,
        resolver: resolver,
        policy: const FetchPolicy(userAgent: 'chairside-test/1.0', maxBytes: 4),
      );
      transport.on(
        'https://www.example.gov/big',
        FakeResponse(200, body: 'too big'),
      );
      await expectLater(
        small.get(Uri.parse('https://www.example.gov/big')),
        throwsA(isA<FetchException>()),
      );
    });

    test('skips address checks only in proxy mode', () async {
      final viaProxy = SafeFetcher(
        policy: const FetchPolicy(userAgent: 'chairside-test/1.0'),
        transport: transport,
        resolver: resolver,
        pacer: instantPacer(sleeps),
        resolveLocally: false,
      );
      transport.on('https://www.example.gov/a', FakeResponse(200, body: 'ok'));
      await viaProxy.get(Uri.parse('https://www.example.gov/a'));
      expect(resolver.lookups, isEmpty);
      expect(transport.seen.single.address, isNull);
      await expectLater(
        viaProxy.get(Uri.parse('http://www.example.gov/a')),
        throwsA(isA<FetchException>()),
      );
    });

    test('decodes Latin-1 when the response says so', () async {
      transport.on(
        'https://www.example.gov/latin',
        FakeResponse(
          200,
          headers: {'content-type': 'text/plain; charset=ISO-8859-1'},
        ),
      );
      final result = await fetcher.get(
        Uri.parse('https://www.example.gov/latin'),
      );
      expect(result.charset, 'ISO-8859-1');
      expect(result.text, isEmpty);
    });

    test('falls back to an alternate public address family on 401, 403 or socket error', () async {
      final v6 = InternetAddress('2606:4700:4700::1111');
      final v4 = _v4([151, 101, 1, 69]);
      resolver.answers['dual.example.gov'] = [v6, v4];

      for (final code in [401, 403]) {
        transport.routes.clear();
        transport.unreachable.clear();
        transport.seen.clear();
        transport
          ..on('https://dual.example.gov/feed.xml', FakeResponse(code))
          ..on(
            'https://dual.example.gov/feed.xml',
            FakeResponse(200, body: 'ok-$code'),
          );
        final result = await fetcher.get(
          Uri.parse('https://dual.example.gov/feed.xml'),
        );
        expect(result.text, 'ok-$code');
        expect(transport.seen.map((s) => s.address), [v6, v4]);
      }

      transport.routes.clear();
      transport.seen.clear();
      transport.unreachable.add(v6);
      transport.on(
        'https://dual.example.gov/feed.xml',
        FakeResponse(200, body: 'ok-socket'),
      );
      final socketFallback = await fetcher.get(
        Uri.parse('https://dual.example.gov/feed.xml'),
      );
      expect(socketFallback.text, 'ok-socket');
      expect(transport.seen.map((s) => s.address), [v6, v4]);
    });

    test(
      'still refuses a dual-stack host if any returned address is non-public',
      () async {
        final v6 = InternetAddress('2606:4700:4700::1111');
        resolver.answers['mixed.example.gov'] = [
          v6,
          InternetAddress.loopbackIPv4,
        ];
        await expectLater(
          fetcher.get(Uri.parse('https://mixed.example.gov/feed.xml')),
          throwsA(
            isA<FetchException>().having(
              (e) => e.message,
              'message',
              contains('non-public'),
            ),
          ),
        );
        expect(transport.seen, isEmpty);
      },
    );
  });

  group('HostPacer', () {
    test('spaces requests to the same host', () async {
      var now = DateTime.utc(2026, 12, 15);
      final waits = <Duration>[];
      final pacer = HostPacer(now: () => now, sleep: (d) async => waits.add(d));
      const gap = Duration(milliseconds: 400);
      await pacer.wait('eutils.ncbi.nlm.nih.gov', gap);
      await pacer.wait('eutils.ncbi.nlm.nih.gov', gap);
      await pacer.wait('eutils.ncbi.nlm.nih.gov', gap);
      await pacer.wait('www.fda.gov', gap);
      expect(waits, [gap, gap * 2]);
      now = now.add(const Duration(seconds: 5));
      await pacer.wait('eutils.ncbi.nlm.nih.gov', gap);
      expect(waits, hasLength(2));
    });
  });
}
