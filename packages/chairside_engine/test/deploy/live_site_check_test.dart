import 'dart:convert';
import 'dart:math';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _headersText = '''
/*
  Content-Security-Policy: default-src 'none'; script-src 'none'
  X-Frame-Options: DENY

https://preview.readchairside.com/*
  X-Robots-Tag: noindex, nofollow
''';

final _content = StaticFiles(
  files: {
    '/index.html': utf8.encode('<h1>Home</h1>'),
    '/about.html': utf8.encode('<h1>About</h1>'),
    '/404.html': utf8.encode('<h1>Not here</h1>'),
    '/robots.txt': utf8.encode('User-agent: *'),
  },
  headers: _headersText,
);

/// A site that serves [_content] the way Cloudflare does.
http.Response _serve(http.Request request) {
  final path = request.url.path;
  final file = switch (path) {
    '/' => '/index.html',
    _ when _content.files.containsKey(path) => path,
    _ => '$path.html',
  };
  final bytes = _content.files[file];
  return http.Response.bytes(
    bytes ?? _content.files['/404.html']!,
    bytes == null ? 404 : 200,
    headers: {
      'content-type': bytes == null
          ? 'text/html'
          : StaticFiles.contentTypeOf(file),
      'content-security-policy': "default-src 'none'; script-src 'none'",
      'x-frame-options': 'DENY',
      if (request.url.host.startsWith('preview.'))
        'x-robots-tag': 'noindex, nofollow',
    },
  );
}

http.Response _changed(
  http.Response response, {
  int? status,
  String? body,
  Map<String, String?> headers = const {},
}) => http.Response.bytes(
  body == null ? response.bodyBytes : utf8.encode(body),
  status ?? response.statusCode,
  headers: {
    for (final MapEntry(:key, :value) in {
      ...response.headers,
      ...headers,
    }.entries)
      key: ?value,
  },
);

void main() {
  late List<Uri> requested;
  late int waits;

  Future<List<String>> check(
    http.Response Function(http.Request request, http.Response response)
    change, {
    int attempts = 1,
  }) {
    requested = [];
    waits = 0;
    return checkLiveSite(
      _content,
      client: MockClient((request) async {
        requested.add(request.url);
        return change(request, _serve(request));
      }),
      attempts: attempts,
      wait: (_) async => waits++,
    );
  }

  test('passes when the live site is what was built', () async {
    expect(await check((_, response) => response), isEmpty);
    expect(requested.map((url) => '$url'), [
      'https://readchairside.com/',
      'https://readchairside.com/about',
      'https://readchairside.com/a-page-that-does-not-exist',
      'https://preview.readchairside.com/',
      'https://preview.readchairside.com/about',
      'https://preview.readchairside.com/a-page-that-does-not-exist',
    ]);
    expect(waits, 0);
  });

  test('sees a script that something added on the way', () async {
    final problems = await check(
      (request, response) => request.url.path == '/about'
          ? _changed(
              response,
              body: '${response.body}<SCRIPT src="/cdn-cgi/x.js"></SCRIPT>',
            )
          : response,
    );
    expect(problems, hasLength(4));
    expect(problems.first, contains('https://readchairside.com/about'));
    expect(problems.join(), contains('script'));
    expect(problems.join(), contains('not the file that was built'));
  });

  test('sees a missing, changed, or doubled security header', () async {
    for (final value in [
      null,
      "default-src 'self'",
      "default-src 'none'; script-src 'none', default-src 'none'",
    ]) {
      final problems = await check(
        (request, response) =>
            _changed(response, headers: {'content-security-policy': value}),
      );
      expect(problems, hasLength(6), reason: '$value');
      expect(problems.first, contains('content-security-policy'));
    }
  });

  test('sees a cookie', () async {
    final problems = await check(
      (request, response) =>
          _changed(response, headers: {'set-cookie': '__cf_bm=1'}),
    );
    expect(problems, hasLength(6));
    expect(problems.first, contains('cookie'));
  });

  test('sees the main site hidden from search engines', () async {
    final problems = await check(
      (request, response) =>
          _changed(response, headers: {'x-robots-tag': 'noindex, nofollow'}),
    );
    expect(problems, hasLength(3));
    expect(problems.first, contains('x-robots-tag'));
    expect(problems.first, contains('https://readchairside.com/'));
  });

  test('sees a page that is not sent as HTML', () async {
    final problems = await check(
      (request, response) =>
          _changed(response, headers: {'content-type': 'text/plain'}),
    );
    expect(problems, hasLength(6));
    expect(problems.first, contains('text/plain'));
  });

  test('sees a wrong status', () async {
    final problems = await check(
      (request, response) => request.url.path == '/a-page-that-does-not-exist'
          ? _changed(response, status: 200)
          : response,
    );
    expect(problems, hasLength(2));
    expect(problems.first, contains('200'));
    expect(problems.first, contains('404'));
  });

  test('waits for the new files to reach the edge', () async {
    var calls = 0;
    final problems = await check(
      (request, response) =>
          ++calls <= 6 ? _changed(response, body: 'the old page') : response,
      attempts: 3,
    );
    expect(problems, isEmpty);
    expect(waits, 1);
  });

  test('reports a site that cannot be reached', () async {
    final problems = await checkLiveSite(
      _content,
      client: MockClient((_) async => throw http.ClientException('refused')),
      attempts: 2,
      wait: (_) async {},
    );
    expect(problems, hasLength(6));
    expect(problems.first, contains('failed'));
  });

  test(
    'probes pages concurrently within a bound and keeps problem order',
    () async {
      final files = {
        '/index.html': utf8.encode('<h1>Home</h1>'),
        '/about.html': utf8.encode('<h1>About</h1>'),
        '/privacy.html': utf8.encode('<h1>Privacy</h1>'),
        '/sources.html': utf8.encode('<h1>Sources</h1>'),
        '/editorial.html': utf8.encode('<h1>Editorial</h1>'),
        '/corrections.html': utf8.encode('<h1>Corrections</h1>'),
        '/support.html': utf8.encode('<h1>Support</h1>'),
        '/404.html': utf8.encode('<h1>Not here</h1>'),
      };
      final content = StaticFiles(files: files, headers: _headersText);
      final expectedUrls = [
        for (final host in liveSiteHosts)
          for (final path in const [
            '/',
            '/about',
            '/privacy',
            '/sources',
            '/editorial',
            '/corrections',
            '/support',
            '/a-page-that-does-not-exist',
          ])
            'https://$host$path',
      ];
      final delayByUrl = {
        for (var i = 0; i < expectedUrls.length; i++)
          expectedUrls[i]: Duration(
            milliseconds: (expectedUrls.length - i) * 5,
          ),
      };

      var inFlight = 0;
      var maxConcurrent = 0;

      final problems = await checkLiveSite(
        content,
        client: MockClient((request) async {
          inFlight++;
          maxConcurrent = max(maxConcurrent, inFlight);
          try {
            await Future<void>.delayed(
              delayByUrl['${request.url}'] ?? const Duration(milliseconds: 5),
            );
            final path = request.url.path;
            final file = switch (path) {
              '/' => '/index.html',
              _ when files.containsKey(path) => path,
              _ => '$path.html',
            };
            final bytes = files[file];
            return http.Response.bytes(
              bytes ?? files['/404.html']!,
              bytes == null ? 404 : 200,
              headers: {
                'content-type': 'text/html',
                'x-frame-options': 'DENY',
                if (request.url.host.startsWith('preview.'))
                  'x-robots-tag': 'noindex, nofollow',
              },
            );
          } finally {
            inFlight--;
          }
        }),
        attempts: 1,
        wait: (_) async {},
      );

      expect(maxConcurrent, greaterThan(1));
      expect(maxConcurrent, lessThanOrEqualTo(8));
      expect(problems, [
        for (final url in expectedUrls)
          '$url: content-security-policy is missing, not '
              '"default-src \'none\'; script-src \'none\'".',
      ]);
    },
  );
}
