// The Editor's settings, spend lines and response headers, checked against
// the files they must agree with.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:chairside_editor/src/config.dart';
import 'package:chairside_editor/src/screens/health_screen.dart';
import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File('../../$path').readAsStringSync();

/// The directives of the Editor's Content-Security-Policy.
Map<String, List<String>> _csp() {
  final line = _read('edge/editor/_headers')
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.startsWith('Content-Security-Policy:'));
  return {
    for (final directive
        in line.substring('Content-Security-Policy:'.length).split(';'))
      if (directive.trim().isNotEmpty)
        directive.trim().split(RegExp(r'\s+')).first: directive
            .trim()
            .split(RegExp(r'\s+'))
            .skip(1)
            .toList(),
  };
}

void main() {
  group('EditorConfig.problem', () {
    test('accepts an https address and a publishable key', () {
      expect(testConfig.problem, isNull);
    });

    test('refuses an empty build', () {
      expect(
        const EditorConfig(supabaseUrl: '', publishableKey: '').problem,
        contains('SUPABASE_URL'),
      );
    });

    test('refuses plain http', () {
      expect(
        const EditorConfig(
          supabaseUrl: 'http://example.supabase.co',
          publishableKey: 'sb_publishable_x',
        ).problem,
        contains('https'),
      );
    });

    test('refuses anything but a publishable key', () {
      for (final key in ['sb_secret_x', 'eyJhbGciOiJIUzI1NiJ9.e30.x']) {
        expect(
          EditorConfig(
            supabaseUrl: 'https://example.supabase.co',
            publishableKey: key,
          ).problem,
          contains('publishable'),
          reason: key,
        );
      }
    });
  });

  test('the spend lines match config/gemini_models.json', () {
    final limits =
        (jsonDecode(_read('config/gemini_models.json'))
                as Map<String, Object?>)['limits']!
            as Map<String, Object?>;
    expect(SpendLines.pauseScheduled, limits['pause_scheduled_usd']);
    expect(SpendLines.stopAll, limits['stop_all_usd']);
    expect(SpendLines.projectCap, limits['google_project_cap_usd']);
  });

  test('the publish times match the publish workflow schedule', () {
    final workflow = _read('.github/workflows/publish.yml');
    final crons = RegExp(r"cron:\s*'(\d+) (\d+) \* \* \*'")
        .allMatches(workflow)
        .map((m) => '${m[2]!.padLeft(2, '0')}:${m[1]!.padLeft(2, '0')}')
        .toList();
    expect(crons, EditorConfig.publishTimesUtc);
  });

  group('the Editor\'s headers', () {
    final csp = _csp();

    test('run no script but the Editor\'s own', () {
      expect(csp['default-src'], ["'none'"]);
      expect(csp['script-src'], ["'self'", "'wasm-unsafe-eval'"]);
      expect(csp.values.expand((v) => v), isNot(contains("'unsafe-eval'")));
      expect(csp['script-src'], isNot(contains("'unsafe-inline'")));
    });

    test('reach only the Editor and the desk', () {
      final connect = csp['connect-src']!;
      expect(connect.first, "'self'");
      expect(connect, hasLength(2));
      expect(
        Uri.parse(connect[1]),
        isA<Uri>()
            .having((u) => u.scheme, 'scheme', 'https')
            .having((u) => u.host, 'host', endsWith('.supabase.co')),
      );
      expect(csp['font-src'], ["'self'"]);
      expect(csp['frame-ancestors'], ["'none'"]);
      expect(csp['form-action'], ["'none'"]);
    });

    test('keep the Editor out of search and frames', () {
      final headers = _read('edge/editor/_headers');
      expect(headers, contains('X-Robots-Tag: noindex, nofollow'));
      expect(headers, contains('X-Frame-Options: DENY'));
      expect(headers, contains('Referrer-Policy: no-referrer'));
    });

    test('the page has no inline script and loads nothing remote', () {
      final page = _read('apps/editor/web/index.html');
      final scripts = RegExp(r'<script([^>]*)>([\s\S]*?)</script>')
          .allMatches(page)
          .toList();
      expect(scripts, hasLength(1));
      expect(scripts.single[1], contains('src="flutter_bootstrap.js"'));
      expect(scripts.single[2]!.trim(), isEmpty);
      expect(page, isNot(contains('http://')));
      expect(page, isNot(contains('https://')));
    });
  });
}

const testConfig = EditorConfig(
  supabaseUrl: 'https://example.supabase.co',
  publishableKey: 'sb_publishable_test',
);
