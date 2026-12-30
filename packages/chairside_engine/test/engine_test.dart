import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
      equals(
        'slow, warm, calm somatic therapist pacing at 72 bpm, soft unhurried cadence, gentle falling intonation, grounded and reassuring, zero theatricality',
      ),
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

  test('FDA 3-column HTML table parser enriches rows from detail-page main text and skips <100-word rows on fetch error', () async {
    final requestedUrls = <String>[];
    final clinicalDetail =
        'BOXED WARNING: Monitor for cytokine release syndrome in 400 trial participants. '
        'The agency approved Drug A in combination with standard chemotherapy for adults with '
        'previously untreated advanced solid tumors based on a multicenter randomized Phase 3 study. '
        'Patients were randomized one to one to receive Drug A or placebo alongside standard care '
        'every three weeks until disease progression or unacceptable toxicity. Baseline imaging, '
        'performance status, organ function, and biomarker expression were stratified before treatment. '
        'Median progression-free survival improved meaningfully compared with the control group, while '
        'overall survival follow-up remains ongoing. Common adverse reactions included fatigue, nausea, '
        'rash, and decreased blood counts. Clinicians should review full prescribing information and '
        'follow recommended dose-modification guidance for immune-mediated reactions.';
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
            '<p>$clinicalDetail</p>'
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
    expect(requestedUrls.length, equals(3));
    expect(batch.candidates.length, equals(1));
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
      countWords(batch.candidates[0].sourceText),
      greaterThanOrEqualTo(110),
    );
    expect(batch.sourceErrors['fda_oncology_approvals'], contains('HTTP 503'));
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

  test('RSS and GOV.UK adapters enrich full article text and dedupe FDA press releases against oncology approvals', () async {
    final fullBodyWords = List<String>.generate(
      125,
      (i) => 'clinicalterm$i',
    ).join(' ');
    final safeHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        final url = req.url.toString();
        if (url == 'https://www.fda.gov/approvals-table') {
          return http.Response(
            '<table><tbody>'
            '<tr><td><a href="/drugs/cancer-approvals/tarlatamab-dlle">tarlatamab-dlle (Imdelltra)</a></td>'
            '<td>FDA approved tarlatamab-dlle for extensive-stage small cell lung cancer.</td>'
            '<td>12/27/2026</td></tr>'
            '</tbody></table>',
            200,
          );
        }
        if (url ==
            'https://www.fda.gov/drugs/cancer-approvals/tarlatamab-dlle') {
          return http.Response(
            '<html><body><main><p>BOXED WARNING: $fullBodyWords</p></main></body></html>',
            200,
          );
        }
        if (url == 'https://www.fda.gov/press-rss.xml') {
          return http.Response(
            '<rss><channel>'
            '<item><title>FDA Approves First Therapy Tarlatamab for Small Cell Lung Cancer</title>'
            '<link>http://www.fda.gov/news-events/press-announcements/tarlatamab</link>'
            '<description>Short teaser for tarlatamab approval in lung cancer.</description>'
            '<pubDate>Mon, 28 Dec 2026 08:00:00 GMT</pubDate></item>'
            '<item><title>FDA Approves Distinct Oncology Agent Zanubrutinib for Lymphoma</title>'
            '<link>https://www.fda.gov/news-events/press-announcements/zanubrutinib</link>'
            '<description>Short oncology teaser for lymphoma patients.</description>'
            '<pubDate>Mon, 28 Dec 2026 09:00:00 GMT</pubDate></item>'
            '</channel></rss>',
            200,
          );
        }
        if (url ==
            'https://www.fda.gov/news-events/press-announcements/tarlatamab') {
          return http.Response(
            '<html><body><main><p>Press release body $fullBodyWords</p></main></body></html>',
            200,
          );
        }
        if (url ==
            'https://www.fda.gov/news-events/press-announcements/zanubrutinib') {
          return http.Response(
            '<html><body><article><p>Distinct press article $fullBodyWords</p></article></body></html>',
            200,
          );
        }
        if (req.url.host == 'www.gov.uk' &&
            req.url.path == '/api/search.json') {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'title': 'MHRA approves new cancer therapy guidance',
                  'link': '/government/news/mhra-cancer-guidance',
                  'description': 'Short MHRA summary.',
                  'public_timestamp': '2026-12-27T12:00:00Z',
                },
              ],
            }),
            200,
          );
        }
        if (url == 'https://www.gov.uk/government/news/mhra-cancer-guidance') {
          return http.Response(
            '<html><body><nav>Skip nav</nav><p>GOV.UK full cancer safety guidance $fullBodyWords</p><footer>Footer</footer></body></html>',
            200,
          );
        }
        return http.Response('not found', 404);
      }),
    );
    const registry = SourceRegistry(
      sources: [
        SourceConfig(
          id: 'fda_oncology_approvals',
          stream: 'research',
          kind: 'html_listing',
          url: 'https://www.fda.gov/approvals-table',
          licenseTier: 'public_domain',
          credit: 'FDA',
          lookbackDays: 14,
          maxItems: 5,
        ),
        SourceConfig(
          id: 'fda_press_releases',
          stream: 'research',
          kind: 'rss',
          url: 'https://www.fda.gov/press-rss.xml',
          licenseTier: 'public_domain',
          credit: 'FDA',
          filter: 'oncology_screen',
          lookbackDays: 14,
          maxItems: 5,
        ),
        SourceConfig(
          id: 'mhra_cancer',
          stream: 'research',
          kind: 'govuk_json',
          url: 'https://www.gov.uk/api/search.json?q=cancer',
          licenseTier: 'open_access',
          credit: 'MHRA',
          lookbackDays: 14,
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
    final fdaTable = batch.candidates
        .where((c) => c.sourceId == 'fda_oncology_approvals')
        .toList();
    final fdaPress = batch.candidates
        .where((c) => c.sourceId == 'fda_press_releases')
        .toList();
    final mhra = batch.candidates
        .where((c) => c.sourceId == 'mhra_cancer')
        .toList();
    expect(fdaTable.length, equals(1));
    expect(fdaPress.length, equals(1));
    expect(fdaPress.single.title, contains('Zanubrutinib'));
    expect(countWords(fdaPress.single.sourceText), greaterThanOrEqualTo(110));
    expect(batch.sourceCounts['fda_press_releases'], equals(1));
    expect(mhra.length, equals(1));
    expect(
      mhra.single.sourceText,
      contains('GOV.UK full cancer safety guidance'),
    );
    expect(mhra.single.sourceText, isNot(contains('Skip nav')));
    expect(countWords(mhra.single.sourceText), greaterThanOrEqualTo(110));
  });

  test('SafeHttpClient fails over across hung primary IP within 5s per-address cap', () async {
    expect(
      SafeHttpClient().perAddressConnectTimeout,
      equals(const Duration(seconds: 5)),
    );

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

    final attemptedIps = <String>[];
    final safeHttp = SafeHttpClient(
      timeout: const Duration(seconds: 30),
      lookup: (_) async => [
        InternetAddress('93.184.216.34'),
        InternetAddress('93.184.216.35'),
      ],
      socketConnector: (address, port, sniHost) {
        attemptedIps.add(address.address);
        if (address.address == '93.184.216.34') {
          return Completer<Socket>().future;
        }
        return Socket.connect(InternetAddress.loopbackIPv4, server.port);
      },
    );
    addTearDown(safeHttp.close);

    final sw = Stopwatch()..start();
    final resp = await safeHttp.getText(Uri.parse('https://example.org/data'));
    sw.stop();
    expect(attemptedIps, equals(['93.184.216.34', '93.184.216.35']));
    expect(resp.body, equals('ok'));
    expect(sw.elapsed, greaterThanOrEqualTo(const Duration(seconds: 4)));
    expect(sw.elapsed, lessThan(const Duration(seconds: 8)));

    // Also verify remainingDeadline < 5s caps the per-address attempt.
    final tightHttp = SafeHttpClient(
      timeout: const Duration(milliseconds: 250),
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      socketConnector: (_, _, _) => Completer<Socket>().future,
    );
    addTearDown(tightHttp.close);
    final tightSw = Stopwatch()..start();
    await expectLater(
      tightHttp.getText(Uri.parse('https://example.org/slow')),
      throwsA(
        anyOf(
          isA<TimeoutException>(),
          isA<SafeHttpException>(),
          isA<http.ClientException>(),
        ),
      ),
    );
    tightSw.stop();
    expect(tightSw.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('Check #11 uses --no-renames so git mv of protected workflow fails on stitch/* branch', () async {
    final repoRoot = File('config/ios_host_lock.json').existsSync()
        ? Directory.current.path
        : p.normalize(p.join(Directory.current.path, '..', '..'));
    final tmpRepo = Directory.systemTemp.createTempSync('chairside_r4_gitmv_');
    addTearDown(() {
      if (tmpRepo.existsSync()) tmpRepo.deleteSync(recursive: true);
    });

    final lockFile = File(p.join(repoRoot, 'config', 'ios_host_lock.json'));
    final lockJson =
        jsonDecode(lockFile.readAsStringSync()) as Map<String, Object?>;
    final lockedFiles = (lockJson['files']! as Map<String, Object?>).keys;

    void copyRel(String relPath) {
      final src = File(p.join(repoRoot, relPath));
      final dst = File(p.join(tmpRepo.path, relPath));
      dst.parent.createSync(recursive: true);
      dst.writeAsBytesSync(src.readAsBytesSync());
    }

    for (final entity in Directory(p.join(repoRoot, 'config')).listSync()) {
      if (entity is File && entity.path.endsWith('.json')) {
        copyRel(p.join('config', p.basename(entity.path)));
      }
    }
    for (final rel in lockedFiles) {
      copyRel(rel);
    }
    copyRel('.github/workflows/ci.yml');

    void runGit(List<String> args) {
      final res = Process.runSync('git', args, workingDirectory: tmpRepo.path);
      expect(
        res.exitCode,
        equals(0),
        reason: 'git ${args.join(' ')} failed: ${res.stderr}',
      );
    }

    runGit(['init', '-b', 'main']);
    runGit(['config', 'user.email', 'test@example.org']);
    runGit(['config', 'user.name', 'Test User']);
    runGit(['add', '-A']);
    runGit(['commit', '-m', 'base commit']);
    runGit(['update-ref', 'refs/remotes/origin/main', 'HEAD']);
    runGit(['checkout', '-b', 'stitch/rename-workflow']);
    Directory(p.join(tmpRepo.path, 'docs')).createSync(recursive: true);
    runGit(['mv', '.github/workflows/ci.yml', 'docs/moved-ci.yml']);
    runGit(['commit', '-m', 'move ci workflow']);

    final res = (await RepoChecker(tmpRepo.path).runAll(
      headRef: 'stitch/rename-workflow',
    )).singleWhere((r) => r.number == 11);
    expect(res.passed, isFalse);
    expect(res.errors.join('\n'), contains('.github/workflows/ci.yml'));
  });

  test('Round 5 prompts meet FK <= 9.0 and include verbatim number rule and banned words', () {
    final repoRoot = File('config/ai_models.json').existsSync()
        ? Directory.current.path
        : p.normalize(p.join(Directory.current.path, '..', '..'));
    final draftStory = File(p.join(repoRoot, 'prompts', 'draft_story.v1.md'))
        .readAsStringSync();
    final draftDrop = File(p.join(repoRoot, 'prompts', 'draft_drop.v1.md'))
        .readAsStringSync();
    final triage = File(p.join(repoRoot, 'prompts', 'triage.v1.md'))
        .readAsStringSync();

    final auditGrounding = File(
      p.join(repoRoot, 'prompts', 'audit_grounding.v1.md'),
    ).readAsStringSync();
    final auditSafety = File(
      p.join(repoRoot, 'prompts', 'audit_clinical_safety.v1.md'),
    ).readAsStringSync();

    const strictJsonLine =
        'Return strict JSON only: a single valid JSON object with no Markdown code fences and no commentary before or after.';
    for (final prompt in [
      triage,
      draftStory,
      draftDrop,
      auditGrounding,
      auditSafety,
    ]) {
      expect(prompt, contains(strictJsonLine));
    }

    const storyWhy =
        'In the KEYNOTE-522 trial, people with early breast cancer went longer before their cancer came back or grew. Side effects were more common with the added immunotherapy.';
    const dropBody =
        'You may be able to take unpaid leave in short blocks, such as a half day for each infusion. You do not have to use it all at once.';
    expect(fleschKincaidGrade(storyWhy), lessThanOrEqualTo(9.0));
    expect(fleschKincaidGrade(dropBody), lessThanOrEqualTo(9.0));
    expect(draftStory, contains(storyWhy));
    expect(draftStory, contains('popular trial name or acronym'));
    expect(auditGrounding, contains('either `title` or `source_text`'));
    expect(draftDrop, contains(dropBody));
    for (final prompt in [draftStory, draftDrop]) {
      expect(
        prompt,
        contains(
          'Copy every number and unit exactly as the source prints it, even when spelled out.',
        ),
      );
      expect(prompt, contains('Never use square brackets.'));
      for (final word in [
        'cure',
        'cures',
        'cured',
        'curing',
        'miracle',
        'miracles',
        'miraculous',
        'breakthrough',
        'breakthroughs',
        'game-changer',
        'game changer',
        'revolutionary',
        'magic bullet',
        'silver bullet',
        'guaranteed',
        '100% safe',
        'zero risk',
        'always works',
        'fight',
        'fights',
        'fighting',
        'battle',
        'battles',
        'battled',
        'battling',
        'war on cancer',
        'fighter',
        'fighters',
        'warrior',
        'warriors',
        'lose the battle',
        'lost the battle',
        'losing the battle',
        'beat cancer',
        'beating cancer',
        'brave',
        'courageous',
        'manifest',
        'manifesting',
        'vibrations',
        'chakras',
        'toxins',
        'detox',
        'alkaline',
        'everything happens for a reason',
        'blessing in disguise',
        'good vibes only',
        'stay positive',
        'silver lining',
      ]) {
        expect(prompt, contains(word));
      }
    }
    for (final stage in [
      'phase_2',
      'phase_3_rct',
      'guideline_review',
      'approved',
    ]) {
      expect(triage, contains('"$stage"'));
      expect(draftStory, contains('"$stage"'));
    }
    expect(triage, contains('"evidence_stage": null'));
    const stageMappingBlock =
        'Use `"phase_3_rct"` only when the source names Phase 3. '
        'Use `"phase_2"` for Phase 2 trials and for any randomized human trial that names no phase. '
        'Use `"guideline_review"` for systematic reviews, clinical practice guidelines, and regulator safety notices (alerts, recalls, defect notices, label warnings, withdrawals). '
        'Use `"approved"` only for a new or expanded FDA, EMA, or MHRA approval.';
    for (final prompt in [triage, draftStory, auditSafety]) {
      expect(prompt, contains(stageMappingBlock));
    }
    const newCureNote =
        '(name the result the source measured instead; use complete remission only if the source does)';
    const oldCureNote =
        'say complete remission or curative-intent treatment instead';
    for (final prompt in [draftStory, draftDrop]) {
      expect(prompt, contains(newCureNote));
      expect(prompt, isNot(contains(oldCureNote)));
    }
  });

  test('NCBI discovery paces across consecutive sources, retries once on 429, and normalizes middle-dot decimals', () async {
    final callLog = <({String key, DateTime at})>[];
    var source2SearchAttempts = 0;
    final safeHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        final term = req.url.queryParameters['term'] ?? '';
        final idParam = req.url.queryParameters['id'] ?? '';
        if (req.url.path.endsWith('esearch.fcgi')) {
          callLog.add((key: 'esearch:$term', at: DateTime.now()));
          if (term == 'query_two') {
            source2SearchAttempts++;
            if (source2SearchAttempts == 1) {
              return http.Response('rate limited', 429);
            }
            return http.Response(
              jsonEncode({
                'esearchresult': {
                  'idlist': ['8800002'],
                },
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['8800001'],
              },
            }),
            200,
          );
        }
        callLog.add((key: 'efetch:$idParam', at: DateTime.now()));
        final abstractText = idParam == '8800001'
            ? 'Median overall survival was 11\u00B75 months versus 8&#183;2 months in this randomized trial.'
            : 'Median progression-free survival was 6&#xb7;4 months versus 4&middot;1 months in this trial.';
        return http.Response(
          '<PubmedArticleSet>'
          '<PubmedArticle><MedlineCitation><PMID>$idParam</PMID>'
          '<Article><ArticleTitle>Lancet trial $idParam</ArticleTitle>'
          '<Abstract><AbstractText>$abstractText</AbstractText></Abstract>'
          '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>The Lancet</Title></Journal>'
          '</Article></MedlineCitation></PubmedArticle>'
          '</PubmedArticleSet>',
          200,
          headers: {'content-type': 'text/xml; charset=utf-8'},
        );
      }),
    );
    final registry = SourceRegistry(
      sources: const [
        SourceConfig(
          id: 'pubmed_one',
          kind: 'ncbi_eutils',
          stream: 'research',
          url: 'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi',
          licenseTier: 'metadata_and_abstract',
          credit: 'Source: PubMed.',
          query: 'query_one',
          lookbackDays: 10,
          maxItems: 2,
        ),
        SourceConfig(
          id: 'pubmed_two',
          kind: 'ncbi_eutils',
          stream: 'research',
          url: 'https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi',
          licenseTier: 'metadata_and_abstract',
          credit: 'Source: PubMed.',
          query: 'query_two',
          lookbackDays: 10,
          maxItems: 2,
        ),
      ],
      blockedHosts: const {},
    );
    final adapter = SourceDiscoveryAdapter(
      safeHttp: safeHttp,
      registry: registry,
      ncbiSpacing: const Duration(milliseconds: 60),
      ncbiRetryDelay: const Duration(milliseconds: 80),
    );
    final batch = await adapter.discoverAll(
      nowUtc: DateTime.utc(2026, 12, 28, 12),
    );
    expect(batch.sourceErrors, isEmpty);
    expect(source2SearchAttempts, equals(2));
    expect(callLog.length, equals(5));
    for (var i = 1; i < callLog.length; i++) {
      final deltaMs = callLog[i].at
          .difference(callLog[i - 1].at)
          .inMilliseconds;
      expect(
        deltaMs,
        greaterThanOrEqualTo(50),
        reason:
            'Expected >=50ms between ${callLog[i - 1].key} and ${callLog[i].key}, got ${deltaMs}ms',
      );
    }
    expect(
      batch.candidates[0].sourceText,
      contains('11.5 months versus 8.2 months'),
    );
    expect(
      batch.candidates[1].sourceText,
      contains('6.4 months versus 4.1 months'),
    );
  });

  test('FDA press release mentioning approval drug stem in body within 1 day is deduplicated', () async {
    final filler = List.filled(
      22,
      'Randomized adults completed safety monitoring and imaging follow-up.',
    ).join(' ');
    final safeHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        final path = req.url.path;
        if (path.contains('oncology-cancerhematologic-malignancies')) {
          return http.Response(
            '<table><tbody>'
            '<tr><td><a href="/drugs/resources-information-approved-drugs/tarlatamab-dlle">FDA grants approval to tarlatamab-dlle for extensive stage SCLC</a></td>'
            '<td>FDA granted approval to tarlatamab-dlle for adults with small cell lung cancer.</td>'
            '<td>12/27/2026</td></tr>'
            '</tbody></table>',
            200,
          );
        }
        if (path ==
            '/drugs/resources-information-approved-drugs/tarlatamab-dlle') {
          return http.Response(
            '<main><p>Tarlatamab-dlle detail. $filler</p></main>',
            200,
          );
        }
        if (path.endsWith('rss.xml')) {
          return http.Response(
            '<rss><channel>'
            '<item>'
            '<title>FDA Approves New Targeted Option for Small Cell Lung Cancer</title>'
            '<link>https://www.fda.gov/news-events/press-announcements/targeted-option-1</link>'
            '<pubDate>Mon, 28 Dec 2026 08:00:00 GMT</pubDate>'
            '<description>Today the agency approved tarlatamab for extensive stage disease. $filler</description>'
            '</item>'
            '<item>'
            '<title>FDA Approves New Targeted Option Five Days Earlier</title>'
            '<link>https://www.fda.gov/news-events/press-announcements/targeted-option-2</link>'
            '<pubDate>Tue, 22 Dec 2026 08:00:00 GMT</pubDate>'
            '<description>Earlier notice referencing tarlatamab in body text. $filler</description>'
            '</item>'
            '<item>'
            '<title>FDA Approves Distinct Hematology Option</title>'
            '<link>https://www.fda.gov/news-events/press-announcements/distinct-drug</link>'
            '<pubDate>Mon, 28 Dec 2026 09:00:00 GMT</pubDate>'
            '<description>Today the agency approved zanubrutinib for lymphoma. $filler</description>'
            '</item>'
            '</channel></rss>',
            200,
          );
        }
        return http.Response('not found', 404);
      }),
    );
    final registry = SourceRegistry(
      sources: const [
        SourceConfig(
          id: 'fda_oncology_approvals',
          kind: 'html_listing',
          stream: 'research',
          url: 'https://www.fda.gov/drugs/cancer-approvals/oncology-cancerhematologic-malignancies-approval-notifications',
          licenseTier: 'public_domain',
          credit: 'Source: FDA.',
          lookbackDays: 10,
          maxItems: 5,
        ),
        SourceConfig(
          id: 'fda_press_releases',
          kind: 'rss',
          stream: 'research',
          url: 'https://www.fda.gov/about-fda/contact-fda/stay-informed/rss-feeds/press-releases/rss.xml',
          licenseTier: 'public_domain',
          credit: 'Source: FDA.',
          lookbackDays: 10,
          maxItems: 5,
        ),
      ],
      blockedHosts: const {},
    );
    final batch = await SourceDiscoveryAdapter(
      safeHttp: safeHttp,
      registry: registry,
      ncbiSpacing: Duration.zero,
    ).discoverAll(nowUtc: DateTime.utc(2026, 12, 28, 12));
    expect(batch.sourceErrors, isEmpty);
    final pressUrls = batch.candidates
        .where((c) => c.sourceId == 'fda_press_releases')
        .map((c) => c.url)
        .toList();
    expect(
      pressUrls,
      isNot(
        contains(
          'https://www.fda.gov/news-events/press-announcements/targeted-option-1',
        ),
      ),
    );
    expect(
      pressUrls,
      contains(
        'https://www.fda.gov/news-events/press-announcements/targeted-option-2',
      ),
    );
    expect(
      pressUrls,
      contains(
        'https://www.fda.gov/news-events/press-announcements/distinct-drug',
      ),
    );
  });

  test('AudioEncoder.stitchPacedSegmentsWav trims lead silence, keeps 250ms breath tail before 25ms fade-out, and inserts exact pauseMs zeros', () async {
    final scratch = Directory.systemTemp.createTempSync('chairside-stitch-');
    addTearDown(() => scratch.deleteSync(recursive: true));

    Uint8List makePcm({
      required int leadSilenceSamples,
      required int toneSamples,
      required int trailSilenceSamples,
      int trailAmp = 0,
    }) {
      final total = leadSilenceSamples + toneSamples + trailSilenceSamples;
      final data = ByteData(total * 2);
      for (var i = 0; i < toneSamples; i++) {
        data.setInt16((leadSilenceSamples + i) * 2, 8000, Endian.little);
      }
      if (trailAmp != 0) {
        for (var i = 0; i < trailSilenceSamples; i++) {
          data.setInt16(
            (leadSilenceSamples + toneSamples + i) * 2,
            trailAmp,
            Endian.little,
          );
        }
      }
      return data.buffer.asUint8List();
    }

    final seg0 = AudioEncoder.wrapPcm24kMonoS16leWav(
      makePcm(
        leadSilenceSamples: 12000, // 500ms -> trimmed to 180ms (4320 samples)
        toneSamples: 2400, // 100ms
        trailSilenceSamples:
            12000, // 500ms -> trimmed to 250ms tail + 25ms fade (6600 samples)
        trailAmp: 100, // below -45 dBFS threshold (184)
      ),
    );
    final seg1 = AudioEncoder.wrapPcm24kMonoS16leWav(
      makePcm(
        leadSilenceSamples: 0,
        toneSamples: 2400, // 100ms
        trailSilenceSamples: 0,
      ),
    );

    final outPath = await const AudioEncoder().stitchPacedSegmentsWav(
      clipId: 'paced-test',
      segments: [
        (audioBytes: seg0, pauseMs: 1000),
        (audioBytes: seg1, pauseMs: 0),
      ],
      scratchDir: scratch.path,
    );
    final wav = File(outPath).readAsBytesSync();
    expect(wav.length, greaterThan(44));
    final pcmLen = wav.length - 44;
    // seg0 trimmed: 4320 + 2400 + 6600 = 13320 samples
    // pause: 24000 samples (1000ms @ 24kHz)
    // seg1: 2400 samples
    const expectedSamples = 13320 + 24000 + 2400;
    expect(pcmLen, equals(expectedSamples * 2));

    final samples = ByteData.sublistView(wav, 44);
    // Breath tail inside 250ms window after seg0 tone stays preserved at full level.
    expect(
      samples.getInt16((4320 + 2400 + 3000) * 2, Endian.little),
      equals(100),
    );
    // Final sample of seg0 after 25ms cosine fade-out reaches zero.
    expect(samples.getInt16(13319 * 2, Endian.little).abs(), lessThan(5));
    // Pause region right after seg0 must be exact digital zero.
    for (var i = 13320; i < 13320 + 24000; i += 240) {
      expect(samples.getInt16(i * 2, Endian.little), equals(0));
    }
    // seg1 edge samples must be cosine-faded (much smaller than steady 8000).
    final seg1Start = 13320 + 24000;
    expect(samples.getInt16(seg1Start * 2, Endian.little).abs(), lessThan(500));
    expect(
      samples.getInt16((seg1Start + 1200) * 2, Endian.little),
      equals(8000),
    );
    expect(
      samples.getInt16((seg1Start + 2399) * 2, Endian.little).abs(),
      lessThan(500),
    );
  });

  test('CloudflareDirectDeployer reads files once and uploads buckets with bounded concurrency', () async {
    final siteDir = Directory.systemTemp.createTempSync('chairside-cf-par-');
    addTearDown(() => siteDir.deleteSync(recursive: true));
    for (var i = 0; i < 6; i++) {
      File(p.join(siteDir.path, 'file-$i.txt')).writeAsStringSync('payload-$i');
    }

    var activeUploads = 0;
    var maxConcurrent = 0;
    var uploadedBuckets = 0;
    final mockClient = MockClient((req) async {
      if (req.url.path.endsWith('/settings')) {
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
      if (req.url.path.contains('/assets-upload-session')) {
        final manifest =
            (jsonDecode(req.body) as Map<String, Object?>)['manifest']!
                as Map<String, Object?>;
        final hashes = manifest.values
            .map((v) => (v! as Map<String, Object?>)['hash']! as String)
            .toList();
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {
              'jwt': 'upload-tok',
              'buckets': [
                for (final h in hashes) [h],
              ],
            },
          }),
          200,
        );
      }
      if (req.url.path.contains('/assets/upload')) {
        activeUploads++;
        if (activeUploads > maxConcurrent) maxConcurrent = activeUploads;
        await Future<void>.delayed(const Duration(milliseconds: 25));
        uploadedBuckets++;
        activeUploads--;
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'completion-jwt-$uploadedBuckets'},
          }),
          201,
        );
      }
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });

    final deployer = CloudflareDirectDeployer(
      accountId: 'acct-test',
      apiToken: 'tok-test',
      httpClient: mockClient,
    );
    final headersFile = File(p.join(siteDir.path, '_headers'))
      ..writeAsStringSync('/*\n  X-Test: 1\n');
    final result = await deployer.deployDirectory(
      scriptName: 'chairside-edition',
      assetsDir: siteDir.path,
      headersPath: headersFile.path,
    );
    expect(result.uploadedBuckets, equals(6));
    expect(maxConcurrent, inInclusiveRange(2, 3));
  });
}
