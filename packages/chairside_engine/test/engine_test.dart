import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final class _FakeD1 implements D1Queryable {
  int daily = 0;
  int monthly = 0;
  int nextId = 1;
  bool fail = false;
  final List<String> executedSql = [];

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> params = const [],
  ]) async {
    executedSql.add(sql);
    if (fail) throw const D1Exception('D1 offline');
    if (sql.startsWith('SELECT')) {
      return [
        {'daily_total': daily, 'monthly_total': monthly},
      ];
    }
    if (sql.startsWith('INSERT')) {
      return [
        {'id': nextId++},
      ];
    }
    return const [];
  }
}

void main() {
  test('SafeHttpClient blocks non-HTTPS, non-443, private IPs, and commercial wire hosts', () async {
    final client = SafeHttpClient(
      client: MockClient((_) async => http.Response('ok', 200)),
      lookup: (_) async => [InternetAddress('93.184.216.34')],
    );
    await expectLater(
      () => client.validateUri(Uri.parse('http://example.com/a')),
      throwsA(isA<SafeHttpException>()),
    );
    await expectLater(
      () => client.validateUri(Uri.parse('https://example.com:8443/a')),
      throwsA(isA<SafeHttpException>()),
    );
    await expectLater(
      () => client.validateUri(Uri.parse('https://127.0.0.1/admin')),
      throwsA(isA<SafeHttpException>()),
    );
    await expectLater(
      () => client.validateUri(
        Uri.parse('https://169.254.169.254/latest/meta-data/'),
      ),
      throwsA(isA<SafeHttpException>()),
    );
    await expectLater(
      () => client.validateUri(Uri.parse('https://www.prnewswire.com/news')),
      throwsA(isA<SafeHttpException>()),
    );
    await expectLater(
      () => client.validateUri(Uri.parse('https://[::ffff:127.0.0.1]/admin')),
      throwsA(isA<SafeHttpException>()),
    );
    await expectLater(
      () => client.validateUri(Uri.parse('https://[64:ff9b::10.0.0.1]/a')),
      throwsA(isA<SafeHttpException>()),
    );
    await expectLater(
      () => client.validateUri(Uri.parse('https://[2002:7f00:0001::]/a')),
      throwsA(isA<SafeHttpException>()),
    );
    final trailingDot = SafeHttpClient(
      client: MockClient((_) async => http.Response('ok', 200)),
      lookup: (_) async => [InternetAddress('127.0.0.1')],
    );
    await expectLater(
      () => trailingDot.validateUri(Uri.parse('https://example.com./a')),
      throwsA(isA<SafeHttpException>()),
    );
    expect(isGlobalIpAddress(InternetAddress('10.0.0.1')), isFalse);
    expect(isGlobalIpAddress(InternetAddress('::ffff:127.0.0.1')), isFalse);
    expect(isGlobalIpAddress(InternetAddress('64:ff9b::10.0.0.1')), isFalse);
    expect(isGlobalIpAddress(InternetAddress('2002:c0a8:0101::')), isFalse);
    expect(isGlobalIpAddress(InternetAddress('93.184.216.34')), isTrue);
  });

  test('SourceRegistry loads 17 discovery sources and classifies WAF, redirects, umbrellas, and 2-sweep 404s', () {
    final sourcesPath = File('config/sources.json').existsSync()
        ? 'config/sources.json'
        : '../../config/sources.json';
    final registry = SourceRegistry.fromFile(sourcesPath);
    expect(registry.sources.length, equals(17));

    final waf = registry.classifyLifelineProbe(
      lifelineId: 'totalassist',
      httpStatus: 403,
      dnsFailed: false,
      body: 'Just a moment',
      priorFailures: 1,
    );
    expect(waf.status, equals(LifelineLiveStatus.verifyOnSite));
    expect(waf.shouldOpenBrokenIssue, isFalse);

    final crossDomain = registry.classifyLifelineProbe(
      lifelineId: 'family-reach',
      httpStatus: 200,
      dnsFailed: false,
      body: 'Welcome',
      priorFailures: 0,
      configuredUrl: 'https://familyreach.org/',
      finalUrl: 'https://other-foundation.org/home',
    );
    expect(crossDomain.status, equals(LifelineLiveStatus.verifyOnSite));

    final umbrella = registry.classifyLifelineProbe(
      lifelineId: 'totalassist',
      httpStatus: 200,
      dnsFailed: false,
      body: 'Accepting applications now.',
      priorFailures: 0,
      configuredUrl: 'https://totalassist.org/',
      finalUrl: 'https://totalassist.org/',
    );
    expect(umbrella.status, equals(LifelineLiveStatus.verifyOnSite));

    final first404 = registry.classifyLifelineProbe(
      lifelineId: 'bad-id',
      httpStatus: 404,
      dnsFailed: false,
      body: '',
      priorFailures: 0,
    );
    expect(first404.shouldOpenBrokenIssue, isFalse);

    final second404 = registry.classifyLifelineProbe(
      lifelineId: 'bad-id',
      httpStatus: 404,
      dnsFailed: false,
      body: '',
      priorFailures: first404.consecutiveFetchFailures,
    );
    expect(second404.shouldOpenBrokenIssue, isTrue);

    final closed = registry.classifyLifelineProbe(
      lifelineId: 'healthwell-foundation',
      httpStatus: 200,
      dnsFailed: false,
      body: 'This fund is currently closed for new applicants.',
      priorFailures: 0,
    );
    expect(closed.status, equals(LifelineLiveStatus.paused));
  });

  test('SpendBudgetGuard fails closed when D1 is offline and Gemini uses store=false + header auth + worst-case fallback', () async {
    final d1 = _FakeD1()..fail = true;
    final guard = SpendBudgetGuard(d1: d1);
    await expectLater(
      () => guard.reserveBeforeCall(
        runId: 'r1',
        stage: 'draft',
        modelId: 'gemini-helium',
        reservedMicroUsd: 20000,
        perCallCapMicroUsd: 50000,
        nowUtc: DateTime.utc(2026, 12, 27),
      ),
      throwsA(isA<D1Exception>()),
    );

    d1.fail = false;
    final mockHttp = MockClient((req) async {
      expect(req.url.query, isEmpty);
      expect(req.headers['x-goog-api-key'], equals('test-secret-placeholder'));
      final payload = jsonDecode(req.body) as Map<String, Object?>;
      expect(payload['store'], isFalse);
      return http.Response(
        jsonEncode({
          'status': 'completed',
          'usage': {
            'total_input_tokens': 100,
            'total_output_tokens': 50,
            'total_thought_tokens': 10,
            'total_tokens': 160,
          },
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'text', 'text': '{"ok": true}'},
              ],
            },
          ],
        }),
        200,
      );
    });

    final gemini = GeminiPipelineClient(
      apiKey: 'test-secret-placeholder',
      budgetGuard: guard,
      httpClient: mockHttp,
      minSpacing: Duration.zero,
    );
    final res = await gemini.callTextRole(
      runId: 'r2',
      stage: 'triage',
      modelId: 'gemini-3.5-flash-lite',
      systemInstruction: 'Return JSON.',
      prompt: 'Item.',
      maxOutputTokens: 200,
      perCallCapMicroUsd: 50000,
    );
    expect(res.text, equals('{"ok": true}'));
    expect(d1.executedSql.any((s) => s.startsWith('INSERT')), isTrue);
    expect(d1.executedSql.any((s) => s.contains('RETURNING id')), isTrue);
    expect(d1.executedSql.any((s) => s.startsWith('UPDATE')), isTrue);

    final zeroUsageHttp = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'status': 'completed',
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'text', 'text': '{"ok": true}'},
              ],
            },
          ],
        }),
        200,
      ),
    );
    final zeroUsageClient = GeminiPipelineClient(
      apiKey: 'test-secret-placeholder',
      budgetGuard: guard,
      httpClient: zeroUsageHttp,
      minSpacing: Duration.zero,
    );
    final zeroRes = await zeroUsageClient.callTextRole(
      runId: 'r3',
      stage: 'triage',
      modelId: 'gemini-3.5-flash-lite',
      systemInstruction: 'Return JSON.',
      prompt: 'Item.',
      maxOutputTokens: 200,
      perCallCapMicroUsd: 50000,
    );
    expect(zeroRes.costMicroUsd, greaterThan(0));

    final ttsBody = GeminiPipelineClient.buildTtsRequestBody(
      transcript: 'Steady breath.',
    );
    expect(ttsBody['store'], isFalse);
    final genCfg = ttsBody['generation_config']! as Map<String, Object?>;
    final speechCfg = genCfg['speech_config']! as List<Object?>;
    final firstVoice = speechCfg.first! as Map<String, Object?>;
    expect(firstVoice['voice'], equals('Vindemiatrix'));
    final inputs = ttsBody['input']! as List<Object?>;
    final content =
        (inputs.first! as Map<String, Object?>)['content']! as List<Object?>;
    final annotations =
        (content.first! as Map<String, Object?>)['annotations']!
            as List<Object?>;
    final meta = annotations.first! as Map<String, Object?>;
    expect(
      meta['style'],
      equals('warm, steady, unhurried, natural pauses, grounded'),
    );
    expect(
      GeminiPipelineClient.formatVoiceId('Vindemiatrix'),
      equals('gemini-3.8-vindemiatrix-v1'),
    );
  });

  test('CloudflareDirectDeployer computes 32-hex BLAKE3, sets observability=false, drops stale 404 assets, and rejects observability=true settings', () async {
    final hash = CloudflareDirectDeployer.computeAssetHash(
      utf8.encode('hello'),
      'index.html',
    );
    expect(hash.length, equals(32));
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(hash), isTrue);

    final meta = CloudflareDirectDeployer.buildWorkerMetadata(
      completionJwt: 'jwt-123',
      headersText: '/*\n  X-Content-Type-Options: nosniff\n',
    );
    expect(meta['observability'], equals({'enabled': false}));
    expect(meta.containsKey('main_module'), isFalse);
    final assets = meta['assets']! as Map<String, Object?>;
    final config = assets['config']! as Map<String, Object?>;
    expect(config['html_handling'], equals('drop-trailing-slash'));
    expect(config['not_found_handling'], equals('404-page'));
    expect(
      CloudflareDirectDeployer.mediaTypeForPath('about/index.html').mimeType,
      equals('text/html'),
    );
    expect(
      CloudflareDirectDeployer.mediaTypeForPath('assets/styles.css').mimeType,
      equals('text/css'),
    );
    expect(
      CloudflareDirectDeployer.mediaTypeForPath('edition/v1/latest.json')
          .mimeType,
      equals('application/json'),
    );
    expect(
      CloudflareDirectDeployer.mediaTypeForPath('fonts/a.woff2').mimeType,
      equals('font/woff2'),
    );
    expect(
      CloudflareDirectDeployer.mediaTypeForPath('audio/v1/clip.m4a').mimeType,
      equals('audio/mp4'),
    );

    final temp = Directory.systemTemp.createTempSync('chairside-cf-test-');
    addTearDown(() => temp.deleteSync(recursive: true));
    File(p.join(temp.path, 'index.html')).writeAsStringSync('<h1>ok</h1>');
    final hdr = p.join(temp.path, '_headers');
    File(hdr).writeAsStringSync('/*\n  X-Content-Type-Options: nosniff\n');

    var sessionCalls = 0;
    final warn = StringBuffer();
    final dropClient = MockClient((req) async {
      if (req.url.path.endsWith('/assets-upload-session')) {
        sessionCalls++;
        final body = jsonDecode(req.body) as Map<String, Object?>;
        final manifest = body['manifest']! as Map<Object?, Object?>;
        if (sessionCalls == 1) {
          expect(manifest.containsKey('/audio/v1/stale.m4a'), isTrue);
          return http.Response(
            jsonEncode({
              'success': true,
              'result': {
                'jwt': 'jwt-s1',
                'buckets': [
                  ['deadbeefdeadbeefdeadbeefdeadbeef'],
                ],
              },
            }),
            200,
          );
        }
        expect(manifest.containsKey('/audio/v1/stale.m4a'), isFalse);
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'jwt-s2', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT') {
        return http.Response(
          jsonEncode({'success': true, 'result': <String, Object?>{}}),
          200,
        );
      }
      if (req.method == 'GET' && req.url.path.endsWith('/settings')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {
              'observability': {'enabled': false},
            },
          }),
          200,
        );
      }
      return http.Response('unexpected', 404);
    });
    final res =
        await CloudflareDirectDeployer(
          accountId: 'acct',
          apiToken: 'tok',
          httpClient: dropClient,
          warningSink: warn,
        ).deployDirectory(
          scriptName: 'chairside-edition',
          assetsDir: temp.path,
          headersPath: hdr,
          preservedManifest: {
            '/audio/v1/stale.m4a': (
              hash: 'deadbeefdeadbeefdeadbeefdeadbeef',
              size: 10,
            ),
          },
          missingAssetFetcher: (path, hash) async => null,
        );
    expect(sessionCalls, equals(2));
    expect(res.observabilityEnabled, isFalse);
    expect(warn.toString(), contains('/audio/v1/stale.m4a'));

    final badObsClient = MockClient((req) async {
      if (req.url.path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'jwt-s', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT') {
        return http.Response(
          jsonEncode({'success': true, 'result': <String, Object?>{}}),
          200,
        );
      }
      if (req.method == 'GET' && req.url.path.endsWith('/settings')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {
              'observability': {'enabled': true},
            },
          }),
          200,
        );
      }
      return http.Response('unexpected', 404);
    });
    await expectLater(
      () =>
          CloudflareDirectDeployer(
            accountId: 'acct',
            apiToken: 'tok',
            httpClient: badObsClient,
          ).deployDirectory(
            scriptName: 'chairside-edition',
            assetsDir: temp.path,
            headersPath: hdr,
          ),
      throwsA(isA<StateError>()),
    );
  });

  test('AudioEncoder normalizes synthetic WAV to mono -16 LUFS m4a with SHA-256 name', () async {
    final temp = Directory.systemTemp.createTempSync('chairside-audio-test-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final wavPath = p.join(temp.path, 'tone.wav');
    final gen = await Process.run('ffmpeg', [
      '-y',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=2',
      wavPath,
    ]);
    expect(gen.exitCode, equals(0));
    final clip = await const AudioEncoder().encodeMonoLoudnormM4a(
      clipId: 'smoke-reset',
      inputWavPath: wavPath,
      outputDir: temp.path,
    );
    expect(clip.sha256.length, equals(64));
    expect(clip.filename, startsWith('smoke-reset.'));
    expect(clip.filename, endsWith('.m4a'));
    expect(clip.bytes, greaterThan(0));
    expect(clip.bytes, lessThanOrEqualTo(1500000));
    expect(clip.durationSeconds, inInclusiveRange(1, 5));
  });

  test('RepoChecker Check #5 catches banned legacy words, curly quotes, long dashes, emoji, and markers', () {
    expect(
      RepoChecker.auditTextHouseStyle(
        'clean.md',
        'A calm plain update.',
        isMarkdown: true,
      ),
      isEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle(
        'a.md',
        'We did a '
            're'
            'build here.',
      ),
      isNotEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle(
        'b.md',
        'System '
            're'
            'booting now.',
      ),
      isNotEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle(
        'c.md',
        'Needs a '
            're'
            'write soon.',
      ),
      isNotEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle('d.md', 'Dash \u2014 here.'),
      isNotEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle('e.md', 'Quote \u2019 here.'),
      isNotEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle('f.md', 'Emoji \u{1F525} here.'),
      isNotEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle(
        'g.md',
        'Marker '
            'TO'
            'DO here.',
      ),
      isNotEmpty,
    );
    expect(
      RepoChecker.auditTextHouseStyle(
        'h.md',
        'Shouting in docs!',
        isMarkdown: true,
      ),
      isNotEmpty,
    );
  });
}
