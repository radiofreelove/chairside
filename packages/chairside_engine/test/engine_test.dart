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
      body: 'Our grant fund is currently closed to new applications.',
      priorFailures: 0,
      configuredUrl: 'https://familyreach.org/',
      finalUrl: 'https://other-foundation.org/home',
    );
    expect(crossDomain.status, equals(LifelineLiveStatus.verifyOnSite));

    final umbrella = registry.classifyLifelineProbe(
      lifelineId: 'totalassist',
      httpStatus: 200,
      dnsFailed: false,
      body: 'Our grant fund is currently closed to new applications.',
      priorFailures: 0,
      configuredUrl: 'https://totalassist.org/',
      finalUrl: 'https://totalassist.org/',
    );
    expect(umbrella.status, equals(LifelineLiveStatus.verifyOnSite));

    final healthwellUmbrella = registry.classifyLifelineProbe(
      lifelineId: 'healthwell-foundation',
      httpStatus: 200,
      dnsFailed: false,
      body: 'Our grant fund is currently closed to new applications.',
      priorFailures: 0,
      configuredUrl: 'https://www.healthwellfoundation.org/',
      finalUrl: 'https://www.healthwellfoundation.org/',
    );
    expect(healthwellUmbrella.status, equals(LifelineLiveStatus.verifyOnSite));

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
      lifelineId: 'single-fund-test',
      httpStatus: 200,
      dnsFailed: false,
      body: 'This fund is currently closed for new applicants.',
      priorFailures: 0,
      configuredUrl: 'https://example.org/fund',
      finalUrl: 'https://example.org/fund',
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

  test('FDA 3-column HTML table parser enriches rows from detail-page main text and falls back on fetch error', () async {
    final requestedUrls = <String>[];
    final safeHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        requestedUrls.add(req.url.toString());
        if (req.url.host == 'www.fda.gov' &&
            req.url.path.contains('oncology-cancer-approvals')) {
          return http.Response(
            '<table><tbody>'
            '<tr><td><a href="/drugs/cancer-approvals/drug-a">Drug A</a></td>'
            '<td>FDA approved Drug A in a randomized Phase 3 study of 400 patients.</td>'
            '<td>12/26/2026</td></tr>'
            '<tr><td><a href="/drugs/resources-information-approved-drugs/drug-b">Drug B</a></td>'
            '<td>FDA granted approval for Drug B after progression-free survival improved.</td>'
            '<td>12/22/2026</td></tr>'
            '<tr><td><a href="/drugs/cancer-approvals/old-drug">Old Drug</a></td>'
            '<td>Older approval outside lookback window.</td>'
            '<td>09/01/2026</td></tr>'
            '</tbody></table>',
            200,
          );
        }
        if (req.url.host == 'www.fda.gov' &&
            req.url.path == '/drugs/cancer-approvals/drug-a') {
          return http.Response(
            '<html><body><main><script>window.x=1;</script>'
            '<p>BOXED WARNING: Monitor for cytokine release syndrome in 400 trial participants.</p>'
            '</main></body></html>',
            200,
          );
        }
        if (req.url.host == 'www.fda.gov' &&
            req.url.path ==
                '/drugs/resources-information-approved-drugs/drug-b') {
          return http.Response('service unavailable', 503);
        }
        return http.Response('unexpected', 404);
      }),
    );
    final registry = const SourceRegistry(
      sources: [
        SourceConfig(
          id: 'fda_oncology_approvals',
          stream: 'research',
          kind: 'html_listing',
          url: 'https://www.fda.gov/drugs/resources-information-approved-drugs/oncology-cancer-approvals-hematologic-malignancies',
          licenseTier: 'public_domain',
          credit: 'FDA Oncology Approvals',
          lookbackDays: 14,
          maxItems: 10,
        ),
      ],
      blockedHosts: {},
    );
    final adapter = SourceDiscoveryAdapter(
      safeHttp: safeHttp,
      registry: registry,
      ncbiSpacing: Duration.zero,
    );
    final batch = await adapter.discoverAll(
      nowUtc: DateTime.utc(2026, 12, 28, 12),
    );
    expect(batch.sourceErrors, isEmpty);
    expect(requestedUrls.length, equals(3));
    expect(batch.candidates.length, equals(2));
    expect(
      batch.candidates[0].url,
      equals('https://www.fda.gov/drugs/cancer-approvals/drug-a'),
    );
    expect(
      batch.candidates[0].sourceText,
      contains('randomized Phase 3 study of 400 patients'),
    );
    expect(
      batch.candidates[0].sourceText,
      contains('BOXED WARNING: Monitor for cytokine release syndrome'),
    );
    expect(batch.candidates[0].sourceText, isNot(contains('window.x=1')));
    expect(
      batch.candidates[1].url,
      equals(
        'https://www.fda.gov/drugs/resources-information-approved-drugs/drug-b',
      ),
    );
    expect(
      batch.candidates[1].sourceText,
      contains('progression-free survival improved'),
    );
  });

  test('ClinicalTrials discovery includes primary outcome measures from resultsSection', () async {
    final safeHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        return http.Response(
          jsonEncode({
            'studies': [
              {
                'protocolSection': {
                  'identificationModule': {
                    'nctId': 'NCT09999999',
                    'briefTitle': 'Phase 3 trial with outcomes',
                  },
                  'statusModule': {
                    'overallStatus': 'COMPLETED',
                    'resultsFirstPostDateStruct': {'date': '2026-12-26'},
                  },
                  'descriptionModule': {
                    'briefSummary': 'Randomized study of 310 adults.',
                  },
                },
                'resultsSection': {
                  'outcomeMeasuresModule': {
                    'outcomeMeasures': [
                      {
                        'type': 'PRIMARY',
                        'title': 'Progression-free survival',
                        'timeFrame': '24 months',
                        'description': 'Median progression-free survival was 11.4 months vs 7.2 months.',
                      },
                    ],
                  },
                },
              },
            ],
          }),
          200,
        );
      }),
    );
    final registry = const SourceRegistry(
      sources: [
        SourceConfig(
          id: 'clinicaltrials_phase3_results',
          stream: 'research',
          kind: 'clinicaltrials_v2',
          url: 'https://clinicaltrials.gov/api/v2/studies',
          licenseTier: 'public_domain',
          credit: 'ClinicalTrials.gov',
          lookbackDays: 30,
          maxItems: 5,
        ),
      ],
      blockedHosts: {},
    );
    final adapter = SourceDiscoveryAdapter(
      safeHttp: safeHttp,
      registry: registry,
      ncbiSpacing: Duration.zero,
    );
    final batch = await adapter.discoverAll(
      nowUtc: DateTime.utc(2026, 12, 28, 12),
    );
    expect(batch.sourceErrors, isEmpty);
    expect(batch.candidates.length, equals(1));
    expect(
      batch.candidates.single.sourceText,
      contains('11.4 months vs 7.2 months'),
    );
  });

  test('classifyLifelineProbe catches closed-grant wording past 15 KB of head and script markup', () {
    final headPadding = 'x' * 16000;
    final html =
        '<html><head><script>$headPadding</script></head>'
        '<body><p>Our grant fund is currently closed to new applications.</p></body></html>';
    const registry = SourceRegistry(sources: [], blockedHosts: {});
    final res = registry.classifyLifelineProbe(
      lifelineId: 'test-fund',
      httpStatus: 200,
      dnsFailed: false,
      body: html,
      priorFailures: 0,
      configuredUrl: 'https://example.org/apply',
      finalUrl: 'https://example.org/apply',
    );
    expect(res.status, equals(LifelineLiveStatus.paused));
  });

  test('Check #11 fails closed on stitch/* when git diff fails or touches ios/', () async {
    final repoRoot = File('config/ios_host_lock.json').existsSync()
        ? Directory.current.path
        : p.normalize(p.join(Directory.current.path, '..', '..'));

    // (a) origin/main...HEAD fails while origin/main exists -> must fail closed.
    final checkerA = RepoChecker(
      repoRoot,
      processRunner: (exec, args, {workingDirectory}) {
        if (args.contains('origin/main...HEAD')) {
          return ProcessResult(1, 128, '', 'diff failed');
        }
        if (args.contains('rev-parse')) {
          return ProcessResult(1, 0, 'abc123\n', '');
        }
        return ProcessResult(1, 0, '', '');
      },
    );
    final resA = (await checkerA.runAll(headRef: 'stitch/ui-tweaks'))
        .singleWhere((r) => r.number == 11);
    expect(resA.passed, isFalse);

    // (b) origin/main absent and HEAD~1...HEAD touches ios/ -> must fail closed.
    final checkerB = RepoChecker(
      repoRoot,
      processRunner: (exec, args, {workingDirectory}) {
        if (args.contains('origin/main...HEAD')) {
          return ProcessResult(1, 128, '', 'unknown revision');
        }
        if (args.contains('rev-parse')) {
          return ProcessResult(1, 1, '', '');
        }
        if (args.contains('HEAD~1...HEAD')) {
          return ProcessResult(
            1,
            0,
            'apps/chairside_app/ios/Runner/Info.plist\n',
            '',
          );
        }
        return ProcessResult(1, 0, '', '');
      },
    );
    final resB = (await checkerB.runAll(headRef: 'stitch/ui-tweaks'))
        .singleWhere((r) => r.number == 11);
    expect(resB.passed, isFalse);

    // (c) origin/main absent and HEAD~1...HEAD also fails -> must fail closed.
    final checkerC = RepoChecker(
      repoRoot,
      processRunner: (exec, args, {workingDirectory}) {
        if (args.contains('rev-parse')) {
          return ProcessResult(1, 1, '', '');
        }
        return ProcessResult(1, 128, '', 'shallow error');
      },
    );
    final resC = (await checkerC.runAll(headRef: 'stitch/ui-tweaks'))
        .singleWhere((r) => r.number == 11);
    expect(resC.passed, isFalse);
  });

  test('SafeHttpClient pins validated DNS IP without second lookup and forwards SNI host', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((clientSocket) {
      clientSocket.listen((_) {
        clientSocket.write(
          'HTTP/1.1 200 OK\r\n'
          'Content-Length: 2\r\n'
          'Connection: close\r\n\r\n'
          'ok',
        );
        clientSocket.flush().then((_) => clientSocket.close());
      });
    });

    var lookupCalls = 0;
    final recorded = <({InternetAddress address, int port, String sniHost})>[];
    final safeHttp = SafeHttpClient(
      lookup: (host) async {
        lookupCalls++;
        if (lookupCalls == 1) {
          return [InternetAddress('93.184.216.34')];
        }
        return [InternetAddress('127.0.0.1')];
      },
      socketConnector: (address, port, sniHost) async {
        recorded.add((address: address, port: port, sniHost: sniHost));
        return Socket.connect(InternetAddress.loopbackIPv4, server.port);
      },
    );
    addTearDown(safeHttp.close);

    final resp = await safeHttp.getText(Uri.parse('https://example.org/data'));
    expect(lookupCalls, equals(1));
    expect(recorded.length, equals(1));
    expect(recorded.single.address.address, equals('93.184.216.34'));
    expect(recorded.single.port, equals(443));
    expect(recorded.single.sniHost, equals('example.org'));
    expect(resp.body, equals('ok'));
  });
}
