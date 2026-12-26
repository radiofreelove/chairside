import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';

void main() {
  final site = HeaderRules.parse(
    File(p.join(repositoryRoot(), 'edge', 'site_headers')).readAsStringSync(),
  );

  Map<String, String> headers(String url) => site.headersFor(Uri.parse(url));

  test('puts the zero-script policy on every page', () {
    for (final path in ['/', '/privacy', '/no-such-page', '/assets/a.css']) {
      expect(
        headers('https://readchairside.com$path')['content-security-policy'],
        allOf(startsWith("default-src 'none'; script-src 'none';")),
        reason: path,
      );
    }
  });

  test('sets permissions policy without interest-cohort on every page', () {
    for (final path in ['/', '/privacy', '/no-such-page', '/assets/a.css']) {
      final policy = headers(
        'https://readchairside.com$path',
      )['permissions-policy'];
      expect(
        policy,
        allOf(
          equals('camera=(), microphone=(), geolocation=()'),
          isNot(contains('interest-cohort')),
        ),
        reason: path,
      );
    }
  });

  test('caches hashed files for a year and fonts for 30 days', () {
    expect(
      headers('https://readchairside.com/assets/styles.0123.css'),
      containsPair('cache-control', 'public, max-age=31536000, immutable'),
    );
    expect(
      headers('https://readchairside.com/fonts/a.woff2'),
      containsPair('cache-control', 'public, max-age=2592000'),
    );
    expect(
      headers('https://readchairside.com/'),
      isNot(contains('cache-control')),
    );
  });

  test('hides only the preview address from search engines', () {
    expect(
      headers('https://preview.readchairside.com/about'),
      containsPair('x-robots-tag', 'noindex, nofollow'),
    );
    expect(
      headers('https://readchairside.com/about'),
      isNot(contains('x-robots-tag')),
    );
  });

  test('joins a header that two rules set, as Cloudflare does', () {
    final rules = HeaderRules.parse('/*\n  X-A: 1\n/b/*\n  x-a: 2\n');
    expect(rules.headersFor(Uri.parse('https://x.example/b/c')), {
      'x-a': '1, 2',
    });
  });

  test('ignores comments and blank lines', () {
    final rules = HeaderRules.parse('# note\n\n/a\n  # note\n  X-A: b:c\n');
    expect(rules.headersFor(Uri.parse('https://x.example/a')), {'x-a': 'b:c'});
    expect(rules.headersFor(Uri.parse('https://x.example/ab')), isEmpty);
  });

  test('refuses a line that Cloudflare would skip', () {
    for (final text in [
      '  X-A: 1\n',
      '/a\n  no separator\n',
      '/a\n  X-A:\n',
      '/a\n  X A: 1\n',
      '/a\n/b\n  X-A: 1\n',
      '/a/*/b/*\n  X-A: 1\n',
      'http://x.example/*\n  X-A: 1\n',
      '/a\n  X-A: ${'x' * 2000}\n',
      '',
    ]) {
      expect(
        () => HeaderRules.parse(text),
        throwsFormatException,
        reason: text,
      );
    }
  });
}
