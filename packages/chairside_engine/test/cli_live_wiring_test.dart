import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'support/in_memory_d1.dart';

const String _fullTrialAbstract =
    'Phase 3 trial randomized 420 adults to drug A plus standard care versus standard care alone. '
    'Eligible participants had biopsy-confirmed disease, measurable lesions on baseline imaging, '
    'adequate organ function, and no prior systemic therapy for advanced illness. Randomization '
    'was stratified by performance status, geographic region, and baseline biomarker profile. '
    'Median progression-free survival was 9.4 months versus 6.1 months. Secondary endpoints '
    'included objective response rate, patient-reported symptom scores, health-related quality '
    'of life, and safety monitoring across scheduled clinic visits every three weeks. Overall '
    'survival follow-up remains ongoing pending the prespecified number of events. Serious '
    'adverse events occurred more often with drug A. Clinicians monitored blood counts, liver '
    'enzymes, fatigue, nausea, and rash throughout treatment cycles and applied standardized '
    'dose-reduction rules whenever grade 3 toxicities developed.';

String _repoRoot() => File('config/site.json').existsSync()
    ? Directory.current.path
    : Directory('../..').resolveSymbolicLinksSync();

Future<({String pem, EditionKeySet keySet})> _generateTestEd25519() async {
  final dir = Directory.systemTemp.createTempSync('chairside-ed-test-');
  try {
    final privPath = '${dir.path}/test.pem';
    final gen = await Process.run('openssl', [
      'genpkey',
      '-algorithm',
      'ED25519',
      '-out',
      privPath,
    ]);
    expect(gen.exitCode, equals(0));
    final pem = File(privPath).readAsStringSync();
    final signer = EditionSigner.fromPkcs8Pem(keyId: 'test-key-1', pem: pem);
    final pub = await signer.publicKeyBase64();
    return (
      pem: pem,
      keySet: EditionKeySet(
        activeKeyId: 'test-key-1',
        keys: {'test-key-1': pub},
      ),
    );
  } finally {
    dir.deleteSync(recursive: true);
  }
}

http.Response _geminiTextResponse(Map<String, Object?> jsonBody) =>
    http.Response(
      jsonEncode({
        'status': 'completed',
        'usage': {
          'total_input_tokens': 120,
          'total_output_tokens': 180,
          'total_thought_tokens': 20,
          'total_tokens': 320,
        },
        'steps': [
          {
            'type': 'model_output',
            'content': [
              {'type': 'text', 'text': jsonEncode(jsonBody)},
            ],
          },
        ],
      }),
      200,
    );

void main() {
  late String root;
  late String testPem;
  late EditionKeySet testKeySet;
  late Uint8List sampleWavBytes;
  final fixedNow = DateTime.utc(2026, 12, 28, 12, 0, 0);

  setUpAll(() async {
    root = _repoRoot();
    final kp = await _generateTestEd25519();
    testPem = kp.pem;
    testKeySet = kp.keySet;

    final dir = Directory.systemTemp.createTempSync('chairside-wav-fixture-');
    try {
      final wavPath = '${dir.path}/sine.wav';
      final res = await Process.run('ffmpeg', [
        '-y',
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=440:duration=1',
        '-ac',
        '1',
        '-ar',
        '24000',
        wavPath,
      ]);
      expect(res.exitCode, equals(0));
      sampleWavBytes = File(wavPath).readAsBytesSync();
    } finally {
      dir.deleteSync(recursive: true);
    }
  });

  test(
    'smoke initializes D1 schema/seeds and --live pings all 3 text models',
    () async {
      final d1 = InMemoryD1Database();
      final geminiCalls = <String>[];
      final geminiHttp = MockClient((req) async {
        expect(req.headers['x-goog-api-key'], equals('gemini-test-key'));
        expect(req.url.query, isEmpty);
        final body = jsonDecode(req.body) as Map<String, Object?>;
        expect(body['store'], isFalse);
        geminiCalls.add(body['model']! as String);
        return _geminiTextResponse({'ok': true});
      });

      final out = StringBuffer();
      final err = StringBuffer();
      final exit = await runEngineCli(
        ['smoke', '--live'],
        repoRoot: root,
        out: out,
        err: err,
        dependencies: EngineDependencies(
          d1: d1,
          geminiHttpClient: geminiHttp,
          keySet: testKeySet,
          clock: () => fixedNow,
          apiSpacing: Duration.zero,
          environment: {
            'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
            'CLOUDFLARE_D1_DATABASE_ID': 'db-test',
            'CLOUDFLARE_API_TOKEN': 'cf-token-test',
            'GEMINI_API_KEY': 'gemini-test-key',
            'EDITION_SIGNING_KEY': testPem,
          },
        ),
      );
      expect(exit, equals(0), reason: err.toString());
      expect(d1.lifelines.length, equals(24));
      expect(
        geminiCalls,
        equals(['gemini-3.5-flash-lite', 'gemini-helium', 'gemini-4-neon']),
      );
      expect(d1.spendLedger.length, equals(3));
      expect(d1.spendLedger.every((row) => row['status'] == 'settled'), isTrue);
      expect(out.toString(), contains('Smoke OK'));
    },
  );

  test(
    'spend-report queries D1 ledger and enforces USD 15/mo hard cap',
    () async {
      final d1 = InMemoryD1Database();
      d1.spendLedger.add({
        'id': 1,
        'utc_month': '2026-12',
        'utc_day': '2026-12-28',
        'run_id': 'r1',
        'provider': 'google_gemini',
        'stage': 'draft',
        'model_id': 'gemini-helium',
        'store_flag': 0,
        'input_tokens': 100,
        'output_tokens': 100,
        'thought_tokens': 0,
        'reserved_micro_usd': 50000,
        'cost_micro_usd': 45000,
        'status': 'settled',
        'created_at': fixedNow.toIso8601String(),
      });

      final okOut = StringBuffer();
      final okCode = await runEngineCli(
        ['spend-report', '--enforce-caps'],
        repoRoot: root,
        out: okOut,
        dependencies: EngineDependencies(
          d1: d1,
          clock: () => fixedNow,
          environment: const {},
        ),
      );
      expect(okCode, equals(0));
      expect(okOut.toString(), contains('daily=45000/750000'));
      expect(okOut.toString(), contains('monthly=45000/15000000'));

      d1.spendLedger.add({
        'id': 2,
        'utc_month': '2026-12',
        'utc_day': '2026-12-20',
        'run_id': 'r2',
        'provider': 'google_gemini',
        'stage': 'draft',
        'model_id': 'gemini-helium',
        'store_flag': 0,
        'input_tokens': 1000,
        'output_tokens': 1000,
        'thought_tokens': 0,
        'reserved_micro_usd': 15000000,
        'cost_micro_usd': 14960000,
        'status': 'settled',
        'created_at': DateTime.utc(2026, 12, 20).toIso8601String(),
      });
      final failErr = StringBuffer();
      final failCode = await runEngineCli(
        ['spend-report', '--enforce-caps'],
        repoRoot: root,
        err: failErr,
        dependencies: EngineDependencies(
          d1: d1,
          clock: () => fixedNow,
          environment: const {},
        ),
      );
      expect(failCode, equals(1));
      expect(failErr.toString(), contains('HARD STOP'));
    },
  );

  test('sweep --no-dry-run probes 24 lifelines and persists open, paused, WAF, and 2-sweep 404 statuses', () async {
    final d1 = InMemoryD1Database();
    await ChairsideD1Repository(d1)
        .ensureSchemaAndSeeds(repoRoot: root, nowUtc: fixedNow);
    d1.lifelines['kesem']!['consecutive_fetch_failures'] = 1;

    final safeHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        final host = req.url.host;
        if (host.contains('cleaningforareason')) {
          return http.Response('This fund is currently closed.', 200);
        }
        if (host.contains('dollarfor')) {
          return http.Response('Just a moment', 403);
        }
        if (host.contains('kesem')) {
          return http.Response('Not Found', 404);
        }
        return http.Response('Welcome. Accepting applications now.', 200);
      }),
    );

    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['sweep', '--no-dry-run'],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: safeHttp,
        clock: () => fixedNow,
        lifelineSpacing: Duration.zero,
        environment: const {},
      ),
    );
    expect(exit, equals(0));
    expect(
      d1.lifelines['cleaning-for-a-reason']!['live_status'],
      equals('paused'),
    );
    expect(
      d1.lifelines['totalassist']!['live_status'],
      equals('verify_on_site'),
    );
    expect(
      d1.lifelines['dollar-for']!['live_status'],
      equals('verify_on_site'),
    );
    expect(d1.lifelines['kesem']!['consecutive_fetch_failures'], equals(2));
    expect(err.toString(), contains('ALERT broken-lifeline: kesem'));
    expect(d1.lifelines['family-reach']!['live_status'], equals('open'));
    expect(d1.pipelineRuns.length, equals(1));
  });

  test('bootstrap-resets, daily run, and override execute end-to-end with Ed25519, audio preservation, and 14-day purge', () async {
    final d1 = InMemoryD1Database();
    Map<String, Object?>? lastCfManifest;
    Map<String, Object?>? lastCfMetadata;
    final uploadedEditionFiles = <String, String>{};
    var ttsCalls = 0;

    final cfHttp = MockClient((req) async {
      if (req.url.path.endsWith('/assets-upload-session')) {
        final payload = jsonDecode(req.body) as Map<String, Object?>;
        lastCfManifest = Map<String, Object?>.from(
          payload['manifest']! as Map<Object?, Object?>,
        );
        final buckets = lastCfManifest!.values
            .map((v) => (v! as Map<Object?, Object?>)['hash']! as String)
            .where(
              (h) =>
                  !d1.audioAssetHashes.values.any((a) => a['blake3_hash'] == h),
            )
            .toList();
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {
              'jwt': 'jwt-session-1',
              'buckets': buckets.isEmpty ? <Object?>[] : [buckets],
            },
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/assets/upload')) {
        // Capture latest.json when present in multipart body.
        final rawBody = req.body;
        if (rawBody.contains('key_id') || rawBody.isNotEmpty) {
          uploadedEditionFiles['upload_called'] = 'true';
        }
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'jwt-final-1'},
          }),
          201,
        );
      }
      if (req.method == 'PUT' && req.url.path.endsWith('/chairside-edition')) {
        final match = RegExp(r'name="metadata"[\s\S]*?\r\n\r\n(\{[^\r\n]+)\r\n')
            .firstMatch(req.body);
        if (match != null) {
          lastCfMetadata = jsonDecode(match.group(1)!) as Map<String, Object?>;
        }
        return http.Response(
          jsonEncode({'success': true, 'result': <String, Object?>{}}),
          200,
        );
      }
      return http.Response('Unexpected CF path ${req.url}', 404);
    });

    final ttsVoices = <String>[];
    final geminiTtsHttp = MockClient((req) async {
      ttsCalls++;
      expect(req.url.path, equals('/v1beta/interactions'));
      final body = jsonDecode(req.body) as Map<String, Object?>;
      expect(body['store'], isFalse);
      final genCfg = body['generation_config']! as Map<String, Object?>;
      final speechCfg = genCfg['speech_config']! as List<Object?>;
      ttsVoices.add(
        (speechCfg.first! as Map<String, Object?>)['voice']! as String,
      );
      return http.Response(
        jsonEncode({
          'status': 'completed',
          'usage': {
            'total_input_tokens': 180,
            'total_output_tokens': 500,
            'total_thought_tokens': 0,
            'total_tokens': 680,
          },
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'audio', 'data': base64Encode(sampleWavBytes)},
              ],
            },
          ],
        }),
        200,
      );
    });

    // 1. Bootstrap estimate
    final estOut = StringBuffer();
    final estExit = await runEngineCli(
      ['bootstrap-resets', '--mode', 'estimate'],
      repoRoot: root,
      out: estOut,
      dependencies: EngineDependencies(environment: const {}),
    );
    expect(estExit, equals(0));
    expect(estOut.toString(), contains('post-Jan-1-2027 TTS bootstrap cost'));
    expect(estOut.toString(), contains('voice=Vindemiatrix'));

    // 2. Bootstrap synthesize-batch (defaults to Vindemiatrix, capped at 3 clips)
    final synthOut = StringBuffer();
    final synthExit = await runEngineCli(
      ['bootstrap-resets', '--mode', 'synthesize-batch'],
      repoRoot: root,
      out: synthOut,
      dependencies: EngineDependencies(
        d1: d1,
        geminiHttpClient: geminiTtsHttp,
        cloudflareHttpClient: cfHttp,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(synthExit, equals(0));
    expect(ttsCalls, equals(20));
    expect(ttsVoices.every((v) => v == 'Vindemiatrix'), isTrue);
    expect(d1.audioAssets.length, equals(3));
    expect(
      d1.audioAssets.values.every(
        (row) => row['voice_id'] == 'gemini-3.8-vindemiatrix-v1',
      ),
      isTrue,
    );
    expect(d1.audioAssetHashes.length, equals(3));
    expect(lastCfMetadata?['observability'], equals({'enabled': false}));
    final audioManifestPaths = lastCfManifest!.keys
        .where((k) => k.startsWith('/audio/v1/'))
        .toList();
    expect(audioManifestPaths.length, equals(3));

    // 2b. Single-clip Sulafat audition writing a verifiable signed envelope.
    final auditionDir = Directory.systemTemp.createTempSync(
      'chairside-audition-',
    );
    addTearDown(() => auditionDir.deleteSync(recursive: true));
    final auditionEnvelopePath = '${auditionDir.path}/latest.json';
    final auditionOut = StringBuffer();
    final auditionErr = StringBuffer();
    final auditionExit = await runEngineCli(
      [
        'bootstrap-resets',
        '--mode',
        'synthesize-batch',
        '--voice',
        'Sulafat',
        '--limit',
        '1',
        '--out-envelope',
        auditionEnvelopePath,
      ],
      repoRoot: root,
      out: auditionOut,
      err: auditionErr,
      dependencies: EngineDependencies(
        d1: d1,
        geminiHttpClient: geminiTtsHttp,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow.add(const Duration(seconds: 2)),
        apiSpacing: Duration.zero,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
          'EDITION_SIGNING_KEY': testPem,
        },
      ),
    );
    expect(auditionExit, equals(0), reason: auditionErr.toString());
    expect(ttsCalls, equals(28));
    expect(ttsVoices.skip(20).every((v) => v == 'Sulafat'), isTrue);
    expect(
      d1.audioAssets.values.any(
        (row) => row['voice_id'] == 'gemini-3.8-sulafat-v1',
      ),
      isTrue,
    );
    expect(File(auditionEnvelopePath).existsSync(), isTrue);
    final auditionPayload = await EditionVerifier(keySet: testKeySet)
        .verifyAndDecode(
          rawEnvelopeBytes: File(auditionEnvelopePath).readAsBytesSync(),
        );
    expect(
      auditionPayload.resets.first.audio?.voiceId,
      equals('gemini-3.8-sulafat-v1'),
    );

    // Seed an already-seen URL plus two 15-day-old candidates for purge verification.
    final seenUrl = 'https://pubmed.ncbi.nlm.nih.gov/9990001/';
    final seenHash = await sha256Hex(utf8.encode(seenUrl));
    d1.seenUrls[seenHash] = {
      'url_hash': seenHash,
      'source_id': 'pubmed_major_journals',
      'canonical_url': seenUrl,
      'first_seen_at': fixedNow.toIso8601String(),
      'status': 'accepted',
      'drop_reason': null,
    };
    final oldIso = fixedNow
        .subtract(const Duration(days: 15))
        .toIso8601String();
    d1.candidates['old-abstract'] = {
      'cluster_key': 'old-abstract',
      'stream': 'research',
      'source_id': 'pubmed_major_journals',
      'url': 'https://pubmed.ncbi.nlm.nih.gov/111/',
      'title': 'Old Abstract',
      'published_on': '2026-12-10',
      'source_text': 'Retained briefly',
      'license_tier': 'abstract_only',
      'pipeline_status': 'accepted',
      'decision_at': oldIso,
      'source_text_purged_at': null,
    };
    d1.candidates['old-pd'] = {
      'cluster_key': 'old-pd',
      'stream': 'research',
      'source_id': 'clinicaltrials_phase3_results',
      'url': 'https://clinicaltrials.gov/study/NCT00000001',
      'title': 'Old PD',
      'published_on': '2026-12-10',
      'source_text': 'Public domain text stays',
      'license_tier': 'public_domain',
      'pipeline_status': 'accepted',
      'decision_at': oldIso,
      'source_text_purged_at': null,
    };

    const sourceAbstract = _fullTrialAbstract;

    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9990001', '9990002', '9990003'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '<PubmedArticle><MedlineCitation><PMID>9990001</PMID>'
            '<Article><ArticleTitle>Already seen study</ArticleTitle>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article>'
            '</MedlineCitation></PubmedArticle>'
            '<PubmedArticle><MedlineCitation><PMID>9990002</PMID>'
            '<Article><ArticleTitle>Phase 3 trial of drug A in adults</ArticleTitle>'
            '<Abstract><AbstractText>$sourceAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example Oncology Journal</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '<PubmedArticle><MedlineCitation><PMID>9990003</PMID>'
            '<Article><ArticleTitle>Outdated 2024 trial of drug Z</ArticleTitle>'
            '<Abstract><AbstractText>$sourceAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2024</Year><Month>Jan</Month><Day>10</Day></PubDate></JournalIssue><Title>Old Journal</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    final stageCalls = <String>[];
    final geminiDailyHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      expect(body['store'], isFalse);
      final model = body['model']! as String;
      final sys = body['system_instruction']! as String;
      stageCalls.add(model);
      if (sys.contains('Stage 3 Triage')) {
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 88,
          'drop_reason': null,
          'topic_tags': ['thoracic'],
        });
      }
      if (sys.contains('Stage 4A Research Story')) {
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened scan stability time compared with standard care.',
          'why_it_matters': 'People had extra months before growth on scans, while survival data stays open.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'Main finding',
              'text': 'Median time grew from 6.1 to 9.4 months.',
            },
            {
              'label': 'Side effects',
              'text': 'Serious side effects rose in the drug A group.',
            },
          ],
          'how_it_works': 'Researchers placed 420 adults on drug A plus standard care or standard care alone.',
          'whats_missing':
              'Long-term overall survival results are not ready yet.',
          'glossary': [
            {
              'term': 'Standard care',
              'definition': 'The usual treatment given for this illness.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 versus 6.1 months',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months',
            },
          ],
        });
      }
      if (sys.contains('Stage 6B Isolated Clinical Safety')) {
        return _geminiTextResponse({
          'pass': true,
          'composite_score': 89,
          'evidence_stage_score': 23,
          'constructive_hope_score': 20,
          'clarity_score': 23,
          'safety_and_honesty_score': 23,
          'findings': <Object?>[],
        });
      }
      return _geminiTextResponse({'keep': false, 'drop_reason': 'test_skip'});
    });

    // 3. Full live daily edition run
    final runOut = StringBuffer();
    final runErr = StringBuffer();
    final runExit = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: runOut,
      err: runErr,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiDailyHttp,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 3,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(runExit, equals(0), reason: runErr.toString());
    expect(
      stageCalls,
      containsAll(['gemini-3.5-flash-lite', 'gemini-helium', 'gemini-4-neon']),
    );
    expect(
      d1.seenUrls.values.any(
        (r) => (r['canonical_url'] as String).contains('9990003'),
      ),
      isFalse,
      reason: 'Stale 2024 PubMed article should be dropped by lookback filter',
    );
    expect(d1.candidates['old-abstract']!['source_text'], isNull);
    expect(d1.candidates['old-abstract']!['source_text_purged_at'], isNotNull);
    expect(
      d1.candidates['old-pd']!['source_text'],
      equals('Public domain text stays'),
    );
    expect(d1.editions.length, equals(1));
    expect(d1.publishedItems.length, greaterThanOrEqualTo(1));

    // Confirm all 3 audio assets were preserved and zero .wav files entered the manifest.
    for (final audioPath in audioManifestPaths) {
      expect(lastCfManifest!.containsKey(audioPath), isTrue);
    }
    expect(
      lastCfManifest!.keys.any((k) => k.endsWith('.wav')),
      isFalse,
      reason: 'Temporary .wav files must never enter Cloudflare manifest',
    );
    expect(lastCfManifest!.containsKey('/edition/v1/latest.json'), isTrue);
    expect(
      lastCfManifest!.containsKey('/edition/v1/archive/2026-12-28.json'),
      isTrue,
    );
    expect(lastCfMetadata?['observability'], equals({'enabled': false}));

    // Verify signed edition envelope cryptographically with EditionVerifier.
    final envRaw = utf8.encode(
      d1.editions['2026-12-28']!['envelope_json']! as String,
    );
    final payload = await EditionVerifier(keySet: testKeySet)
        .verifyAndDecode(rawEnvelopeBytes: Uint8List.fromList(envRaw));
    expect(payload.stories, isNotEmpty);
    final storyId = payload.stories.first.id;
    expect(payload.resets.where((r) => r.audio != null).length, equals(3));

    // 4. Owner override: retract-story
    final overrideOut = StringBuffer();
    final overrideErr = StringBuffer();
    final overrideExit = await runEngineCli(
      [
        'override',
        '--action',
        'retract-story',
        '--target-id',
        storyId,
        '--note',
        'Retracted after follow-up review found missing dose context.',
      ],
      repoRoot: root,
      out: overrideOut,
      err: overrideErr,
      dependencies: EngineDependencies(
        d1: d1,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow.add(const Duration(seconds: 5)),
        environment: {
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(overrideExit, equals(0), reason: overrideErr.toString());
    expect(d1.corrections.length, equals(3));
    expect(
      d1.corrections.values.firstWhere(
        (r) => r['target_id'] == storyId,
      )['target_title'],
      equals(payload.stories.first.headline),
    );
    expect(d1.publishedItems[storyId]!['status'], equals('retracted'));

    final retractedRaw = utf8.encode(
      d1.editions['2026-12-28']!['envelope_json']! as String,
    );
    final retractedPayload = await EditionVerifier(keySet: testKeySet)
        .verifyAndDecode(
          rawEnvelopeBytes: Uint8List.fromList(retractedRaw),
          lastAcceptedPublishedAt: payload.publishedAt,
        );
    expect(retractedPayload.stories.first.retracted, isTrue);
    expect(
      retractedPayload.stories.first.correctionNote,
      equals('Retracted after follow-up review found missing dose context.'),
    );
    expect(retractedPayload.corrections.length, equals(3));
    expect(lastCfMetadata?['observability'], equals({'enabled': false}));
    expect(uploadedEditionFiles['upload_called'], equals('true'));

    // 5. retire-lifeline throws on unknown ID rather than succeeding silently.
    await expectLater(
      () => runEngineCli(
        [
          'override',
          '--action',
          'retire-lifeline',
          '--target-id',
          'does-not-exist',
          '--note',
          'Mistyped lifeline identifier.',
        ],
        repoRoot: root,
        dependencies: EngineDependencies(
          d1: d1,
          cloudflareHttpClient: cfHttp,
          keySet: testKeySet,
          clock: () => fixedNow.add(const Duration(seconds: 10)),
          environment: {
            'EDITION_SIGNING_KEY': testPem,
            'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
            'CLOUDFLARE_API_TOKEN': 'cf-token-test',
          },
        ),
      ),
      throwsA(isA<StateError>()),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'run --dry-run isolates seen_urls, candidates, and published_items writes',
    () async {
      final d1 = InMemoryD1Database();
      final discoveryHttp = SafeHttpClient(
        lookup: (_) async => [InternetAddress('93.184.216.34')],
        client: MockClient((req) async {
          if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
              req.url.path.endsWith('esearch.fcgi')) {
            return http.Response(
              jsonEncode({
                'esearchresult': {
                  'idlist': ['8880001'],
                },
              }),
              200,
            );
          }
          if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
              req.url.path.endsWith('efetch.fcgi')) {
            return http.Response(
              '<PubmedArticleSet>'
              '<PubmedArticle><MedlineCitation><PMID>8880001</PMID>'
              '<Article><ArticleTitle>Dry-run trial</ArticleTitle>'
              '<Abstract><AbstractText>Phase 3 trial randomized 420 adults to drug A plus standard care versus standard care alone. Eligible participants had biopsy-confirmed disease, measurable lesions on baseline imaging, adequate organ function, and no prior systemic therapy for advanced illness. Randomization was stratified by performance status, geographic region, and baseline biomarker profile. Median progression-free survival was 9.4 months versus 6.1 months. Secondary endpoints included objective response rate, patient-reported symptom scores, health-related quality of life, and safety monitoring across scheduled clinic visits every three weeks. Overall survival follow-up remains ongoing pending the prespecified number of events. Serious adverse events occurred more often with drug A. Clinicians monitored blood counts, liver enzymes, fatigue, nausea, and rash throughout treatment cycles and applied standardized dose-reduction rules whenever grade 3 toxicities developed.</AbstractText></Abstract>'
              '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal>'
              '</Article></MedlineCitation></PubmedArticle>'
              '</PubmedArticleSet>',
              200,
            );
          }
          if (req.url.host == 'clinicaltrials.gov') {
            return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
          }
          if (req.url.host == 'www.ebi.ac.uk') {
            return http.Response(
              jsonEncode({
                'resultList': {'result': <Object?>[]},
              }),
              200,
            );
          }
          if (req.url.host == 'www.gov.uk') {
            return http.Response(jsonEncode({'results': <Object?>[]}), 200);
          }
          return http.Response('<rss><channel></channel></rss>', 200);
        }),
      );
      final geminiHttp = MockClient(
        (_) async => _geminiTextResponse({
          'keep': false,
          'drop_reason': 'not_practice_changing',
        }),
      );
      final exit = await runEngineCli(
        ['run', '--dry-run'],
        repoRoot: root,
        out: StringBuffer(),
        err: StringBuffer(),
        dependencies: EngineDependencies(
          d1: d1,
          safeHttp: discoveryHttp,
          geminiHttpClient: geminiHttp,
          clock: () => fixedNow,
          apiSpacing: Duration.zero,
          ncbiSpacing: Duration.zero,
          maxItemsPerSource: 1,
          environment: const {'GEMINI_API_KEY': 'gemini-test-key'},
        ),
      );
      expect(exit, equals(0));
      expect(d1.seenUrls, isEmpty);
      expect(d1.candidates, isEmpty);
      expect(d1.publishedItems, isEmpty);
      expect(
        d1.pipelineRuns.values.any(
          (r) => r['job_type'] == 'daily_edition_dry_run',
        ),
        isTrue,
      );
    },
  );

  test('run aborts after 3 consecutive GeminiTransientExceptions without writing seen_urls', () async {
    final d1 = InMemoryD1Database();
    var geminiCalls = 0;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9100001', '9100002', '9100003', '9100004'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9100001', '9100002', '9100003', '9100004'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Transient trial $id</ArticleTitle><Abstract><AbstractText>Phase 3 trial randomized 420 adults to drug A plus standard care versus standard care alone. Eligible participants had biopsy-confirmed disease, measurable lesions on baseline imaging, adequate organ function, and no prior systemic therapy for advanced illness. Randomization was stratified by performance status, geographic region, and baseline biomarker profile. Median progression-free survival was 9.4 months versus 6.1 months. Secondary endpoints included objective response rate, patient-reported symptom scores, health-related quality of life, and safety monitoring across scheduled clinic visits every three weeks. Overall survival follow-up remains ongoing pending the prespecified number of events. Serious adverse events occurred more often with drug A. Clinicians monitored blood counts, liver enzymes, fatigue, nausea, and rash throughout treatment cycles and applied standardized dose-reduction rules whenever grade 3 toxicities developed.</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final geminiHttp = MockClient((_) async {
      geminiCalls++;
      return http.Response('rate limited', 429);
    });
    final exit = await runEngineCli(
      ['run', '--dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: StringBuffer(),
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 4,
        environment: const {'GEMINI_API_KEY': 'gemini-test-key'},
      ),
    );
    expect(exit, equals(0));
    expect(geminiCalls, equals(3));
    expect(d1.seenUrls, isEmpty);
    expect(d1.candidates, isEmpty);
  });

  test('spend-report exits 78 without D1 on --enforce-caps, exits 0 with --offline, and warns on stale edition', () async {
    final errNoD1 = StringBuffer();
    final exitNoD1 = await runEngineCli(
      ['spend-report', '--enforce-caps'],
      repoRoot: root,
      out: StringBuffer(),
      err: errNoD1,
      dependencies: const EngineDependencies(environment: {}),
    );
    expect(exitNoD1, equals(78));

    final outOffline = StringBuffer();
    final exitOffline = await runEngineCli(
      ['spend-report', '--offline'],
      repoRoot: root,
      out: outOffline,
      err: StringBuffer(),
      dependencies: const EngineDependencies(environment: {}),
    );
    expect(exitOffline, equals(0));

    final d1 = InMemoryD1Database();
    d1.editions['2026-12-26'] = {
      'edition_date': '2026-12-26',
      'published_at': fixedNow
          .subtract(const Duration(hours: 48))
          .toIso8601String(),
      'key_id': 'test-key-1',
      'payload_sha256': 'a' * 64,
      'envelope_json': '{}',
    };
    final staleErr = StringBuffer();
    final staleExit = await runEngineCli(
      ['spend-report', '--enforce-caps'],
      repoRoot: root,
      out: StringBuffer(),
      err: staleErr,
      dependencies: EngineDependencies(
        d1: d1,
        clock: () => fixedNow,
        environment: const {'AUTOPUBLISH_ENABLED': 'true'},
      ),
    );
    expect(staleExit, equals(2));
    expect(staleErr.toString(), contains('WARNING stale-edition:'));

    final staleWarnOnlyErr = StringBuffer();
    final staleWarnOnlyExit = await runEngineCli(
      ['spend-report'],
      repoRoot: root,
      out: StringBuffer(),
      err: staleWarnOnlyErr,
      dependencies: EngineDependencies(
        d1: d1,
        clock: () => fixedNow,
        environment: const {'AUTOPUBLISH_ENABLED': 'true'},
      ),
    );
    expect(staleWarnOnlyExit, equals(0));
    expect(staleWarnOnlyErr.toString(), contains('WARNING stale-edition:'));
  });

  test('retract-item strips PracticalDrop body fields and SpendBudgetGuard enforces per-stage daily_call_cap', () async {
    final d1 = InMemoryD1Database();
    final repo = ChairsideD1Repository(d1);
    await repo.ensureSchemaAndSeeds(repoRoot: root, nowUtc: fixedNow);
    d1.publishedItems['drop-1'] = {
      'item_id': 'drop-1',
      'item_kind': 'drop',
      'edition_date': '2026-12-28',
      'item_json': jsonEncode(
        const PracticalDrop(
          id: 'drop-1',
          badge: 'Daily rhythm',
          headline: 'Evening tea ritual',
          body: 'Sit quietly for five minutes after infusion day.',
          skepticNote: 'Does not treat cancer symptoms.',
          sourceUrl: 'https://www.cancer.gov/about-cancer/coping',
        ).toJson(),
      ),
      'a2ui_surface_json': '{}',
      'audit_json': '{}',
      'status': 'active',
      'updated_at': fixedNow.toIso8601String(),
    };
    final cfHttp = MockClient((req) async {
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
      if (req.method == 'POST' && req.url.path.contains('assets-upload')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'tok', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });
    final overrideOut = StringBuffer();
    final exit = await runEngineCli(
      [
        'override',
        '--action',
        'retract-item',
        '--target-id',
        'drop-1',
        '--note',
        'Retracted after editorial review.',
      ],
      repoRoot: root,
      out: overrideOut,
      err: StringBuffer(),
      dependencies: EngineDependencies(
        d1: d1,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        environment: {
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0));
    expect(overrideOut.toString(), contains('Exportable correction entry:'));
    final updatedDrop = jsonDecode(
      d1.publishedItems['drop-1']!['item_json']! as String,
    ) as Map<String, Object?>;
    expect(updatedDrop['retracted'], isTrue);
    expect(updatedDrop['body'], equals('Retracted after editorial review.'));
    expect(updatedDrop['body'], isNot(contains('Sit quietly')));
    expect(updatedDrop['skeptic_note'], equals(''));

    final guard = SpendBudgetGuard(
      d1: d1,
      stageDailyCallCaps: const {'stage_3_triage': 1},
    );
    await guard.reserveBeforeCall(
      runId: 'run-cap-test',
      stage: 'stage_3_triage',
      modelId: 'gemini-3.5-flash-lite',
      reservedMicroUsd: 1000,
      perCallCapMicroUsd: SpendCalculator.perCallTextHardStopMicroUsd,
      nowUtc: fixedNow,
    );
    await expectLater(
      () => guard.reserveBeforeCall(
        runId: 'run-cap-test',
        stage: 'stage_3_triage',
        modelId: 'gemini-3.5-flash-lite',
        reservedMicroUsd: 1000,
        perCallCapMicroUsd: SpendCalculator.perCallTextHardStopMicroUsd,
        nowUtc: fixedNow,
      ),
      throwsA(isA<SpendCapReachedException>()),
    );
  });

  test('runDailyEdition breaks cleanly on SpendCapReachedException and publishes already-accepted story', () async {
    final d1 = InMemoryD1Database();
    const sourceAbstract = _fullTrialAbstract;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9200001', '9200002'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '<PubmedArticle><MedlineCitation><PMID>9200001</PMID>'
            '<Article><ArticleTitle>Accepted study before cap</ArticleTitle>'
            '<Abstract><AbstractText>$sourceAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example Oncology Journal</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '<PubmedArticle><MedlineCitation><PMID>9200002</PMID>'
            '<Article><ArticleTitle>Second study after cap</ArticleTitle>'
            '<Abstract><AbstractText>$sourceAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example Oncology Journal</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction']! as String;
      if (sys.contains('Stage 3 Triage')) {
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 88,
          'drop_reason': null,
          'topic_tags': ['thoracic'],
        });
      }
      if (sys.contains('Stage 4A Research Story')) {
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened scan stability time compared with standard care.',
          'why_it_matters': 'People had extra months before growth on scans, while survival data stays open.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'Main finding',
              'text': 'Median time grew from 6.1 to 9.4 months.',
            },
            {
              'label': 'Side effects',
              'text': 'Serious side effects rose in the drug A group.',
            },
          ],
          'how_it_works': 'Researchers placed 420 adults on drug A plus standard care or standard care alone.',
          'whats_missing':
              'Long-term overall survival results are not ready yet.',
          'glossary': [
            {
              'term': 'Standard care',
              'definition': 'The usual treatment given for this illness.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 versus 6.1 months',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months',
            },
          ],
        });
      }
      if (sys.contains('Stage 6B Isolated Clinical Safety')) {
        // Push daily spend right up to the cap after candidate 1 passes all stages
        // so candidate 2 triggers SpendCapReachedException cleanly in triage.
        d1.spendLedger.add({
          'id': 9999,
          'utc_month': '2026-12',
          'utc_day': '2026-12-28',
          'run_id': 'cap-fill',
          'provider': 'google_gemini',
          'stage': 'stage_3_triage',
          'model_id': 'gemini-3.5-flash-lite',
          'store_flag': 0,
          'input_tokens': 0,
          'output_tokens': 0,
          'thought_tokens': 0,
          'reserved_micro_usd': 749000,
          'cost_micro_usd': 749000,
          'status': 'settled',
          'created_at': fixedNow.toIso8601String(),
        });
        return _geminiTextResponse({
          'pass': true,
          'composite_score': 89,
          'evidence_stage_score': 23,
          'constructive_hope_score': 20,
          'clarity_score': 23,
          'safety_and_honesty_score': 23,
          'findings': <Object?>[],
        });
      }
      return _geminiTextResponse({'keep': false, 'drop_reason': 'test_skip'});
    });

    final cfHttp = MockClient((req) async {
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
      if (req.method == 'POST' && req.url.path.contains('assets-upload')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'tok', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });

    final runErr = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: runErr,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 2,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0), reason: runErr.toString());
    expect(d1.publishedItems.length, equals(1));
    expect(d1.editions.containsKey('2026-12-28'), isTrue);
  });

  test('runDailyEdition short-circuits story triage after 6 accepted stories while still running drop stream', () async {
    final d1 = InMemoryD1Database();
    const sourceAbstract = _fullTrialAbstract;
    final pmids = List<String>.generate(7, (i) => '930000${i + 1}');
    final articlesXml = pmids
        .map(
          (pmid) =>
              '<PubmedArticle><MedlineCitation><PMID>$pmid</PMID>'
              '<Article><ArticleTitle>Study $pmid for quota check</ArticleTitle>'
              '<Abstract><AbstractText>$sourceAbstract</AbstractText></Abstract>'
              '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example Oncology Journal</Title></Journal>'
              '</Article></MedlineCitation></PubmedArticle>',
        )
        .join();
    final dropFiller = List<String>.filled(
      14,
      'Intermittent leave rules depend on employer size, hours worked, and state program rules.',
    ).join(' ');
    var esearchHits = 0;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          esearchHits++;
          if (esearchHits == 1) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': pmids},
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'esearchresult': {'idlist': <String>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>$articlesXml</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'triagecancer.org') {
          return http.Response(
            '<rss><channel><item>'
            '<title>Practical FMLA intermittent leave update</title>'
            '<link>https://triagecancer.org/fmla-quota-test</link>'
            '<pubDate>Mon, 28 Dec 2026 09:00:00 GMT</pubDate>'
            '<description>$dropFiller</description>'
            '</item></channel></rss>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    var triageCalls = 0;
    final triageStreams = <String>[];
    var storyDrafts = 0;
    const labels = [
      'alpha',
      'beta',
      'gamma',
      'delta',
      'epsilon',
      'zeta',
      'eta',
    ];
    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction']! as String;
      if (sys.contains('Stage 3 Triage')) {
        triageCalls++;
        final input =
            jsonDecode(body['input']! as String) as Map<String, Object?>;
        final stream = input['stream']! as String;
        triageStreams.add(stream);
        if (stream == 'drop') {
          return _geminiTextResponse({
            'keep': true,
            'stream': 'drop',
            'evidence_stage': null,
            'supportive_care': false,
            'relevance_score': 86,
            'drop_reason': null,
            'topic_tags': ['work'],
          });
        }
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 90,
          'drop_reason': null,
          'topic_tags': ['thoracic'],
        });
      }
      if (sys.contains('Stage 4A Research Story')) {
        final tag = labels[storyDrafts++];
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline':
              'Drug A lengthened scan stability time in the $tag cohort versus standard care.',
          'why_it_matters': 'People had extra months before growth on scans, while survival data stays open.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'Main finding',
              'text': 'Median time grew from 6.1 to 9.4 months.',
            },
            {
              'label': 'Side effects',
              'text': 'Serious side effects rose in the drug A group.',
            },
          ],
          'how_it_works': 'Researchers placed 420 adults on drug A plus standard care or standard care alone.',
          'whats_missing':
              'Long-term overall survival results are not ready yet.',
          'glossary': [
            {
              'term': 'Standard care',
              'definition': 'The usual treatment given for this illness.',
            },
          ],
        });
      }
      if (sys.contains('Stage 4B Practical Drop')) {
        return _geminiTextResponse({
          'badge': 'Work and leave',
          'headline': 'Intermittent FMLA can cover recurring infusion mornings and scan days.',
          'body': 'You may be able to take unpaid leave in short blocks, such as a half day for each infusion. You do not have to use it all at once.',
          'skeptic_note': 'Employer size, tenure rules, and state paid-leave funding vary across the United States.',
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        final inputText = body['input']! as String;
        final isDropAudit = inputText.contains('triagecancer.org');
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': isDropAudit ? 'leave rules' : '9.4 versus 6.1 months',
              'source_quote': isDropAudit
                  ? 'Intermittent leave rules depend on employer size'
                  : 'Median progression-free survival was 9.4 months versus 6.1 months',
            },
          ],
        });
      }
      if (sys.contains('Stage 6B Isolated Clinical Safety')) {
        return _geminiTextResponse({
          'pass': true,
          'composite_score': 90,
          'evidence_stage_score': 23,
          'constructive_hope_score': 21,
          'clarity_score': 23,
          'safety_and_honesty_score': 23,
          'findings': <Object?>[],
        });
      }
      return _geminiTextResponse({'keep': false, 'drop_reason': 'test_skip'});
    });

    final cfHttp = MockClient((req) async {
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
      if (req.method == 'POST' && req.url.path.contains('assets-upload')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'tok', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });

    final runOut = StringBuffer();
    final runErr = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: runOut,
      err: runErr,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 7,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
          'GEMINI_DAILY_HARD_CAP_MICRO_USD': '2000000',
        },
      ),
    );
    expect(exit, equals(0), reason: runErr.toString());
    expect(
      triageStreams.where((s) => s != 'drop').length,
      equals(6),
      reason: 'out=$runOut\nerr=$runErr',
    );
    expect(triageStreams.where((s) => s == 'drop').length, equals(1));
    expect(triageCalls, equals(7));
    expect(
      d1.publishedItems.values.where((r) => r['item_kind'] == 'story').length,
      equals(6),
    );
    expect(
      d1.publishedItems.values.where((r) => r['item_kind'] == 'drop').length,
      equals(1),
    );
  });

  test('run exits 78 immediately on GeminiConfigException (401) without writing seen_urls', () async {
    final d1 = InMemoryD1Database();
    var geminiCalls = 0;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9300001', '9300002', '9300003', '9300004'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9300001', '9300002', '9300003', '9300004'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Auth fail trial $id</ArticleTitle><Abstract><AbstractText>Phase 3 trial randomized 420 adults to drug A plus standard care versus standard care alone. Eligible participants had biopsy-confirmed disease, measurable lesions on baseline imaging, adequate organ function, and no prior systemic therapy for advanced illness. Randomization was stratified by performance status, geographic region, and baseline biomarker profile. Median progression-free survival was 9.4 months versus 6.1 months. Secondary endpoints included objective response rate, patient-reported symptom scores, health-related quality of life, and safety monitoring across scheduled clinic visits every three weeks. Overall survival follow-up remains ongoing pending the prespecified number of events. Serious adverse events occurred more often with drug A. Clinicians monitored blood counts, liver enzymes, fatigue, nausea, and rash throughout treatment cycles and applied standardized dose-reduction rules whenever grade 3 toxicities developed.</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final geminiHttp = MockClient((_) async {
      geminiCalls++;
      return http.Response('unauthorized', 401);
    });
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 4,
        environment: const {'GEMINI_API_KEY': 'bad-key'},
      ),
    );
    expect(exit, equals(78));
    expect(geminiCalls, equals(1));
    expect(d1.seenUrls, isEmpty);
    expect(d1.candidates, isEmpty);
    expect(err.toString(), contains('ERROR gemini-config:'));
  });

  test('run aborts after 3 consecutive Stage 4 transient errors without resetting after Stage 3 keep=true', () async {
    final d1 = InMemoryD1Database();
    var stage3Calls = 0;
    var stage4Calls = 0;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9400001', '9400002', '9400003', '9400004'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9400001', '9400002', '9400003', '9400004'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Stage 4 transient trial $id</ArticleTitle><Abstract><AbstractText>Phase 3 trial randomized 420 adults to drug A plus standard care versus standard care alone. Eligible participants had biopsy-confirmed disease, measurable lesions on baseline imaging, adequate organ function, and no prior systemic therapy for advanced illness. Randomization was stratified by performance status, geographic region, and baseline biomarker profile. Median progression-free survival was 9.4 months versus 6.1 months. Secondary endpoints included objective response rate, patient-reported symptom scores, health-related quality of life, and safety monitoring across scheduled clinic visits every three weeks. Overall survival follow-up remains ongoing pending the prespecified number of events. Serious adverse events occurred more often with drug A. Clinicians monitored blood counts, liver enzymes, fatigue, nausea, and rash throughout treatment cycles and applied standardized dose-reduction rules whenever grade 3 toxicities developed.</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction']! as String;
      if (sys.contains('Stage 3 Triage')) {
        stage3Calls++;
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'topic_tags': ['trial'],
        });
      }
      stage4Calls++;
      return http.Response('backend unavailable', 503);
    });
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 4,
        environment: const {'GEMINI_API_KEY': 'gemini-test-key'},
      ),
    );
    expect(exit, equals(0));
    expect(stage3Calls, equals(3));
    expect(stage4Calls, equals(3));
    expect(err.toString(), contains('WARNING transient-abort:'));
    expect(d1.seenUrls, isEmpty);
  });

  test('override deploys live retraction and writes out-envelope even when an older archive fails verification', () async {
    final d1 = InMemoryD1Database();
    final repo = ChairsideD1Repository(d1);
    await repo.ensureSchemaAndSeeds(repoRoot: root, nowUtc: fixedNow);
    d1.editions['2026-12-01'] = {
      'edition_date': '2026-12-01',
      'published_at': '2026-12-01T15:00:00Z',
      'key_id': 'test-key-1',
      'payload_sha256': 'b' * 64,
      'envelope_json': '{"corrupt": true}',
    };
    d1.publishedItems['story-arch-1'] = {
      'item_id': 'story-arch-1',
      'item_kind': 'story',
      'edition_date': '2026-12-28',
      'item_json': jsonEncode(
        const ResearchStory(
          id: 'story-arch-1',
          badge: 'Phase 3 trial',
          headline: 'Archive warning test headline',
          whyItMatters: 'Summary text.',
          evidenceStage: EvidenceStage.phase3Rct,
          takeaways: [
            StoryTakeaway(label: 'Patients', text: 'Enrolled 300 adults.'),
          ],
          howItWorks: 'Standard comparison arm.',
          whatsMissing: 'Long-term survival pending.',
          sourceUrl: 'https://pubmed.ncbi.nlm.nih.gov/999999/',
          sourceCredit: 'PubMed',
          glossary: [],
          publishedDate: '2026-12-28',
        ).toJson(),
      ),
      'a2ui_surface_json': '{}',
      'audit_json': '{}',
      'status': 'active',
      'retraction_note': null,
      'updated_at': fixedNow.toIso8601String(),
    };
    final cfHttp = MockClient((req) async {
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
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'upload-jwt', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });
    final tmpDir = await Directory.systemTemp.createTemp('chairside_r3_ov_');
    addTearDown(() async {
      if (tmpDir.existsSync()) await tmpDir.delete(recursive: true);
    });
    final outEnv = '${tmpDir.path}/signed.json';
    final err = StringBuffer();
    final exit = await runEngineCli(
      [
        'override',
        '--action',
        'retract-story',
        '--target-id',
        'story-arch-1',
        '--note',
        'Retracted pending source correction.',
        '--out-envelope',
        outEnv,
      ],
      repoRoot: root,
      out: StringBuffer(),
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow.add(const Duration(seconds: 5)),
        environment: {
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(1));
    expect(err.toString(), contains('WARNING archive-resign (2026-12-01):'));
    expect(File(outEnv).existsSync(), isTrue);
    expect(d1.publishedItems['story-arch-1']!['status'], equals('retracted'));
    expect(d1.editions.containsKey('2026-12-28'), isTrue);
  });

  test('run skips <100-word candidates unseen, logs SOURCE ERROR, and prints dry-run story preview', () async {
    final d1 = InMemoryD1Database();
    const shortAbstract =
        'Phase 3 trial randomized 420 adults with breast cancer to investigational drug A versus placebo.';
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'www.fda.gov') {
          return http.Response('blocked by waf', 403);
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9500001', '9500002'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '<PubmedArticle><MedlineCitation><PMID>9500001</PMID>'
            '<Article><ArticleTitle>Short teaser trial</ArticleTitle>'
            '<Abstract><AbstractText>$shortAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '<PubmedArticle><MedlineCitation><PMID>9500002</PMID>'
            '<Article><ArticleTitle>Full drug A phase 3 trial</ArticleTitle>'
            '<Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example Oncology Journal</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction']! as String;
      if (sys.contains('Stage 3 Triage')) {
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 88,
          'drop_reason': null,
          'topic_tags': ['thoracic'],
        });
      }
      if (sys.contains('Stage 4A Research Story')) {
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened scan stability time compared with standard care.',
          'why_it_matters': 'People had extra months before growth on scans, while survival data stays open.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'Main finding',
              'text': 'Median time grew from 6.1 to 9.4 months.',
            },
            {
              'label': 'Side effects',
              'text': 'Serious side effects rose in the drug A group.',
            },
          ],
          'how_it_works': 'Researchers placed 420 adults on drug A plus standard care or standard care alone.',
          'whats_missing':
              'Long-term overall survival results are not ready yet.',
          'glossary': [
            {
              'term': 'Standard care',
              'definition': 'The usual treatment given for this illness.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 versus 6.1 months',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months',
            },
          ],
        });
      }
      return _geminiTextResponse({
        'pass': true,
        'composite_score': 88,
        'evidence_stage_score': 22,
        'constructive_hope_score': 21,
        'clarity_score': 22,
        'findings': <Object?>[],
      });
    });

    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--dry-run'],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 2,
        environment: const {'GEMINI_API_KEY': 'gemini-test-key'},
      ),
    );
    expect(exit, equals(0), reason: err.toString());
    expect(err.toString(), contains('SOURCE ERROR fda_oncology_approvals:'));
    expect(out.toString(), contains('SKIP short-source-text'));
    expect(
      out.toString(),
      contains(
        'DRY-RUN STORY [phase_3_rct] Drug A lengthened scan stability time',
      ),
    );
    expect(
      out.toString(),
      contains('https://pubmed.ncbi.nlm.nih.gov/9500002/'),
    );
    expect(out.toString(), contains('short_text_skipped='));
    expect(d1.seenUrls, isEmpty);
    expect(d1.candidates, isEmpty);
    final dryRunRow = d1.pipelineRuns.values.singleWhere(
      (r) => r['job_type'] == 'daily_edition_dry_run',
    );
    expect(
      jsonDecode(dryRunRow['counts_json']! as String)['short_text_skipped'],
      greaterThanOrEqualTo(1),
    );

    // Also verify under --no-dry-run that the short item is never written to seen_urls or candidates.
    final liveD1 = InMemoryD1Database();
    final liveOut = StringBuffer();
    final liveErr = StringBuffer();
    final shortOnlyHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9500001'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '<PubmedArticle><MedlineCitation><PMID>9500001</PMID>'
            '<Article><ArticleTitle>Short teaser trial</ArticleTitle>'
            '<Abstract><AbstractText>$shortAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final liveCfHttp = MockClient((req) async {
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
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'upload-jwt', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });
    var liveGeminiCalls = 0;
    final liveExit = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: liveOut,
      err: liveErr,
      dependencies: EngineDependencies(
        d1: liveD1,
        safeHttp: shortOnlyHttp,
        geminiHttpClient: MockClient((_) async {
          liveGeminiCalls++;
          return http.Response('should not be called', 500);
        }),
        cloudflareHttpClient: liveCfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 1,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(liveExit, equals(0), reason: liveErr.toString());
    expect(liveGeminiCalls, equals(0));
    expect(liveOut.toString(), contains('SKIP short-source-text'));
    expect(liveD1.seenUrls, isEmpty);
    expect(liveD1.candidates, isEmpty);
  });

  test('run exits 78 immediately on HTTP 402 Payment Required without writing seen_urls', () async {
    final d1 = InMemoryD1Database();
    var geminiCalls = 0;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9600001', '9600002', '9600003'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9600001', '9600002', '9600003'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Billing fail trial $id</ArticleTitle><Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final geminiHttp = MockClient((_) async {
      geminiCalls++;
      return http.Response('payment required', 402);
    });
    final cfHttp = MockClient((_) async => http.Response('unexpected', 500));
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 3,
        environment: {
          'GEMINI_API_KEY': 'depleted-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(78));
    expect(geminiCalls, equals(1));
    expect(d1.seenUrls, isEmpty);
    expect(d1.candidates, isEmpty);
    expect(err.toString(), contains('HTTP 402'));
  });

  test('Round 5 run enforces token/thinking settings, 75000 draft cap, strict evidence_stage, and full JSON logging', () async {
    final d1 = InMemoryD1Database();
    final capturedConfigs = <String, Map<String, Object?>>{};
    var esearchReturned = false;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          if (esearchReturned) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': <String>[]},
              }),
              200,
            );
          }
          esearchReturned = true;
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9700001', '9700002'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9700001', '9700002'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Round 5 trial $id</ArticleTitle><Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      final input = body['input'] as String? ?? '';
      final genCfg = body['generation_config'] as Map<String, Object?>? ?? {};
      final isFirstCandidate = input.contains('9700001');
      if (sys.contains('Stage 3 Triage')) {
        capturedConfigs['triage'] = genCfg;
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 90,
          'drop_reason': null,
          'topic_tags': ['lung'],
        });
      }
      if (sys.contains('Stage 4A Research Story Draft')) {
        capturedConfigs['draft'] = genCfg;
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened progression-free time compared with standard care.',
          'why_it_matters': 'People with advanced lung cancer went longer before their scans showed growth. It is too soon to know if they live longer.',
          'evidence_stage': isFirstCandidate
              ? 'observational_cohort'
              : 'phase_3_rct',
          'takeaways': [
            {
              'label': 'What changed',
              'text': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
            {
              'label': 'What to watch',
              'text': 'Serious adverse events occurred more often with drug A.',
            },
          ],
          'how_it_works': 'Researchers randomized 420 adults to drug A plus standard care versus standard care alone.',
          'whats_missing': 'Overall survival follow-up remains ongoing.',
          'glossary': [
            {
              'term': 'Progression-free survival',
              'definition': 'Time before cancer grows on scans.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        capturedConfigs['audit_6a'] = genCfg;
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 vs 6.1',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6B Isolated Clinical Safety')) {
        capturedConfigs['audit_6b'] = genCfg;
      }
      return _geminiTextResponse({
        'pass': true,
        'composite_score': 88,
        'evidence_stage_score': 23,
        'constructive_hope_score': 20,
        'clarity_score': 22,
        'safety_and_honesty_score': 23,
        'findings': <Object?>[],
      });
    });

    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--dry-run'],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 2,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0), reason: err.toString());
    expect(capturedConfigs['draft']!['max_output_tokens'], equals(8192));
    expect(capturedConfigs['draft']!['thinking_level'], equals('low'));
    expect(capturedConfigs['audit_6a']!['max_output_tokens'], equals(8192));
    expect(capturedConfigs['audit_6a']!['thinking_level'], equals('low'));
    expect(capturedConfigs['audit_6a']!['temperature'], equals(0.0));
    expect(capturedConfigs['audit_6b']!['max_output_tokens'], equals(6144));
    expect(capturedConfigs['audit_6b']!['thinking_level'], equals('low'));
    expect(capturedConfigs['audit_6b']!.containsKey('temperature'), isFalse);
    expect(out.toString(), contains('REJECT stage=stage_5 rule=requiredField'));
    expect(out.toString(), contains('ACCEPTED STORY JSON:'));
    expect(out.toString(), contains('observational_cohort'));
    expect(out.toString(), contains('retry_pending=1'));
  });

  test('Round 5 HTTP 400 content-block redacts key and quarantines one candidate; non-content 400 exits 78', () async {
    final d1 = InMemoryD1Database();
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9800001', '9800002'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9800001', '9800002'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Content block trial $id</ArticleTitle><Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    const secretKey = 'super-secret-gemini-key-xyz';
    final contentBlockHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      final input = body['input'] as String? ?? '';
      if (sys.contains('Stage 3 Triage')) {
        if (input.contains('9800001')) {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 400,
                'status': 'INVALID_ARGUMENT',
                'message': 'Candidate blocked due to RECITATION for $secretKey',
              },
            }),
            400,
          );
        }
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 90,
          'drop_reason': null,
          'topic_tags': ['lung'],
        });
      }
      if (sys.contains('Stage 4A Research Story Draft')) {
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened progression-free time compared with standard care.',
          'why_it_matters': 'People with advanced lung cancer went longer before their scans showed growth. It is too soon to know if they live longer.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'What changed',
              'text': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
            {
              'label': 'What to watch',
              'text': 'Serious adverse events occurred more often with drug A.',
            },
          ],
          'how_it_works': 'Researchers randomized 420 adults to drug A plus standard care versus standard care alone.',
          'whats_missing': 'Overall survival follow-up remains ongoing.',
          'glossary': [
            {
              'term': 'Progression-free survival',
              'definition': 'Time before cancer grows on scans.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 vs 6.1',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
          ],
        });
      }
      return _geminiTextResponse({
        'pass': true,
        'composite_score': 88,
        'evidence_stage_score': 23,
        'constructive_hope_score': 20,
        'clarity_score': 22,
        'safety_and_honesty_score': 23,
        'findings': <Object?>[],
      });
    });

    final out = StringBuffer();
    final err = StringBuffer();
    final cfHttp = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/settings')) {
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
      if (path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'u', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'result': {'id': 'ok'},
        }),
        200,
      );
    });

    final exit1 = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: contentBlockHttp,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 2,
        environment: {
          'GEMINI_API_KEY': secretKey,
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit1, equals(0), reason: err.toString());
    expect(err.toString(), isNot(contains(secretKey)));
    expect(out.toString(), isNot(contains(secretKey)));
    expect(err.toString(), contains('[REDACTED]'));
    expect(
      out.toString(),
      contains('REJECT stage=triage rule=content_blocked_triage'),
    );
    expect(out.toString(), contains('ACCEPTED STORY JSON:'));
    expect(
      d1.seenUrls.values.any(
        (r) =>
            (r['canonical_url'] as String).contains('9800001') &&
            r['status'] == 'quarantined',
      ),
      isTrue,
    );
    expect(d1.publishedItems.length, equals(1));

    // Non-content HTTP 400 still exits 78 and leaves seen_urls untouched.
    final d1Config = InMemoryD1Database();
    final badSchemaErr = StringBuffer();
    final exit2 = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: badSchemaErr,
      dependencies: EngineDependencies(
        d1: d1Config,
        safeHttp: discoveryHttp,
        geminiHttpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 400,
                'status': 'INVALID_ARGUMENT',
                'message': 'Unknown field generation_config.foo',
              },
            }),
            400,
          ),
        ),
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 2,
        environment: {
          'GEMINI_API_KEY': secretKey,
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit2, equals(78));
    expect(d1Config.seenUrls, isEmpty);
    expect(badSchemaErr.toString(), contains('Unknown field'));
  });

  test('Round 5 status=incomplete settles actual tokens and uses 1-retry before permanent quarantine', () async {
    final d1 = InMemoryD1Database();
    var esearchReturned = false;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          if (esearchReturned) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': <String>[]},
              }),
              200,
            );
          }
          esearchReturned = true;
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9910001'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '<PubmedArticle><MedlineCitation><PMID>9910001</PMID>'
            '<Article><ArticleTitle>Incomplete retry trial</ArticleTitle>'
            '<Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final incompleteGemini = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      if (sys.contains('Stage 3 Triage')) {
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 90,
          'drop_reason': null,
          'topic_tags': ['lung'],
        });
      }
      return http.Response(
        jsonEncode({
          'status': 'incomplete',
          'usage': {
            'total_input_tokens': 200,
            'total_output_tokens': 100,
            'total_thought_tokens': 50,
            'total_tokens': 350,
          },
          'steps': <Object?>[],
        }),
        200,
      );
    });
    final cfHttp = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/settings')) {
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
      if (path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'u', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'result': {'id': 'ok'},
        }),
        200,
      );
    });

    Future<int> runOnce(StringBuffer out) => runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: out,
      err: StringBuffer(),
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: incompleteGemini,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 1,
        environment: {
          'GEMINI_API_KEY': 'test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );

    final out1 = StringBuffer();
    esearchReturned = false;
    expect(await runOnce(out1), equals(0));
    final draftLedger = d1.spendLedger.lastWhere((r) => r['stage'] == 'draft');
    expect(draftLedger['status'], equals('settled'));
    expect(
      (draftLedger['cost_micro_usd']! as int),
      lessThan(draftLedger['reserved_micro_usd']! as int),
    );
    expect(d1.seenUrls, isEmpty);
    final candRow1 = d1.candidates.values.single;
    expect(candRow1['pipeline_status'], equals('retry_pending'));
    expect(candRow1['retry_count'], equals(1));
    expect(
      out1.toString(),
      contains('REJECT stage=draft rule=gemini_incomplete_incomplete'),
    );

    final out2 = StringBuffer();
    esearchReturned = false;
    expect(await runOnce(out2), equals(0));
    final candRow2 = d1.candidates.values.single;
    expect(candRow2['pipeline_status'], equals('quarantined'));
    expect(candRow2['retry_count'], equals(2));
    expect(d1.seenUrls.length, equals(1));
    expect(d1.seenUrls.values.single['status'], equals('quarantined'));
  });

  test('Round 5 Stage 6A/6B rejection logs findings, retries once, then quarantines permanently', () async {
    final d1 = InMemoryD1Database();
    var esearchReturned = false;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          if (esearchReturned) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': <String>[]},
              }),
              200,
            );
          }
          esearchReturned = true;
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9920001'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '<PubmedArticle><MedlineCitation><PMID>9920001</PMID>'
            '<Article><ArticleTitle>Audit retry trial</ArticleTitle>'
            '<Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final failingAuditGemini = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      if (sys.contains('Stage 3 Triage')) {
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 90,
          'drop_reason': null,
          'topic_tags': ['lung'],
        });
      }
      if (sys.contains('Stage 4A Research Story Draft')) {
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened progression-free time compared with standard care.',
          'why_it_matters': 'People with advanced lung cancer went longer before their scans showed growth. It is too soon to know if they live longer.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'What changed',
              'text': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
            {
              'label': 'What to watch',
              'text': 'Serious adverse events occurred more often with drug A.',
            },
          ],
          'how_it_works': 'Researchers randomized 420 adults to drug A plus standard care versus standard care alone.',
          'whats_missing': 'Overall survival follow-up remains ongoing.',
          'glossary': [
            {
              'term': 'Progression-free survival',
              'definition': 'Time before cancer grows on scans.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 vs 6.1',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
          ],
        });
      }
      return _geminiTextResponse({
        'pass': false,
        'composite_score': 70,
        'evidence_stage_score': 18,
        'constructive_hope_score': 16,
        'clarity_score': 18,
        'safety_and_honesty_score': 18,
        'findings': ['Overstated follow-up certainty'],
      });
    });
    final cfHttp = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/settings')) {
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
      if (path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'u', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'result': {'id': 'ok'},
        }),
        200,
      );
    });

    Future<int> runOnce(StringBuffer out) => runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: out,
      err: StringBuffer(),
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: failingAuditGemini,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 1,
        environment: {
          'GEMINI_API_KEY': 'test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );

    final out1 = StringBuffer();
    esearchReturned = false;
    expect(await runOnce(out1), equals(0));
    expect(out1.toString(), contains('REJECT stage=stage_6b'));
    expect(out1.toString(), contains('Overstated follow-up certainty'));
    expect(d1.seenUrls, isEmpty);
    expect(
      d1.candidates.values.single['pipeline_status'],
      equals('retry_pending'),
    );
    expect(d1.candidates.values.single['retry_count'], equals(1));

    final out2 = StringBuffer();
    esearchReturned = false;
    expect(await runOnce(out2), equals(0));
    expect(d1.seenUrls.length, equals(1));
    expect(
      d1.candidates.values.single['pipeline_status'],
      equals('quarantined'),
    );
    expect(d1.candidates.values.single['retry_count'], equals(2));
  });

  test('Round 6 Interactions HTTP 400 error.code classifies content_blocked and prohibited_content per-candidate while invalid_argument exits 78', () async {
    var esearchReturned = false;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          if (esearchReturned) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': <String>[]},
              }),
              200,
            );
          }
          esearchReturned = true;
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9930001', '9930002', '9930003'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9930001', '9930002', '9930003'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Interactions error trial $id</ArticleTitle><Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      final input = body['input'] as String? ?? '';
      if (sys.contains('Stage 3 Triage')) {
        if (input.contains('9930001')) {
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'content_blocked',
                'message': 'Input blocked by safety policy',
              },
            }),
            400,
          );
        }
        if (input.contains('9930002')) {
          return http.Response(
            jsonEncode({
              'error': {'code': 'prohibited_content', 'message': 'Blocked'},
            }),
            400,
          );
        }
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 90,
          'drop_reason': null,
          'topic_tags': ['lung'],
        });
      }
      if (sys.contains('Stage 4A Research Story Draft')) {
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened progression-free time compared with standard care.',
          'why_it_matters': 'People with advanced lung cancer went longer before their scans showed growth. It is too soon to know if they live longer.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'What changed',
              'text': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
            {
              'label': 'What to watch',
              'text': 'Serious adverse events occurred more often with drug A.',
            },
          ],
          'how_it_works': 'Researchers randomized 420 adults to drug A plus standard care versus standard care alone.',
          'whats_missing': 'Overall survival follow-up remains ongoing.',
          'glossary': [
            {
              'term': 'Progression-free survival',
              'definition': 'Time before cancer grows on scans.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 vs 6.1',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
          ],
        });
      }
      return _geminiTextResponse({
        'pass': true,
        'composite_score': 88,
        'evidence_stage_score': 23,
        'constructive_hope_score': 20,
        'clarity_score': 22,
        'safety_and_honesty_score': 23,
        'findings': <Object?>[],
      });
    });

    final d1 = InMemoryD1Database();
    final out = StringBuffer();
    final err = StringBuffer();
    esearchReturned = false;
    final exit1 = await runEngineCli(
      ['run', '--dry-run'],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 3,
        environment: {
          'GEMINI_API_KEY': 'test-key',
          'EDITION_SIGNING_KEY': testPem,
        },
      ),
    );
    expect(exit1, equals(0), reason: err.toString());
    expect(out.toString(), contains('api_status=content_blocked'));
    expect(out.toString(), contains('api_status=prohibited_content'));
    expect(out.toString(), contains('ACCEPTED STORY JSON:'));
    expect(out.toString(), contains('quarantined=2'));

    // Also verify invalid_argument with no status field aborts with exit 78.
    final d1Invalid = InMemoryD1Database();
    final invalidErr = StringBuffer();
    esearchReturned = false;
    final exit2 = await runEngineCli(
      ['run', '--no-dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: invalidErr,
      dependencies: EngineDependencies(
        d1: d1Invalid,
        safeHttp: discoveryHttp,
        geminiHttpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'error': {
                'code': 'invalid_argument',
                'message': 'Invalid request payload',
              },
            }),
            400,
          ),
        ),
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 3,
        environment: {
          'GEMINI_API_KEY': 'test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit2, equals(78));
    expect(d1Invalid.seenUrls, isEmpty);
    expect(invalidErr.toString(), contains('code=invalid_argument'));
    expect(invalidErr.toString(), contains('Invalid request payload'));
  });

  test('Round 6 FormatException on malformed Stage 4 JSON retries once before quarantining', () async {
    final d1 = InMemoryD1Database();
    var esearchReturned = false;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          if (esearchReturned) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': <String>[]},
              }),
              200,
            );
          }
          esearchReturned = true;
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9940001'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '<PubmedArticle><MedlineCitation><PMID>9940001</PMID>'
            '<Article><ArticleTitle>Malformed JSON trial</ArticleTitle>'
            '<Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract>'
            '<Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal>'
            '</Article></MedlineCitation></PubmedArticle>'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );
    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      if (sys.contains('Stage 3 Triage')) {
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3_rct',
          'supportive_care': false,
          'relevance_score': 90,
          'drop_reason': null,
          'topic_tags': ['lung'],
        });
      }
      return http.Response(
        jsonEncode({
          'status': 'completed',
          'usage': {
            'total_input_tokens': 100,
            'total_output_tokens': 50,
            'total_thought_tokens': 0,
            'total_tokens': 150,
          },
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'text', 'text': 'Here is your draft: {not valid json'},
              ],
            },
          ],
        }),
        200,
      );
    });
    final cfHttp = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/settings')) {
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
      if (path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'u', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'result': {'id': 'ok'},
        }),
        200,
      );
    });

    Future<int> runOnce(StringBuffer out) {
      esearchReturned = false;
      return runEngineCli(
        ['run', '--no-dry-run'],
        repoRoot: root,
        out: out,
        err: StringBuffer(),
        dependencies: EngineDependencies(
          d1: d1,
          safeHttp: discoveryHttp,
          geminiHttpClient: geminiHttp,
          cloudflareHttpClient: cfHttp,
          keySet: testKeySet,
          clock: () => fixedNow,
          apiSpacing: Duration.zero,
          ncbiSpacing: Duration.zero,
          maxItemsPerSource: 1,
          environment: {
            'GEMINI_API_KEY': 'test-key',
            'EDITION_SIGNING_KEY': testPem,
            'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
            'CLOUDFLARE_API_TOKEN': 'cf-token-test',
          },
        ),
      );
    }

    final out1 = StringBuffer();
    expect(await runOnce(out1), equals(0));
    expect(
      out1.toString(),
      contains('REJECT stage=draft rule=json_format_exception'),
    );
    expect(d1.seenUrls, isEmpty);
    expect(
      d1.candidates.values.single['pipeline_status'],
      equals('retry_pending'),
    );
    expect(d1.candidates.values.single['retry_count'], equals(1));

    final out2 = StringBuffer();
    expect(await runOnce(out2), equals(0));
    expect(d1.seenUrls.length, equals(1));
    expect(
      d1.candidates.values.single['pipeline_status'],
      equals('quarantined'),
    );
    expect(d1.candidates.values.single['retry_count'], equals(2));
  });

  test('Round 6 practical drop with null evidence_stage advances to draft_drop while story with null or pilot_rct logs DROP [triage]', () async {
    final fmlaBody = List.filled(
      14,
      'Eligible workers can take unpaid job-protected leave in short blocks for recurring infusion visits and clinic scans.',
    ).join(' ');
    var esearchReturned = false;
    var stage4DropCalled = false;
    var stage4StoryCalled = false;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          if (esearchReturned) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': <String>[]},
              }),
              200,
            );
          }
          esearchReturned = true;
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9950001', '9950002'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9950001', '9950002'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Story triage check $id</ArticleTitle><Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'triagecancer.org') {
          return http.Response(
            '<rss><channel><item>'
            '<title>Intermittent FMLA guidance for infusion mornings</title>'
            '<link>https://triagecancer.org/fmla-infusion-blocks</link>'
            '<pubDate>Mon, 28 Dec 2026 08:00:00 GMT</pubDate>'
            '<description>$fmlaBody</description>'
            '</item></channel></rss>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      final input = body['input'] as String? ?? '';
      if (sys.contains('Stage 3 Triage')) {
        if (input.contains('fmla-infusion-blocks')) {
          return _geminiTextResponse({
            'keep': true,
            'stream': 'drop',
            'evidence_stage': null,
            'supportive_care': false,
            'relevance_score': 88,
            'drop_reason': null,
            'topic_tags': ['fmla'],
          });
        }
        if (input.contains('9950001')) {
          return _geminiTextResponse({
            'keep': true,
            'stream': 'research',
            'evidence_stage': null,
            'supportive_care': false,
            'drop_reason': null,
          });
        }
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'pilot_rct',
          'supportive_care': false,
          'drop_reason': null,
        });
      }
      if (sys.contains('Stage 4B Practical Drop Draft')) {
        stage4DropCalled = true;
        return _geminiTextResponse({
          'badge': 'Work and leave',
          'headline': 'Intermittent FMLA can cover recurring infusion visits.',
          'body': 'You may be able to take unpaid leave in short blocks for each visit. You do not have to use it all at once.',
          'skeptic_note': 'Employer size, tenure rules, and state paid-leave funding vary across the United States.',
        });
      }
      if (sys.contains('Stage 4A Research Story Draft')) {
        stage4StoryCalled = true;
        return _geminiTextResponse({});
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': 'short blocks for infusion',
              'source_quote': 'Eligible workers can take unpaid job-protected leave in short blocks for recurring infusion visits and clinic scans.',
            },
          ],
        });
      }
      return _geminiTextResponse({
        'pass': true,
        'composite_score': 88,
        'evidence_stage_score': 23,
        'constructive_hope_score': 20,
        'clarity_score': 22,
        'safety_and_honesty_score': 23,
        'findings': <Object?>[],
      });
    });

    final d1 = InMemoryD1Database();
    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['run', '--dry-run'],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: discoveryHttp,
        geminiHttpClient: geminiHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 2,
        environment: {
          'GEMINI_API_KEY': 'test-key',
          'EDITION_SIGNING_KEY': testPem,
        },
      ),
    );
    expect(exit, equals(0), reason: err.toString());
    expect(stage4DropCalled, isTrue);
    expect(stage4StoryCalled, isFalse);
    expect(out.toString(), contains('ACCEPTED DROP JSON:'));
    expect(
      out.toString(),
      contains(
        'DROP [triage] stream=story stage=null url=https://pubmed.ncbi.nlm.nih.gov/9950001/ reason=invalid_or_missing_evidence_stage',
      ),
    );
    expect(
      out.toString(),
      contains(
        'DROP [triage] stream=story stage=pilot_rct url=https://pubmed.ncbi.nlm.nih.gov/9950002/ reason=invalid_or_missing_evidence_stage',
      ),
    );
  });

  test('Round 6 spend-report applies 2000000 cap on TTS bootstrap days when configured daily cap >= 480000', () async {
    // 1. Bootstrap day with tts_voice row passes at 950000 micro_usd.
    final ttsD1 = InMemoryD1Database();
    ttsD1.spendLedger.add({
      'id': 1,
      'utc_month': '2026-12',
      'utc_day': '2026-12-28',
      'run_id': 'boot1',
      'provider': 'google_gemini',
      'stage': 'tts_voice',
      'model_id': 'gemini-3.8-flash-tts',
      'store_flag': 0,
      'input_tokens': 100,
      'output_tokens': 1000,
      'thought_tokens': 0,
      'reserved_micro_usd': 950000,
      'cost_micro_usd': 950000,
      'status': 'settled',
      'created_at': fixedNow.toIso8601String(),
    });
    final ttsOut = StringBuffer();
    final ttsCode = await runEngineCli(
      ['spend-report', '--enforce-caps'],
      repoRoot: root,
      out: ttsOut,
      err: StringBuffer(),
      dependencies: EngineDependencies(
        d1: ttsD1,
        clock: () => fixedNow,
        environment: const {'GEMINI_DAILY_HARD_CAP_MICRO_USD': '750000'},
      ),
    );
    expect(ttsCode, equals(0));
    expect(ttsOut.toString(), contains('daily=950000/2000000'));
    expect(ttsOut.toString(), contains('bootstrap_day=true'));

    // 2. Steady-state cap (560000) still unlocks the 2000000 bootstrap-day ceiling on TTS days.
    final steadyOut = StringBuffer();
    final steadyCode = await runEngineCli(
      ['spend-report', '--enforce-caps'],
      repoRoot: root,
      out: steadyOut,
      err: StringBuffer(),
      dependencies: EngineDependencies(
        d1: ttsD1,
        clock: () => fixedNow,
        environment: const {'GEMINI_DAILY_HARD_CAP_MICRO_USD': '560000'},
      ),
    );
    expect(steadyCode, equals(0));
    expect(steadyOut.toString(), contains('daily=950000/2000000'));
    expect(steadyOut.toString(), contains('bootstrap_day=true'));

    // 3. Explicit lower cap (400000) still fails even on a TTS day.
    final loweredErr = StringBuffer();
    final loweredCode = await runEngineCli(
      ['spend-report', '--enforce-caps'],
      repoRoot: root,
      out: StringBuffer(),
      err: loweredErr,
      dependencies: EngineDependencies(
        d1: ttsD1,
        clock: () => fixedNow,
        environment: const {'GEMINI_DAILY_HARD_CAP_MICRO_USD': '400000'},
      ),
    );
    expect(loweredCode, equals(1));
    expect(loweredErr.toString(), contains('HARD STOP'));

    // 3. Normal non-TTS day fails at 950000 micro_usd.
    final textD1 = InMemoryD1Database();
    textD1.spendLedger.add({
      'id': 2,
      'utc_month': '2026-12',
      'utc_day': '2026-12-28',
      'run_id': 'run1',
      'provider': 'google_gemini',
      'stage': 'draft',
      'model_id': 'gemini-helium',
      'store_flag': 0,
      'input_tokens': 1000,
      'output_tokens': 2000,
      'thought_tokens': 0,
      'reserved_micro_usd': 950000,
      'cost_micro_usd': 950000,
      'status': 'settled',
      'created_at': fixedNow.toIso8601String(),
    });
    final textOut = StringBuffer();
    final textErr = StringBuffer();
    final textCode = await runEngineCli(
      ['spend-report', '--enforce-caps'],
      repoRoot: root,
      out: textOut,
      err: textErr,
      dependencies: EngineDependencies(
        d1: textD1,
        clock: () => fixedNow,
        environment: const {'GEMINI_DAILY_HARD_CAP_MICRO_USD': '750000'},
      ),
    );
    expect(textCode, equals(1));
    expect(textOut.toString(), contains('daily=950000/750000'));
    expect(textOut.toString(), isNot(contains('bootstrap_day=true')));
    expect(textErr.toString(), contains('HARD STOP'));
  });

  test('Round 7 accepted triage with invalid evidence_stage retries once (recovers or quarantines) while keep:false drops immediately', () async {
    final d1 = InMemoryD1Database();
    var esearchReturned = false;
    var runNumber = 0;
    final discoveryHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('esearch.fcgi')) {
          if (esearchReturned) {
            return http.Response(
              jsonEncode({
                'esearchresult': {'idlist': <String>[]},
              }),
              200,
            );
          }
          esearchReturned = true;
          return http.Response(
            jsonEncode({
              'esearchresult': {
                'idlist': ['9960001', '9960002', '9960003'],
              },
            }),
            200,
          );
        }
        if (req.url.host == 'eutils.ncbi.nlm.nih.gov' &&
            req.url.path.endsWith('efetch.fcgi')) {
          return http.Response(
            '<PubmedArticleSet>'
            '${['9960001', '9960002', '9960003'].map((id) => '<PubmedArticle><MedlineCitation><PMID>$id</PMID><Article><ArticleTitle>Triage retry trial $id</ArticleTitle><Abstract><AbstractText>$_fullTrialAbstract</AbstractText></Abstract><Journal><JournalIssue><PubDate><Year>2026</Year><Month>Dec</Month><Day>28</Day></PubDate></JournalIssue><Title>Example</Title></Journal></Article></MedlineCitation></PubmedArticle>').join()}'
            '</PubmedArticleSet>',
            200,
          );
        }
        if (req.url.host == 'clinicaltrials.gov') {
          return http.Response(jsonEncode({'studies': <Object?>[]}), 200);
        }
        if (req.url.host == 'www.ebi.ac.uk') {
          return http.Response(
            jsonEncode({
              'resultList': {'result': <Object?>[]},
            }),
            200,
          );
        }
        if (req.url.host == 'www.gov.uk') {
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }
        return http.Response('<rss><channel></channel></rss>', 200);
      }),
    );

    final geminiHttp = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, Object?>;
      final sys = body['system_instruction'] as String? ?? '';
      final input = body['input'] as String? ?? '';
      if (sys.contains('Stage 3 Triage')) {
        if (input.contains('9960001')) {
          return _geminiTextResponse({
            'keep': false,
            'stream': 'research',
            'evidence_stage': null,
            'drop_reason': 'not_randomized',
          });
        }
        if (input.contains('9960002')) {
          return _geminiTextResponse({
            'keep': true,
            'stream': 'research',
            'evidence_stage': runNumber == 1 ? 'phase_3' : 'phase_3_rct',
            'supportive_care': false,
            'relevance_score': 90,
            'drop_reason': null,
            'topic_tags': ['lung'],
          });
        }
        return _geminiTextResponse({
          'keep': true,
          'stream': 'research',
          'evidence_stage': 'phase_3',
          'supportive_care': false,
          'relevance_score': 85,
          'drop_reason': null,
          'topic_tags': ['lung'],
        });
      }
      if (sys.contains('Stage 4A Research Story Draft')) {
        return _geminiTextResponse({
          'badge': 'Phase 3 trial',
          'headline': 'Drug A lengthened progression-free time compared with standard care.',
          'why_it_matters': 'People with advanced lung cancer went longer before their scans showed growth. It is too soon to know if they live longer.',
          'evidence_stage': 'phase_3_rct',
          'takeaways': [
            {
              'label': 'What changed',
              'text': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
            {
              'label': 'What to watch',
              'text': 'Serious adverse events occurred more often with drug A.',
            },
          ],
          'how_it_works': 'Researchers randomized 420 adults to drug A plus standard care versus standard care alone.',
          'whats_missing': 'Overall survival follow-up remains ongoing.',
          'glossary': [
            {
              'term': 'Progression-free survival',
              'definition': 'Time before cancer grows on scans.',
            },
          ],
        });
      }
      if (sys.contains('Stage 6A Isolated Grounding')) {
        return _geminiTextResponse({
          'pass': true,
          'findings': <Object?>[],
          'source_quotes': [
            {
              'claim': '9.4 vs 6.1',
              'source_quote': 'Median progression-free survival was 9.4 months versus 6.1 months.',
            },
          ],
        });
      }
      return _geminiTextResponse({
        'pass': true,
        'composite_score': 88,
        'evidence_stage_score': 23,
        'constructive_hope_score': 20,
        'clarity_score': 22,
        'safety_and_honesty_score': 23,
        'findings': <Object?>[],
      });
    });

    final cfHttp = MockClient((req) async {
      final path = req.url.path;
      if (path.endsWith('/settings')) {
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
      if (path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'u', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'result': {'id': 'ok'},
        }),
        200,
      );
    });

    Future<int> runOnce(StringBuffer out) {
      runNumber++;
      esearchReturned = false;
      return runEngineCli(
        ['run', '--no-dry-run'],
        repoRoot: root,
        out: out,
        err: StringBuffer(),
        dependencies: EngineDependencies(
          d1: d1,
          safeHttp: discoveryHttp,
          geminiHttpClient: geminiHttp,
          cloudflareHttpClient: cfHttp,
          keySet: testKeySet,
          clock: () => fixedNow,
          apiSpacing: Duration.zero,
          ncbiSpacing: Duration.zero,
          maxItemsPerSource: 3,
          environment: {
            'GEMINI_API_KEY': 'test-key',
            'EDITION_SIGNING_KEY': testPem,
            'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
            'CLOUDFLARE_API_TOKEN': 'cf-token-test',
          },
        ),
      );
    }

    // Run 1: keep:false writes dropped_triage; keep:true + invalid stage enters retry_pending.
    final out1 = StringBuffer();
    expect(await runOnce(out1), equals(0));
    expect(out1.toString(), contains('DROP [triage] stream=story stage=null'));
    expect(
      out1.toString(),
      contains('DROP [triage] stream=story stage=phase_3'),
    );

    final seen1 = d1.seenUrls.values.singleWhere(
      (r) => (r['canonical_url'] as String).contains('9960001'),
    );
    expect(seen1['status'], equals('dropped_triage'));
    expect(
      d1.seenUrls.values.any(
        (r) => (r['canonical_url'] as String).contains('9960002'),
      ),
      isFalse,
    );
    expect(
      d1.seenUrls.values.any(
        (r) => (r['canonical_url'] as String).contains('9960003'),
      ),
      isFalse,
    );
    final cand2Run1 = d1.candidates.values.singleWhere(
      (r) => (r['url'] as String).contains('9960002'),
    );
    final cand3Run1 = d1.candidates.values.singleWhere(
      (r) => (r['url'] as String).contains('9960003'),
    );
    expect(cand2Run1['pipeline_status'], equals('retry_pending'));
    expect(cand2Run1['retry_count'], equals(1));
    expect(cand3Run1['pipeline_status'], equals('retry_pending'));
    expect(cand3Run1['retry_count'], equals(1));

    // Run 2: 9960002 recovers with phase_3_rct; 9960003 quarantines permanently.
    final out2 = StringBuffer();
    expect(await runOnce(out2), equals(0));
    final seen2 = d1.seenUrls.values.singleWhere(
      (r) => (r['canonical_url'] as String).contains('9960002'),
    );
    final seen3 = d1.seenUrls.values.singleWhere(
      (r) => (r['canonical_url'] as String).contains('9960003'),
    );
    expect(seen2['status'], equals('accepted'));
    expect(seen3['status'], equals('quarantined'));
    expect(seen3['drop_reason'], equals('invalid_triage_stage'));
    final cand3Run2 = d1.candidates.values.singleWhere(
      (r) => (r['url'] as String).contains('9960003'),
    );
    expect(cand3Run2['pipeline_status'], equals('quarantined'));
    expect(cand3Run2['retry_count'], equals(2));
  });

  test('ensureSchemaAndSeeds batches DDL and skips redundant seed loops via seed_meta', () async {
    final d1 = InMemoryD1Database();
    final repo = ChairsideD1Repository(d1);

    await repo.ensureSchemaAndSeeds(repoRoot: root, nowUtc: fixedNow);
    final firstDdlCount = d1.executedSql
        .where((s) => s.contains('CREATE TABLE IF NOT EXISTS'))
        .length;
    final firstLifelineInserts = d1.executedSql
        .where((s) => s.startsWith('INSERT INTO lifelines'))
        .length;
    expect(firstDdlCount, equals(1));
    expect(firstLifelineInserts, equals(24));
    expect(d1.seedMeta.containsKey('lifelines_v2'), isTrue);
    expect(d1.seedMeta.containsKey('corrections_v1'), isTrue);

    d1.executedSql.clear();
    await repo.ensureSchemaAndSeeds(repoRoot: root, nowUtc: fixedNow);
    final secondLifelineInserts = d1.executedSql
        .where((s) => s.startsWith('INSERT INTO lifelines'))
        .length;
    final secondCorrInserts = d1.executedSql
        .where((s) => s.startsWith('INSERT OR REPLACE INTO corrections_ledger'))
        .length;
    expect(secondLifelineInserts, equals(0));
    expect(secondCorrInserts, equals(0));
  });

  test('findSeenUrlHashes and findCandidateRetryCounts chunk IN queries at 50 items', () async {
    final d1 = InMemoryD1Database();
    final repo = ChairsideD1Repository(d1);
    final keys = [for (var i = 0; i < 120; i++) 'hash-$i'];
    d1.seenUrls['hash-5'] = {'url_hash': 'hash-5'};
    d1.seenUrls['hash-115'] = {'url_hash': 'hash-115'};
    d1.candidates['hash-7'] = {'cluster_key': 'hash-7', 'retry_count': 1};
    d1.candidates['hash-109'] = {'cluster_key': 'hash-109', 'retry_count': 2};

    final seen = await repo.findSeenUrlHashes(keys);
    expect(seen, equals({'hash-5', 'hash-115'}));
    final seenQueries = d1.executedSql
        .where((s) => s.contains('FROM seen_urls WHERE url_hash IN ('))
        .toList();
    expect(seenQueries.length, equals(3));

    final retries = await repo.findCandidateRetryCounts(keys);
    expect(retries, equals({'hash-7': 1, 'hash-109': 2}));
    final retryQueries = d1.executedSql
        .where((s) => s.contains('FROM candidates WHERE cluster_key IN ('))
        .toList();
    expect(retryQueries.length, equals(3));
  });

  test('metadata queries, bounded published items, headlines, and edition_asset_hashes preserve historical archives without envelope scans', () async {
    final d1 = InMemoryD1Database();
    final repo = ChairsideD1Repository(d1);
    await repo.ensureSchemaAndSeeds(repoRoot: root, nowUtc: fixedNow);

    // Seed old and recent published items.
    d1.publishedItems['old-story'] = {
      'item_id': 'old-story',
      'item_kind': 'story',
      'edition_date': '2026-11-01',
      'item_json': jsonEncode({'headline': 'Historical Headline'}),
      'a2ui_surface_json': '{}',
      'audit_json': '{}',
      'status': 'active',
      'updated_at': '2026-11-01T12:00:00Z',
    };
    d1.publishedItems['new-story'] = {
      'item_id': 'new-story',
      'item_kind': 'story',
      'edition_date': '2026-12-27',
      'item_json': jsonEncode({
        'id': 'new-story',
        'badge': 'Phase 3 trial',
        'headline': 'Recent Headline',
        'why_it_matters': 'Summary of a recent trial.',
        'evidence_stage': 'phase_3_rct',
        'takeaways': <Object?>[],
        'how_it_works': 'Standard clinical mechanism.',
        'whats_missing': 'Long-term survival data is pending.',
        'source_url': 'https://www.cancer.gov/news-events/example',
        'source_credit': 'National Cancer Institute',
        'glossary': <Object?>[],
        'topic_tags': ['trial'],
        'supportive_care': false,
        'caregiver_relevant': false,
        'retracted': false,
        'published_date': '2026-12-27',
      }),
      'a2ui_surface_json': '{}',
      'audit_json': '{}',
      'status': 'active',
      'updated_at': '2026-12-27T12:00:00Z',
    };

    final bounded = await repo.listActivePublishedItems(
      sinceEditionDate: '2026-12-14',
    );
    expect(bounded.map((e) => e.itemId).toList(), equals(['new-story']));

    final headlines = await repo.listPublishedHeadlinesById(['old-story']);
    expect(headlines, equals({'old-story': 'Historical Headline'}));

    // Seed an older legacy edition without an edition_asset_hashes row.
    const oldEnv = '{"legacy":"archive-2026-11-01"}';
    d1.editions['2026-11-01'] = {
      'edition_date': '2026-11-01',
      'published_at': '2026-11-01T12:00:00Z',
      'key_id': 'test-key-1',
      'payload_sha256': 'a' * 64,
      'envelope_json': oldEnv,
    };
    final expectedOldHash = CloudflareDirectDeployer.computeAssetHash(
      utf8.encode(oldEnv),
      'edition/v1/archive/2026-11-01.json',
    );

    final meta = await repo.getLatestEditionMetadata();
    expect(meta?.editionDate, equals('2026-11-01'));
    expect(
      d1.executedSql.last.contains('envelope_json'),
      isFalse,
      reason: 'Metadata query must not fetch envelope_json',
    );

    final backfilled = await repo.listEditionAssetHashes();
    expect(backfilled['2026-11-01']?.hash, equals(expectedOldHash));

    Map<String, Object?>? capturedManifest;
    final cfHttp = MockClient((req) async {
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
        final body = jsonDecode(req.body) as Map<String, Object?>;
        capturedManifest = body['manifest']! as Map<String, Object?>;
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'tok', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });

    d1.executedSql.clear();
    final exit = await runEngineCli(
      ['override', '--action', 'publish-edition'],
      repoRoot: root,
      out: StringBuffer(),
      err: StringBuffer(),
      dependencies: EngineDependencies(
        d1: d1,
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => fixedNow,
        environment: {
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0));
    expect(
      capturedManifest!.containsKey('/edition/v1/archive/2026-11-01.json'),
      isTrue,
    );
    expect(
      (capturedManifest!['/edition/v1/archive/2026-11-01.json']!
          as Map<String, Object?>)['hash'],
      equals(expectedOldHash),
    );
    expect(
      d1.executedSql.any(
        (s) => s.contains('FROM editions ORDER BY edition_date DESC'),
      ),
      isFalse,
      reason: 'publish-edition must preserve archives via edition_asset_hashes without scanning all editions',
    );
  });

  test('check-repo CLI alias passes and tool/ios_scope.sh fails closed when git diff fails', () async {
    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['check-repo', '--root', root],
      repoRoot: root,
      out: out,
      err: err,
    );
    expect(exit, equals(0), reason: err.toString());
    expect(out.toString(), contains('All 12 repository checks passed.'));

    final emptyGitDir = Directory.systemTemp.createTempSync('chairside-scope-');
    addTearDown(() => emptyGitDir.deleteSync(recursive: true));
    final initRes = await Process.run('git', [
      'init',
    ], workingDirectory: emptyGitDir.path);
    expect(initRes.exitCode, equals(0));
    final scopeScript = '$root/tool/ios_scope.sh';
    final scopeRes = await Process.run(
      scopeScript,
      const [],
      workingDirectory: emptyGitDir.path,
      environment: {
        'GITHUB_HEAD_REF': 'feat/test-branch',
        'GITHUB_BASE_REF': 'main',
      },
    );
    expect(scopeRes.exitCode, equals(0));
    expect((scopeRes.stdout as String).trim(), equals('should_smoke=true'));
  });

  test('tool/ios_scope.sh triggers on iOS CI config edits and skips docs-only and stitch/* branches', () async {
    final repoDir = Directory.systemTemp.createTempSync(
      'chairside-ios-scope-matrix-',
    );
    addTearDown(() => repoDir.deleteSync(recursive: true));
    final scopeScript = '$root/tool/ios_scope.sh';

    Future<void> runGit(List<String> args) async {
      final res = await Process.run(
        'git',
        args,
        workingDirectory: repoDir.path,
      );
      expect(
        res.exitCode,
        equals(0),
        reason: 'git ${args.join(' ')} failed: ${res.stderr}',
      );
    }

    Future<String> runScope(String headRef) async {
      final res = await Process.run(
        scopeScript,
        const [],
        workingDirectory: repoDir.path,
        environment: {'GITHUB_HEAD_REF': headRef, 'GITHUB_BASE_REF': 'main'},
      );
      expect(res.exitCode, equals(0), reason: '${res.stderr}');
      return (res.stdout as String).trim();
    }

    void writeFile(String relativePath, String content) {
      final file = File('${repoDir.path}/$relativePath');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    await runGit(['init', '-b', 'main']);
    await runGit(['config', 'user.email', 'test@example.com']);
    await runGit(['config', 'user.name', 'Test']);
    writeFile('README.md', '# Baseline\n');
    await runGit(['add', 'README.md']);
    await runGit(['commit', '-m', 'init']);
    await runGit(['update-ref', 'refs/remotes/origin/main', 'HEAD']);

    await runGit(['checkout', '-b', 'chore/ios-workflow']);
    writeFile('.github/workflows/ios-release.yml', 'name: iOS Release\n');
    await runGit(['add', '.github/workflows/ios-release.yml']);
    await runGit(['commit', '-m', 'workflow change']);
    expect(await runScope('chore/ios-workflow'), equals('should_smoke=true'));
    expect(await runScope('stitch/ios-workflow'), equals('should_smoke=false'));

    await runGit(['checkout', '-B', 'chore/scope-script', 'origin/main']);
    writeFile('tool/ios_scope.sh', '#!/usr/bin/env bash\n');
    await runGit(['add', 'tool/ios_scope.sh']);
    await runGit(['commit', '-m', 'scope edit']);
    expect(await runScope('chore/scope-script'), equals('should_smoke=true'));

    await runGit(['checkout', '-B', 'chore/host-lock', 'origin/main']);
    writeFile('config/ios_host_lock.json', '{}\n');
    await runGit(['add', 'config/ios_host_lock.json']);
    await runGit(['commit', '-m', 'lock edit']);
    expect(await runScope('chore/host-lock'), equals('should_smoke=true'));

    await runGit(['checkout', '-B', 'docs/faq-update', 'origin/main']);
    writeFile('docs/faq.md', '# FAQ\n');
    await runGit(['add', 'docs/faq.md']);
    await runGit(['commit', '-m', 'docs edit']);
    expect(await runScope('docs/faq-update'), equals('should_smoke=false'));
  });

  test('bootstrap-resets releases HTTP 429 reservations, redacts key, recovers after 4 retries, and keeps HTTP 503 reserved', () async {
    final d1 = InMemoryD1Database();
    var calls = 0;
    final geminiHttp = MockClient((req) async {
      calls++;
      if (calls <= 4) {
        return http.Response(
          jsonEncode({
            'error': {
              'code': 429,
              'message': 'Resource exhausted for gemini-test-key',
              'details': [
                {'retryDelay': '12s'},
              ],
            },
          }),
          429,
        );
      }
      return http.Response(
        jsonEncode({
          'status': 'completed',
          'usage': {
            'total_input_tokens': 100,
            'total_output_tokens': 300,
            'total_thought_tokens': 0,
            'total_tokens': 400,
          },
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'audio', 'data': base64Encode(sampleWavBytes)},
              ],
            },
          ],
        }),
        200,
      );
    });
    final cfHttp = MockClient((req) async {
      if (req.url.path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'tok', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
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
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });

    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      [
        'bootstrap-resets',
        '--mode',
        'synthesize-batch',
        '--voice',
        'Vindemiatrix',
        '--limit',
        '1',
      ],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        geminiHttpClient: geminiHttp,
        cloudflareHttpClient: cfHttp,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        environment: const {
          'GEMINI_API_KEY': 'gemini-test-key',
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0), reason: err.toString());
    expect(calls, equals(12)); // 4 rejected 429s + 8 unique segment successes
    expect(err.toString(), contains('GEMINI HTTP 429'));
    expect(err.toString(), contains('[REDACTED]'));
    expect(err.toString(), isNot(contains('gemini-test-key')));
    expect(out.toString(), contains('RETRY tts_voice'));
    final zeroed = d1.spendLedger
        .where((r) => r['cost_micro_usd'] == 0 && r['status'] == 'settled')
        .toList();
    expect(zeroed.length, equals(4));

    // HTTP 503 must keep its worst-case reservation debited.
    final err503 = StringBuffer();
    final d1503 = InMemoryD1Database();
    final guard503 = SpendBudgetGuard(d1: d1503);
    final client503 = GeminiPipelineClient(
      apiKey: 'gemini-test-key',
      budgetGuard: guard503,
      minSpacing: Duration.zero,
      clock: () => fixedNow,
      errorSink: err503,
      httpClient: MockClient((_) async => http.Response('unavailable', 503)),
    );
    await expectLater(
      () => client503.callTts(
        runId: 'run-503',
        transcript: 'Hello world.',
        maxEstimatedSeconds: 10,
      ),
      throwsA(isA<GeminiTransientException>()),
    );
    expect(d1503.spendLedger.length, equals(1));
    expect(d1503.spendLedger.single['status'], equals('reserved'));
    expect(
      (d1503.spendLedger.single['cost_micro_usd']! as int),
      greaterThan(0),
    );
  });

  test('bootstrap-resets --limit 12 reuses cached cue WAVs across all 12 resets', () async {
    final d1 = InMemoryD1Database();
    var ttsCalls = 0;
    final geminiHttp = MockClient((req) async {
      ttsCalls++;
      return http.Response(
        jsonEncode({
          'status': 'completed',
          'usage': {
            'total_input_tokens': 20,
            'total_output_tokens': 60,
            'total_thought_tokens': 0,
            'total_tokens': 80,
          },
          'steps': [
            {
              'type': 'model_output',
              'content': [
                {'type': 'audio', 'data': base64Encode(sampleWavBytes)},
              ],
            },
          ],
        }),
        200,
      );
    });
    final cfHttp = MockClient((req) async {
      if (req.url.path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'tok', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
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
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });

    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      [
        'bootstrap-resets',
        '--mode',
        'synthesize-batch',
        '--voice',
        'Vindemiatrix',
        '--limit',
        '12',
      ],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        geminiHttpClient: geminiHttp,
        cloudflareHttpClient: cfHttp,
        clock: () => fixedNow,
        apiSpacing: Duration.zero,
        environment: const {
          'GEMINI_API_KEY': 'gemini-test-key',
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0), reason: err.toString());
    expect(d1.audioAssets.length, equals(12));
    expect(ttsCalls, lessThan(85));
    expect(out.toString(), contains('[ttsCalls=$ttsCalls, cacheHits='));
    expect(ttsCalls, equals(71));
    expect(out.toString(), contains('cacheHits=144'));
    final firstReset =
        (jsonDecode(File('$root/config/resets_seed.json').readAsStringSync())
                as List<Object?>)
            .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
            .first;
    final expectedSha = await sha256Hex(
      utf8.encode(
        'paced-448-v4:${firstReset.transcript}:${jsonEncode(firstReset.ttsSegments.map((s) => s.toJson()).toList())}',
      ),
    );
    expect(
      d1.audioAssets.values.any((r) => r['transcript_sha256'] == expectedSha),
      isTrue,
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('sweep --no-dry-run uses 1 SELECT and 1 CASE id batch UPDATE', () async {
    final d1 = InMemoryD1Database();
    await ChairsideD1Repository(d1)
        .ensureSchemaAndSeeds(repoRoot: root, nowUtc: fixedNow);
    d1.executedSql.clear();

    final safeHttp = SafeHttpClient(
      lookup: (_) async => [InternetAddress('93.184.216.34')],
      client: MockClient((req) async {
        if (req.url.host.contains('cleaningforareason')) {
          return http.Response('This fund is currently closed.', 200);
        }
        return http.Response('Accepting applications.', 200);
      }),
    );
    final err = StringBuffer();
    final exit = await runEngineCli(
      ['sweep', '--no-dry-run'],
      repoRoot: root,
      out: StringBuffer(),
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: safeHttp,
        clock: () => fixedNow,
        lifelineSpacing: Duration.zero,
        environment: const {
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_D1_DATABASE_ID': 'db-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0), reason: err.toString());
    final lifelineSelects = d1.executedSql
        .where(
          (sql) =>
              sql.contains('consecutive_fetch_failures') &&
              sql.trimLeft().startsWith('SELECT') &&
              sql.contains('FROM lifelines'),
        )
        .toList();
    expect(lifelineSelects.length, equals(1));
    final lifelineUpdates = d1.executedSql
        .where(
          (sql) => sql.trimLeft().toUpperCase().startsWith('UPDATE LIFELINES'),
        )
        .toList();
    expect(lifelineUpdates.length, equals(1));
    expect(
      lifelineUpdates.single.toUpperCase(),
      contains('CASE ID WHEN ? THEN ?'),
    );
    expect(
      d1.lifelines['cleaning-for-a-reason']!['live_status'],
      equals('paused'),
    );
  });

  test('run --no-dry-run --skip-if-published-today exits 0 with zero HTTP/Gemini calls when today edition exists', () async {
    final d1 = InMemoryD1Database();
    d1.editions['2026-12-28'] = {
      'edition_date': '2026-12-28',
      'published_at': '2026-12-28T11:32:00.000Z',
      'key_id': 'test-key-1',
      'payload_sha256': 'abc',
      'envelope_json': '{}',
    };
    final outDir = Directory.systemTemp.createTempSync('chairside-skip-today-');
    addTearDown(() => outDir.deleteSync(recursive: true));
    final outEnvelopePath = '${outDir.path}/latest.json';

    var httpCalls = 0;
    var geminiCalls = 0;
    final out = StringBuffer();
    final err = StringBuffer();
    final exit = await runEngineCli(
      [
        'run',
        '--no-dry-run',
        '--skip-if-published-today',
        '--out-envelope',
        outEnvelopePath,
      ],
      repoRoot: root,
      out: out,
      err: err,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: SafeHttpClient(
          lookup: (_) async => [InternetAddress('93.184.216.34')],
          client: MockClient((_) async {
            httpCalls++;
            return http.Response('unexpected', 500);
          }),
        ),
        geminiHttpClient: MockClient((_) async {
          geminiCalls++;
          return http.Response('unexpected', 500);
        }),
        keySet: testKeySet,
        clock: () => fixedNow,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(exit, equals(0), reason: err.toString());
    expect(out.toString(), contains('already published'));
    expect(httpCalls, equals(0));
    expect(geminiCalls, equals(0));
    expect(d1.spendLedger, isEmpty);
    expect(File(outEnvelopePath).existsSync(), isFalse);

    // Without an existing row for 2026-12-29, --skip-if-published-today runs
    // normally and produces a carryover quiet-day summary when zero new items pass.
    final nextDay = DateTime.utc(2026, 12, 29, 11, 32, 0);
    d1.publishedItems['story-carry-1'] = {
      'item_id': 'story-carry-1',
      'item_kind': 'story',
      'edition_date': '2026-12-28',
      'item_json': jsonEncode({
        'id': 'story-carry-1',
        'badge': 'Phase 3 trial',
        'headline': 'Earlier verified trial result.',
        'why_it_matters': 'Summary.',
        'evidence_stage': 'phase_3_rct',
        'takeaways': const <Object?>[],
        'how_it_works': 'Study design.',
        'whats_missing': 'Follow-up ongoing.',
        'source_url': 'https://www.cancer.gov/',
        'source_credit': 'NCI',
        'glossary': const <Object?>[],
        'published_date': '2026-12-28',
      }),
      'a2ui_surface_json': '{}',
      'audit_json': '{}',
      'status': 'active',
      'created_at': fixedNow.toIso8601String(),
      'updated_at': fixedNow.toIso8601String(),
    };
    final cfHttp = MockClient((req) async {
      if (req.url.path.endsWith('/assets-upload-session')) {
        return http.Response(
          jsonEncode({
            'success': true,
            'result': {'jwt': 'tok', 'buckets': <Object?>[]},
          }),
          200,
        );
      }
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
      if (req.method == 'PUT' && req.url.path.contains('/workers/scripts/')) {
        return http.Response(jsonEncode({'success': true}), 200);
      }
      return http.Response('not found', 404);
    });
    var nextDayCalls = 0;
    final nextDayOut = StringBuffer();
    final nextDayErr = StringBuffer();
    final nextDayExit = await runEngineCli(
      [
        'run',
        '--no-dry-run',
        '--skip-if-published-today',
        '--out-envelope',
        outEnvelopePath,
      ],
      repoRoot: root,
      out: nextDayOut,
      err: nextDayErr,
      dependencies: EngineDependencies(
        d1: d1,
        safeHttp: SafeHttpClient(
          lookup: (_) async => [InternetAddress('93.184.216.34')],
          client: MockClient((_) async {
            nextDayCalls++;
            return http.Response('<rss><channel></channel></rss>', 200);
          }),
        ),
        geminiHttpClient: MockClient(
          (_) async => _geminiTextResponse({
            'keep': false,
            'drop_reason': 'not_applicable',
          }),
        ),
        cloudflareHttpClient: cfHttp,
        keySet: testKeySet,
        clock: () => nextDay,
        apiSpacing: Duration.zero,
        ncbiSpacing: Duration.zero,
        maxItemsPerSource: 1,
        environment: {
          'GEMINI_API_KEY': 'gemini-test-key',
          'EDITION_SIGNING_KEY': testPem,
          'CLOUDFLARE_ACCOUNT_ID': 'acct-test',
          'CLOUDFLARE_API_TOKEN': 'cf-token-test',
        },
      ),
    );
    expect(nextDayExit, equals(0), reason: nextDayErr.toString());
    expect(nextDayCalls, greaterThan(0));
    expect(File(outEnvelopePath).existsSync(), isTrue);
    final decodedNext = await EditionVerifier(keySet: testKeySet)
        .verifyAndDecode(
          rawEnvelopeBytes: File(outEnvelopePath).readAsBytesSync(),
        );
    expect(decodedNext.editionDate, equals('2026-12-29'));
    expect(decodedNext.isCarryoverQuietDay, isTrue);
    expect(decodedNext.summary, contains('Checked 17 sources at 3:32 a.m. PT'));
  });
}
