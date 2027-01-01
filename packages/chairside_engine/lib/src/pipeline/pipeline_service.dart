import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:chairside_a2ui/chairside_a2ui.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../audio/audio_encoder.dart';
import '../checks/repo_checker.dart';
import '../d1/d1_client.dart';
import '../d1/d1_repository.dart';
import '../deploy/cf_direct.dart';
import '../gemini/gemini_client.dart';
import '../net/safe_http_client.dart';
import '../sources/source_discovery.dart';
import '../sources/source_registry.dart';

/// Injectable runtime dependencies for [ChairsidePipelineService] and CLI tests.
final class EngineDependencies {
  /// Creates optional dependency overrides.
  const EngineDependencies({
    this.d1,
    this.safeHttp,
    this.geminiHttpClient,
    this.cloudflareHttpClient,
    this.audioEncoder,
    this.clock,
    this.environment,
    this.keySet,
    this.apiSpacing,
    this.ncbiSpacing,
    this.lifelineSpacing,
    this.maxItemsPerSource,
  });

  /// Optional D1 database implementation (for example an in-memory fake).
  final D1Queryable? d1;

  /// Optional SSRF-safe HTTP client used for discovery and lifeline sweeps.
  final SafeHttpClient? safeHttp;

  /// Optional HTTP client backing [GeminiPipelineClient].
  final http.Client? geminiHttpClient;

  /// Optional HTTP client backing [CloudflareDirectDeployer].
  final http.Client? cloudflareHttpClient;

  /// Optional audio encoder override.
  final AudioEncoder? audioEncoder;

  /// Optional UTC clock override.
  final DateTime Function()? clock;

  /// Optional environment map overriding [Platform.environment].
  final Map<String, String>? environment;

  /// Optional Ed25519 key ring override.
  final EditionKeySet? keySet;

  /// Optional minimum spacing override for Gemini API calls.
  final Duration? apiSpacing;

  /// Optional NCBI E-utilities spacing override.
  final Duration? ncbiSpacing;

  /// Optional lifeline watchdog spacing override.
  final Duration? lifelineSpacing;

  /// Optional per-source discovery cap override (useful in tests).
  final int? maxItemsPerSource;
}

/// Coordinates all live Phase 2 and Phase 3 operational engine commands.
final class ChairsidePipelineService {
  /// Creates a pipeline service rooted at [repoRoot].
  ChairsidePipelineService({
    required this.repoRoot,
    EngineDependencies deps = const EngineDependencies(),
    StringSink? out,
    StringSink? err,
  }) : _deps = deps,
       _out = out ?? stdout,
       _err = err ?? stderr,
       _clock = deps.clock ?? DateTime.now,
       _env = deps.environment ?? Platform.environment,
       _audioEncoder = deps.audioEncoder ?? const AudioEncoder();

  /// Workspace root path containing `config/`, `prompts/`, `migrations/`, and `edge/`.
  final String repoRoot;
  final EngineDependencies _deps;
  final StringSink _out;
  final StringSink _err;
  final DateTime Function() _clock;
  final Map<String, String> _env;
  final AudioEncoder _audioEncoder;

  static const RuleEngine _rules = RuleEngine();
  static const Set<String> _allowedEvidenceStages = {
    'phase_2',
    'phase_3_rct',
    'guideline_review',
    'approved',
  };

  /// Runs configuration, D1 schema/seed, key-ring, and optional Gemini smoke checks.
  Future<int> runSmoke({required bool live, required bool offline}) async {
    final keySet = _loadKeySet();
    final caps = _resolveSpendCaps();
    if (caps.monthlyHardCap > SpendCalculator.monthlyHardStopMicroUsd) {
      _err.writeln('Monthly hard cap exceeds USD 15.00 ceiling.');
      return 1;
    }

    final signingPem = _env['EDITION_SIGNING_KEY'];
    if (signingPem != null && signingPem.trim().isNotEmpty) {
      final signer = EditionSigner.fromPkcs8Pem(
        keyId: keySet.activeKeyId,
        pem: signingPem,
      );
      final derivedPub = await signer.publicKeyBase64();
      if (derivedPub != keySet.keys[keySet.activeKeyId]) {
        _err.writeln(
          'EDITION_SIGNING_KEY does not match active_key_id ${keySet.activeKeyId}.',
        );
        return 1;
      }
    }

    if (offline) {
      _out.writeln(
        'Smoke OK (offline). Active signing key: ${keySet.activeKeyId}. '
        'Monthly cap: ${caps.monthlyHardCap} micro_usd.',
      );
      return 0;
    }

    final d1 = _buildD1OrNull();
    if (d1 == null) {
      if (live) {
        _err.writeln(
          'Missing CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_D1_DATABASE_ID, or CLOUDFLARE_API_TOKEN.',
        );
        return 78;
      }
      _out.writeln(
        'Smoke OK (local only; set Cloudflare D1 credentials for live DB verification). '
        'Active signing key: ${keySet.activeKeyId}.',
      );
      return 0;
    }

    final repo = ChairsideD1Repository(d1);
    final ok = await repo.ping();
    if (!ok) {
      _err.writeln('D1 connectivity ping returned empty result.');
      return 1;
    }
    await repo.ensureSchemaAndSeeds(repoRoot: repoRoot, nowUtc: _clock());
    final lifelineCounts = await repo.countLifelines();
    if (lifelineCounts.total < 24 || lifelineCounts.active < 20) {
      _err.writeln(
        'Expected at least 24 seeded lifelines (20 active) in D1, found total=${lifelineCounts.total}, active=${lifelineCounts.active}.',
      );
      return 1;
    }

    var liveSummary = 'skipped';
    if (live) {
      final geminiKey = _env['GEMINI_API_KEY'] ?? '';
      if (geminiKey.isEmpty) {
        _err.writeln('Missing GEMINI_API_KEY for --live smoke check.');
        return 78;
      }
      final guard = _buildBudgetGuard(d1);
      final gemini = _buildGeminiClient(apiKey: geminiKey, guard: guard);
      final runId = 'smoke-${_clock().toUtc().millisecondsSinceEpoch}';
      final pings =
          <({String stage, String modelId, String? thinking, int cap})>[
            (
              stage: 'triage',
              modelId: 'gemini-3.5-flash-lite',
              thinking: null,
              cap: SpendCalculator.perCallTextHardStopMicroUsd,
            ),
            (
              stage: 'draft',
              modelId: 'gemini-helium',
              thinking: 'low',
              cap: SpendCalculator.perCallTextHardStopMicroUsd,
            ),
            (
              stage: 'audit_clinical_safety',
              modelId: 'gemini-4-neon',
              thinking: 'low',
              cap: SpendCalculator.perCallAuditorHardStopMicroUsd,
            ),
          ];
      final parts = <String>[];
      for (final ping in pings) {
        final res = await gemini.callTextRole(
          runId: runId,
          stage: ping.stage,
          modelId: ping.modelId,
          systemInstruction: 'Return strict JSON: {"ok": true}',
          prompt: 'Health check ping.',
          maxOutputTokens: 256,
          thinkingLevel: ping.thinking,
          perCallCapMicroUsd: ping.cap,
        );
        parts.add('${res.modelId}:${res.costMicroUsd}u');
      }
      liveSummary = 'ok (${parts.join(", ")})';
    }

    _out.writeln(
      'Smoke OK. Key=${keySet.activeKeyId}, lifelines=${lifelineCounts.active}/${lifelineCounts.total}, '
      'monthlyCap=${caps.monthlyHardCap}, geminiLive=$liveSummary.',
    );
    return 0;
  }

  /// Queries D1 spend ledger totals and enforces daily/monthly hard caps.
  Future<int> runSpendReport({
    required bool enforceCaps,
    bool offline = false,
  }) async {
    final caps = _resolveSpendCaps();
    if (offline) {
      if (enforceCaps &&
          caps.monthlyHardCap > SpendCalculator.monthlyHardStopMicroUsd) {
        _err.writeln('Monthly hard cap exceeds USD 15.00.');
        return 1;
      }
      _out.writeln(
        'Monthly warn: ${caps.monthlyWarnThreshold} micro_usd; '
        'Monthly hard stop: ${caps.monthlyHardCap} micro_usd; '
        'Daily hard stop: ${caps.dailyHardCap} micro_usd (offline check).',
      );
      return 0;
    }

    final d1 = _buildD1OrNull();
    if (d1 == null) {
      if (enforceCaps) {
        _err.writeln(
          'Missing CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_D1_DATABASE_ID, or CLOUDFLARE_API_TOKEN for spend-report --enforce-caps.',
        );
        return 78;
      }
      _out.writeln(
        'Monthly warn: ${caps.monthlyWarnThreshold} micro_usd; '
        'Monthly hard stop: ${caps.monthlyHardCap} micro_usd; '
        'Daily hard stop: ${caps.dailyHardCap} micro_usd. '
        '(Set Cloudflare D1 credentials to query live ledger totals.)',
      );
      return 0;
    }

    final repo = ChairsideD1Repository(d1);
    await repo.ensureSchemaAndSeeds(repoRoot: repoRoot, nowUtc: _clock());
    final summary = await repo.querySpendSummary(_clock());
    final isBootstrapDay =
        summary.dailyTtsCallCount > 0 &&
        caps.dailyHardCap >=
            SpendCalculator.bootstrapEligibleMinDailyCapMicroUsd;
    final effectiveDailyHardCap = isBootstrapDay
        ? math.max(
            caps.dailyHardCap,
            SpendCalculator.bootstrapDayHardStopMicroUsd,
          )
        : caps.dailyHardCap;

    _out.writeln(
      'Spend report ${summary.utcDay}: '
      'daily=${summary.dailyMicroUsd}/$effectiveDailyHardCap micro_usd '
      '(${summary.dailyCallCount} calls); '
      'monthly=${summary.monthlyMicroUsd}/${caps.monthlyHardCap} micro_usd '
      '(warn=${caps.monthlyWarnThreshold})'
      '${isBootstrapDay ? '; bootstrap_day=true' : ''}.',
    );
    var staleEdition = false;
    if ((_env['AUTOPUBLISH_ENABLED'] ?? '').trim().toLowerCase() == 'true') {
      final latest = await repo.getLatestEditionMetadata();
      final latestDt = latest == null
          ? null
          : DateTime.tryParse(latest.publishedAt)?.toUtc();
      if (latestDt == null ||
          _clock().toUtc().difference(latestDt) > const Duration(hours: 36)) {
        staleEdition = true;
        _err.writeln(
          'WARNING stale-edition: AUTOPUBLISH_ENABLED is true and newest edition is older than 36 hours '
          '(last=${latest?.publishedAt ?? "none"}).',
        );
      }
    }
    if (summary.monthlyMicroUsd >= caps.monthlyWarnThreshold) {
      _err.writeln(
        'WARNING: Monthly Gemini spend reached warn threshold '
        '(${summary.monthlyMicroUsd} >= ${caps.monthlyWarnThreshold} micro_usd).',
      );
    }
    if (caps.monthlyHardCap > SpendCalculator.monthlyHardStopMicroUsd) {
      _err.writeln('Configured monthly hard cap exceeds USD 15.00.');
      return 1;
    }
    if (summary.monthlyMicroUsd >= caps.monthlyHardCap) {
      _err.writeln(
        'HARD STOP: Monthly Gemini spend reached hard cap '
        '(${summary.monthlyMicroUsd} >= ${caps.monthlyHardCap} micro_usd).',
      );
      return 1;
    }
    if (enforceCaps && summary.dailyMicroUsd >= effectiveDailyHardCap) {
      _err.writeln(
        'HARD STOP: Daily Gemini spend reached hard cap '
        '(${summary.dailyMicroUsd} >= $effectiveDailyHardCap micro_usd).',
      );
      return 1;
    }
    if (enforceCaps && staleEdition) {
      return 2;
    }
    return 0;
  }

  /// Probes all active non-retired lifeline URLs via [SafeHttpClient] and persists statuses to D1.
  Future<int> runSweep({required bool dryRun}) async {
    final startedAt = _clock().toUtc();
    final runId = 'sweep-${startedAt.millisecondsSinceEpoch}';
    final registry = SourceRegistry.fromFile(
      p.join(repoRoot, 'config', 'sources.json'),
    );
    final d1 = _buildD1OrNull();

    if (!dryRun && d1 == null) {
      _err.writeln(
        'Missing CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_D1_DATABASE_ID, or CLOUDFLARE_API_TOKEN.',
      );
      return 78;
    }

    ChairsideD1Repository? repo;
    Map<String, int> priorFailures = const {};
    List<LifelineProgram> targets;
    if (d1 != null && !dryRun) {
      repo = ChairsideD1Repository(d1);
      await repo.ensureSchemaAndSeeds(repoRoot: repoRoot, nowUtc: startedAt);
      final loaded = await repo.listLifelinesWithFailureCounts();
      priorFailures = loaded.failureCounts;
      targets = loaded.lifelines;
    } else if (d1 != null) {
      repo = ChairsideD1Repository(d1);
      final loaded = await repo.listLifelinesWithFailureCounts();
      priorFailures = loaded.failureCounts;
      targets = loaded.lifelines.isNotEmpty
          ? loaded.lifelines
          : _loadLifelineSeeds();
    } else {
      targets = _loadLifelineSeeds();
    }

    final safeHttp = _deps.safeHttp ?? SafeHttpClient();
    final ownsHttp = _deps.safeHttp == null;
    final spacing = _deps.lifelineSpacing ?? const Duration(milliseconds: 1000);

    var openCount = 0;
    var pausedCount = 0;
    var verifyCount = 0;
    var brokenAlerts = 0;
    final allResults = <WatchdogProbeResult>[];

    try {
      const batchSize = 4;
      for (var start = 0; start < targets.length; start += batchSize) {
        if (start > 0 && spacing > Duration.zero) {
          await Future<void>.delayed(spacing);
        }
        final end = start + batchSize > targets.length
            ? targets.length
            : start + batchSize;
        final batch = targets.sublist(start, end);
        final results = await Future.wait(
          batch.map((item) async {
            int? statusCode;
            var dnsFailed = false;
            var body = '';
            String? finalUrl;
            try {
              final resp = await safeHttp.getText(
                Uri.parse(item.url),
                enforceSourceCharCap: false,
              );
              statusCode = resp.statusCode;
              body = resp.body;
              finalUrl = resp.finalUrl.toString();
            } on SafeHttpException {
              dnsFailed = true;
            } on SocketException {
              dnsFailed = true;
            } catch (_) {
              statusCode = null;
            }
            return registry.classifyLifelineProbe(
              lifelineId: item.id,
              httpStatus: statusCode,
              dnsFailed: dnsFailed,
              body: body,
              priorFailures: priorFailures[item.id] ?? 0,
              configuredUrl: item.url,
              finalUrl: finalUrl,
            );
          }),
        );
        for (final result in results) {
          switch (result.status) {
            case LifelineLiveStatus.open:
              openCount++;
            case LifelineLiveStatus.paused:
              pausedCount++;
            case LifelineLiveStatus.verifyOnSite:
            case LifelineLiveStatus.waitlistSeasonal:
              verifyCount++;
          }
          if (result.shouldOpenBrokenIssue) {
            brokenAlerts++;
            _err.writeln(
              'ALERT broken-lifeline: ${result.lifelineId} (${result.consecutiveFetchFailures} consecutive failures).',
            );
          }
          allResults.add(result);
        }
      }
      if (!dryRun && repo != null && allResults.isNotEmpty) {
        await repo.batchUpdateLifelineProbes(allResults, startedAt);
      }

      if (!dryRun && repo != null) {
        await repo.recordPipelineRun(
          runId: runId,
          jobType: 'grant_watchdog',
          startedAtUtc: startedAt,
          finishedAtUtc: _clock().toUtc(),
          status: 'succeeded',
          counts: {
            'total': targets.length,
            'open': openCount,
            'paused': pausedCount,
            'verify_on_site': verifyCount,
            'broken_alerts': brokenAlerts,
          },
        );
      }
    } finally {
      if (ownsHttp) {
        safeHttp.close();
      }
    }

    _out.writeln(
      'Grant watchdog swept ${targets.length} lifelines '
      '(dryRun=$dryRun, open=$openCount, paused=$pausedCount, '
      'verify=$verifyCount, brokenAlerts=$brokenAlerts).',
    );
    return 0;
  }

  /// Estimates TTS cost or synthesizes up to [limit] reset clips into `/audio/v1/`.
  Future<int> runBootstrapResets({
    required String mode,
    String voice = GeminiPipelineClient.defaultTtsVoice,
    int limit = SpendCalculator.maxTtsClipsPerRun,
    String? outEnvelopePath,
  }) async {
    if (!GeminiPipelineClient.allowedTtsVoices.contains(voice)) {
      _err.writeln('Unsupported TTS voice "$voice".');
      return 64;
    }
    if (limit < 1 || limit > SpendCalculator.maxTtsClipsPerRun) {
      _err.writeln(
        'TTS batch limit must be between 1 and ${SpendCalculator.maxTtsClipsPerRun}.',
      );
      return 64;
    }
    final voiceId = GeminiPipelineClient.formatVoiceId(voice);
    final resets = _loadResetSeeds();
    if (mode == 'estimate') {
      var totalMicro = 0;
      final seenSegments = <String>{};
      var uniqueSegmentCount = 0;
      var totalSegmentCount = 0;
      for (final r in resets) {
        final segments = r.ttsSegments.isNotEmpty
            ? r.ttsSegments
            : [ResetTtsSegment(text: r.transcript, pauseMs: 0)];
        for (final seg in segments) {
          totalSegmentCount++;
          final trimmed = seg.text.trim();
          if (!seenSegments.add(trimmed)) {
            continue;
          }
          uniqueSegmentCount++;
          final estInTokens = (trimmed.length + 3) ~/ 4;
          final estSpokenSeconds = math.max(
            2,
            (countWords(trimmed) / 2.0).ceil(),
          );
          totalMicro += SpendCalculator.flashTtsMicroUsd(
            estInTokens,
            estSpokenSeconds,
          );
        }
      }
      _out.writeln(
        'Estimated 12-clip post-Jan-1-2027 TTS bootstrap cost: $totalMicro micro_usd '
        '(USD ${(totalMicro / 1000000).toStringAsFixed(2)}) '
        '[voice=$voice, voiceId=$voiceId, batchLimit=$limit, uniqueSegments=$uniqueSegmentCount/$totalSegmentCount].',
      );
      return 0;
    }

    final d1 = _buildD1OrNull();
    final geminiKey = _env['GEMINI_API_KEY'] ?? '';
    final cfAccountId = _env['CLOUDFLARE_ACCOUNT_ID'] ?? '';
    final cfToken = _env['CLOUDFLARE_API_TOKEN'] ?? '';
    if (d1 == null ||
        geminiKey.isEmpty ||
        (_deps.cloudflareHttpClient == null &&
            (cfAccountId.isEmpty || cfToken.isEmpty))) {
      _err.writeln(
        'Missing Cloudflare D1/Workers credentials or GEMINI_API_KEY for synthesize-batch.',
      );
      return 78;
    }

    final startedAt = _clock().toUtc();
    final runId = 'bootstrap-resets-${startedAt.millisecondsSinceEpoch}';
    final repo = ChairsideD1Repository(d1);
    await repo.ensureSchemaAndSeeds(repoRoot: repoRoot, nowUtc: startedAt);

    final existingAssets = await repo.listAudioAssets();
    final existingKey = <String>{
      for (final a in existingAssets)
        '${a.resetId}:${a.transcriptSha256}:${a.voiceId}',
    };
    final priorHashes = await repo.listAudioAssetHashes();

    final pending = <({GroundedReset reset, String transcriptSha})>[];
    for (final reset in resets) {
      final tSha = await sha256Hex(
        utf8.encode(
          'paced-448-v4:${reset.transcript}:${jsonEncode(reset.ttsSegments.map((s) => s.toJson()).toList())}',
        ),
      );
      if (!existingKey.contains('${reset.id}:$tSha:$voiceId')) {
        pending.add((reset: reset, transcriptSha: tSha));
      }
      if (pending.length >= limit) {
        break;
      }
    }

    if (pending.isEmpty) {
      _out.writeln('All ${resets.length} reset audio clips are up to date.');
      return 0;
    }

    final guard = _buildBudgetGuard(d1, isBootstrapDay: true);
    final gemini = _buildGeminiClient(apiKey: geminiKey, guard: guard);
    final tempDir = Directory.systemTemp.createTempSync('chairside-tts-');
    final scratchDir = Directory.systemTemp.createTempSync('chairside-wav-');
    final segmentWavCache = <String, Uint8List>{};
    var totalSpend = 0;
    var ttsCalls = 0;
    var cacheHits = 0;

    try {
      final audioDir = Directory(p.join(tempDir.path, 'audio', 'v1'))
        ..createSync(recursive: true);

      final pendingDbRecords =
          <
            ({
              String clipId,
              String resetId,
              String sha256,
              String filename,
              int bytes,
              int durationSeconds,
              String voiceId,
              String transcriptSha256,
              String blake3Hash,
              DateTime uploadedAt,
            })
          >[];

      for (final item in pending) {
        final reset = item.reset;
        final textFindings = _rules.evaluateInput(
          RuleInput(
            text: '${reset.title} ${reset.subtitle} ${reset.skepticNote}',
            sourceUrl: reset.citationUrl,
            transcript: reset.transcript,
          ),
        );
        if (textFindings.isNotEmpty) {
          throw StateError(
            'Reset ${reset.id} failed RuleEngine before TTS: ${textFindings.first}',
          );
        }

        final segments = reset.ttsSegments.isNotEmpty
            ? reset.ttsSegments
            : [ResetTtsSegment(text: reset.transcript, pauseMs: 0)];
        final synthesizedSegments = <({Uint8List audioBytes, int pauseMs})>[];
        for (var segIdx = 0; segIdx < segments.length; segIdx++) {
          final seg = segments[segIdx];
          final trimmedText = seg.text.trim();
          final cacheKey =
              '$voiceId|${GeminiPipelineClient.defaultTtsStyle}|$trimmedText';
          final cachedWav = segmentWavCache[cacheKey];
          if (cachedWav != null) {
            cacheHits++;
            synthesizedSegments.add((
              audioBytes: cachedWav,
              pauseMs: seg.pauseMs,
            ));
            continue;
          }
          final estSegSec = math.max(
            10,
            (countWords(trimmedText) / 1.7).ceil() + 8,
          );
          GeminiResult? result;
          for (var attempt = 0; attempt < 7; attempt++) {
            try {
              result = await gemini.callTts(
                runId: runId,
                transcript: seg.text,
                maxEstimatedSeconds: estSegSec,
                voice: voice,
              );
              break;
            } on GeminiTransientException catch (e) {
              if (attempt == 6) rethrow;
              final computedSec =
                  e.retryAfterSeconds ??
                  math.min(35, 6 * (1 << math.min(attempt, 3)));
              final backoff =
                  _deps.apiSpacing ?? Duration(seconds: computedSec);
              _out.writeln(
                'RETRY tts_voice (${reset.id} seg $segIdx, attempt ${attempt + 1}/6, wait ${backoff.inSeconds}s): ${e.message}',
              );
              await Future<void>.delayed(backoff);
            }
          }
          ttsCalls++;
          totalSpend += result!.costMicroUsd;
          if (result.audioBase64 == null || result.audioBase64!.isEmpty) {
            throw StateError(
              'Gemini TTS returned no audio for ${reset.id} segment $segIdx.',
            );
          }
          final wavBytes = base64Decode(result.audioBase64!);
          segmentWavCache[cacheKey] = wavBytes;
          synthesizedSegments.add((audioBytes: wavBytes, pauseMs: seg.pauseMs));
        }

        final wavPath = await _audioEncoder.stitchPacedSegmentsWav(
          clipId: reset.id,
          segments: synthesizedSegments,
          scratchDir: scratchDir.path,
        );

        final encoded = await _audioEncoder.encodeMonoLoudnormM4a(
          clipId: reset.id,
          inputWavPath: wavPath,
          outputDir: audioDir.path,
        );
        final audioFindings = _rules.evaluateInput(
          RuleInput(
            audio: ResetAudioAsset(
              url: 'https://readchairside.com/audio/v1/${encoded.filename}',
              sha256: encoded.sha256,
              bytes: encoded.bytes,
              durationSeconds: encoded.durationSeconds,
              voiceId: voiceId,
            ),
            transcript: reset.transcript,
          ),
        );
        if (audioFindings.isNotEmpty) {
          throw StateError(
            'Encoded audio for ${reset.id} failed audioSpecInvalid: ${audioFindings.first}',
          );
        }

        final m4aBytes = File(encoded.filePath).readAsBytesSync();
        final b3Hash = CloudflareDirectDeployer.computeAssetHash(
          m4aBytes,
          'audio/v1/${encoded.filename}',
        );
        pendingDbRecords.add((
          clipId: encoded.filename.replaceAll('.m4a', ''),
          resetId: reset.id,
          sha256: encoded.sha256,
          filename: encoded.filename,
          bytes: encoded.bytes,
          durationSeconds: encoded.durationSeconds,
          voiceId: voiceId,
          transcriptSha256: item.transcriptSha,
          blake3Hash: b3Hash,
          uploadedAt: _clock().toUtc(),
        ));
      }

      final signingPem = _env['EDITION_SIGNING_KEY'] ?? '';
      final CfDeployResult deployResult;
      if (signingPem.trim().isNotEmpty) {
        final now = _clock().toUtc();
        final extraAudio = <String, ResetAudioAsset>{
          for (final rec in pendingDbRecords)
            rec.resetId: ResetAudioAsset(
              url: 'https://readchairside.com/audio/v1/${rec.filename}',
              sha256: rec.sha256,
              bytes: rec.bytes,
              durationSeconds: rec.durationSeconds,
              voiceId: rec.voiceId,
            ),
        };
        final payload = await _assembleEditionPayload(
          repo: repo,
          nowUtc: now,
          extraAudioByReset: extraAudio,
        );
        deployResult = await _signPersistAndDeployEdition(
          repo: repo,
          payload: payload,
          signingPem: signingPem,
          cfAccountId: cfAccountId,
          cfToken: cfToken,
          nowUtc: now,
          stagingDir: tempDir,
          outEnvelopePath: outEnvelopePath,
        );
      } else {
        final preserved = await _buildPreservedManifest(
          repo: repo,
          priorAudioHashes: priorHashes,
          deployRoot: tempDir.path,
        );
        final deployer = _buildDeployer(accountId: cfAccountId, token: cfToken);
        deployResult = await deployer.deployDirectory(
          scriptName: 'chairside-edition',
          assetsDir: tempDir.path,
          headersPath: p.join(repoRoot, 'edge', 'edition_headers'),
          preservedManifest: preserved,
          missingAssetFetcher: _safeFallbackFetcher(repo: repo),
        );
      }

      // Persist audio metadata only after Cloudflare deployment succeeds.
      for (final rec in pendingDbRecords) {
        await repo.upsertAudioAsset(
          clipId: rec.clipId,
          resetId: rec.resetId,
          version: 1,
          sha256: rec.sha256,
          filename: rec.filename,
          bytes: rec.bytes,
          durationSeconds: rec.durationSeconds,
          voiceId: rec.voiceId,
          transcriptSha256: rec.transcriptSha256,
          uploadedAtUtc: rec.uploadedAt,
        );
        await repo.upsertAudioAssetHash(
          filename: rec.filename,
          blake3Hash: rec.blake3Hash,
          bytes: rec.bytes,
          sha256: rec.sha256,
          updatedAtUtc: rec.uploadedAt,
        );
      }

      await repo.recordPipelineRun(
        runId: runId,
        jobType: 'bootstrap_resets',
        startedAtUtc: startedAt,
        finishedAtUtc: _clock().toUtc(),
        status: 'succeeded',
        counts: {
          'clips_synthesized': pending.length,
          'tts_calls': ttsCalls,
          'segment_cache_hits': cacheHits,
          'voice_id': voiceId,
          'deployed_assets': deployResult.assetCount,
        },
        geminiMicroUsd: totalSpend,
      );

      _out.writeln(
        'Synthesized ${pending.length} reset clip(s) with $voice ($voiceId) '
        '($totalSpend micro_usd), deployed ${deployResult.scriptName} '
        '(${deployResult.assetCount} assets, observability=${deployResult.observabilityEnabled}) '
        '[ttsCalls=$ttsCalls, cacheHits=$cacheHits].',
      );
      return 0;
    } finally {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
      if (scratchDir.existsSync()) {
        scratchDir.deleteSync(recursive: true);
      }
    }
  }

  /// Applies an owner override, updates D1 ledgers, re-signs latest edition, and redeploys.
  Future<int> runOverride({
    required String action,
    String? targetId,
    String? note,
    String? outEnvelopePath,
  }) async {
    final d1 = _buildD1OrNull();
    final signingPem = _env['EDITION_SIGNING_KEY'] ?? '';
    final cfAccountId = _env['CLOUDFLARE_ACCOUNT_ID'] ?? '';
    final cfToken = _env['CLOUDFLARE_API_TOKEN'] ?? '';
    if (d1 == null ||
        signingPem.trim().isEmpty ||
        (_deps.cloudflareHttpClient == null &&
            (cfAccountId.isEmpty || cfToken.isEmpty))) {
      _err.writeln(
        'Missing Cloudflare D1/Workers credentials or EDITION_SIGNING_KEY for override.',
      );
      return 78;
    }

    final cleanTarget = (targetId ?? '').trim();
    final cleanNote = (note ?? '').trim();
    if (action != 'publish-edition') {
      if (cleanTarget.isEmpty || cleanNote.isEmpty) {
        _err.writeln(
          'Override action $action requires --target-id and --note.',
        );
        return 64;
      }
      if (countWords(cleanNote) > 80) {
        _err.writeln('Override public note exceeds 80 words.');
        return 64;
      }
      final styleErrors = RepoChecker.auditTextHouseStyle(
        'override_note',
        cleanNote,
        isMarkdown: true,
      );
      if (styleErrors.isNotEmpty) {
        _err.writeln('Override note failed house style: ${styleErrors.first}');
        return 64;
      }
    }

    final now = _clock().toUtc();
    final repo = ChairsideD1Repository(d1);
    await repo.ensureSchemaAndSeeds(repoRoot: repoRoot, nowUtc: now);

    final updatedArchives =
        <
          ({
            String editionDate,
            String publishedAt,
            String keyId,
            String payloadSha256,
            String envelopeJson,
          })
        >[];
    final archiveErrors = <String>[];
    String? targetTitle;
    CorrectionEntry? createdEntry;
    if (action == 'retract-story' ||
        action == 'correct-story' ||
        action == 'retract-item' ||
        action == 'correct-item') {
      final isRetract = action == 'retract-story' || action == 'retract-item';
      final existingItem = await repo.getPublishedItem(cleanTarget);
      if (existingItem != null) {
        final decodedItem =
            jsonDecode(existingItem.itemJson) as Map<String, Object?>;
        targetTitle = decodedItem['headline'] as String?;
      }
      await repo.updatePublishedItemStatus(
        itemId: cleanTarget,
        retracted: isRetract,
        note: cleanNote,
        nowUtc: now,
      );
      createdEntry = CorrectionEntry(
        id: 'corr-${now.millisecondsSinceEpoch}',
        targetId: cleanTarget,
        actionKind: action,
        publicNote: cleanNote,
        createdAt: now.toIso8601String(),
        targetTitle: targetTitle,
      );
      await repo.insertCorrection(createdEntry);

      // Re-sign any archived editions containing cleanTarget so old JSON files
      // never continue serving retracted text. Collect errors and still deploy
      // latest.json first so the live retraction is never blocked.
      final keySet = _loadKeySet();
      final signer = EditionSigner.fromPkcs8Pem(
        keyId: keySet.activeKeyId,
        pem: signingPem,
      );
      final verifier = EditionVerifier(keySet: keySet);
      final catalog = ChairsideA2uiCatalog.fromJson(
        jsonDecode(
          File(p.join(repoRoot, 'config', 'chairside_a2ui_catalog.json'))
              .readAsStringSync(),
        ) as Map<String, Object?>,
      );
      final correctionsNow = await repo.listCorrections();
      for (final ed in await repo.listEditionsForOverride(
        nowUtc: now,
        itemEditionDate: existingItem?.editionDate,
      )) {
        final EditionPayload parsed;
        try {
          parsed = await verifier.verifyAndDecode(
            rawEnvelopeBytes: Uint8List.fromList(utf8.encode(ed.envelopeJson)),
          );
        } catch (e) {
          _err.writeln('WARNING archive-resign (${ed.editionDate}): $e');
          archiveErrors.add('${ed.editionDate}: $e');
          continue;
        }
        final hasStory = parsed.stories.any((s) => s.id == cleanTarget);
        final hasDrop = parsed.drops.any((d) => d.id == cleanTarget);
        if (!hasStory && !hasDrop) continue;
        try {
          final patchedStories = parsed.stories
              .map((s) {
                if (s.id != cleanTarget) return s;
                return ResearchStory(
                  id: s.id,
                  badge: s.badge,
                  headline: s.headline,
                  whyItMatters: isRetract ? cleanNote : s.whyItMatters,
                  evidenceStage: s.evidenceStage,
                  takeaways: isRetract ? const [] : s.takeaways,
                  howItWorks: isRetract ? '' : s.howItWorks,
                  whatsMissing: isRetract ? '' : s.whatsMissing,
                  sourceUrl: s.sourceUrl,
                  sourceCredit: s.sourceCredit,
                  glossary: isRetract ? const [] : s.glossary,
                  topicTags: s.topicTags,
                  supportiveCare: s.supportiveCare,
                  caregiverRelevant: s.caregiverRelevant,
                  retracted: isRetract,
                  correctionNote: cleanNote,
                  publishedDate: s.publishedDate,
                );
              })
              .toList(growable: false);
          final patchedDrops = parsed.drops
              .map((d) {
                if (d.id != cleanTarget) return d;
                return PracticalDrop(
                  id: d.id,
                  badge: d.badge,
                  headline: d.headline,
                  body: isRetract ? cleanNote : d.body,
                  skepticNote: isRetract ? '' : d.skepticNote,
                  sourceUrl: d.sourceUrl,
                  retracted: isRetract,
                  correctionNote: cleanNote,
                  publishedDate: d.publishedDate,
                );
              })
              .toList(growable: false);
          final priorTs = parsed.publishedAt.toUtc();
          final nextTs = now.isAfter(priorTs)
              ? now
              : priorTs.add(const Duration(seconds: 1));
          final updatedBase = EditionPayload(
            editionDate: parsed.editionDate,
            publishedAt: nextTs,
            summary: parsed.summary,
            stories: patchedStories,
            drops: patchedDrops,
            lifelines: parsed.lifelines,
            resets: parsed.resets,
            corrections: correctionsNow,
          );
          final updatedPayload = EditionPayload(
            editionDate: updatedBase.editionDate,
            publishedAt: updatedBase.publishedAt,
            summary: updatedBase.summary,
            stories: updatedBase.stories,
            drops: updatedBase.drops,
            lifelines: updatedBase.lifelines,
            resets: updatedBase.resets,
            corrections: updatedBase.corrections,
            a2uiSurfaces: ChairsideSurfaceCompiler(catalog)
                .compileEdition(updatedBase),
          );
          final reEnv = await signer.signPayload(updatedPayload);
          final reEnvJson = jsonEncode(reEnv.toJson());
          final reSha = await sha256Hex(base64Decode(reEnv.payloadBase64));
          updatedArchives.add((
            editionDate: updatedPayload.editionDate,
            publishedAt: updatedPayload.publishedAt.toIso8601String(),
            keyId: reEnv.keyId,
            payloadSha256: reSha,
            envelopeJson: reEnvJson,
          ));
        } catch (e) {
          _err.writeln('WARNING archive-resign (${ed.editionDate}): $e');
          archiveErrors.add('${ed.editionDate}: $e');
          continue;
        }
      }
    } else if (action == 'retire-lifeline') {
      final activeLifelines = await repo.listLifelines();
      for (final l in activeLifelines) {
        if (l.id == cleanTarget) {
          targetTitle = l.name;
          break;
        }
      }
      await repo.retireLifeline(cleanTarget, cleanNote, now);
      await repo.insertCorrection(
        CorrectionEntry(
          id: 'corr-${now.millisecondsSinceEpoch}',
          targetId: cleanTarget,
          actionKind: action,
          publicNote: cleanNote,
          createdAt: now.toIso8601String(),
          targetTitle: targetTitle,
        ),
      );
    }

    final payload = await _assembleEditionPayload(repo: repo, nowUtc: now);
    final deployResult = await _signPersistAndDeployEdition(
      repo: repo,
      payload: payload,
      signingPem: signingPem,
      cfAccountId: cfAccountId,
      cfToken: cfToken,
      nowUtc: now,
      updatedArchives: updatedArchives,
      outEnvelopePath: outEnvelopePath,
    );

    await repo.recordPipelineRun(
      runId: 'override-${now.millisecondsSinceEpoch}',
      jobType: 'editorial_override',
      startedAtUtc: now,
      finishedAtUtc: _clock().toUtc(),
      status: archiveErrors.isEmpty
          ? 'succeeded'
          : 'succeeded_with_archive_warnings',
      counts: {
        'action': action,
        'target_id': cleanTarget,
        'resigned_archives': updatedArchives.length,
        'archive_errors': archiveErrors.length,
        'deployed_assets': deployResult.assetCount,
      },
    );

    if (createdEntry != null) {
      _out.writeln(
        'Exportable correction entry: ${jsonEncode(createdEntry.toJson())}',
      );
    }
    _out.writeln(
      'Override $action applied and deployed to ${deployResult.scriptName} '
      '(${deployResult.assetCount} assets, observability=${deployResult.observabilityEnabled}).',
    );
    return archiveErrors.isEmpty ? 0 : 1;
  }

  /// Runs the daily oncology discovery, cross-tier audit, signing, purge, and deploy pipeline.
  Future<int> runDailyEdition({
    required bool dryRun,
    String? outEnvelopePath,
    bool skipIfPublishedToday = false,
  }) async {
    final registry = SourceRegistry.fromFile(
      p.join(repoRoot, 'config', 'sources.json'),
    );
    final d1 = _buildD1OrNull();
    final geminiKey = _env['GEMINI_API_KEY'] ?? '';
    final signingPem = _env['EDITION_SIGNING_KEY'] ?? '';
    final cfAccountId = _env['CLOUDFLARE_ACCOUNT_ID'] ?? '';
    final cfToken = _env['CLOUDFLARE_API_TOKEN'] ?? '';

    if (dryRun && (d1 == null || geminiKey.isEmpty)) {
      _validateLocalAssetsOffline(registry);
      _out.writeln(
        'Daily edition dry-run validated offline (${registry.sources.length} sources, 6 prompts, catalog, seeds).',
      );
      return 0;
    }

    if (!dryRun &&
        (d1 == null ||
            geminiKey.isEmpty ||
            signingPem.trim().isEmpty ||
            (_deps.cloudflareHttpClient == null &&
                (cfAccountId.isEmpty || cfToken.isEmpty)))) {
      _err.writeln(
        'Missing required Cloudflare, Gemini, or EDITION_SIGNING_KEY credentials for --no-dry-run.',
      );
      return 78;
    }

    final startedAt = _clock().toUtc();
    final editionDate = _isoDate(startedAt);
    final runId = 'daily-$editionDate-${startedAt.millisecondsSinceEpoch}';
    final repo = ChairsideD1Repository(d1!);
    if (dryRun) {
      await repo.ensureTablesForDryRun(repoRoot: repoRoot);
    } else {
      await repo.ensureSchemaAndSeeds(repoRoot: repoRoot, nowUtc: startedAt);
      await repo.purgeExpiredSourceText(startedAt);
    }
    if (skipIfPublishedToday) {
      final existing = await repo.getEditionByDate(editionDate);
      if (existing != null) {
        _out.writeln(
          'Edition $editionDate already published at ${existing.publishedAt}; '
          'skipping duplicate scheduled run (spend=0 micro_usd).',
        );
        return 0;
      }
    }

    final sourceLookback = <String, int>{
      for (final s in registry.sources) s.id: s.lookbackDays,
    };

    final safeHttp = _deps.safeHttp ?? SafeHttpClient();
    final ownsHttp = _deps.safeHttp == null;
    final priorSpend = await repo.querySpendSummary(startedAt);
    final guard = _buildBudgetGuard(
      d1,
      isBootstrapDay: priorSpend.dailyTtsCallCount > 0,
    );
    final gemini = _buildGeminiClient(apiKey: geminiKey, guard: guard);
    final catalog = ChairsideA2uiCatalog.fromJson(
      jsonDecode(
        File(p.join(repoRoot, 'config', 'chairside_a2ui_catalog.json'))
            .readAsStringSync(),
      ) as Map<String, Object?>,
    );

    final triagePrompt = _readPrompt('triage.v1.md');
    final draftStoryPrompt = _readPrompt('draft_story.v1.md');
    final draftDropPrompt = _readPrompt('draft_drop.v1.md');
    final auditGroundingPrompt = _readPrompt('audit_grounding.v1.md');
    final auditSafetyPrompt = _readPrompt('audit_clinical_safety.v1.md');

    final acceptedStories = <ResearchStory>[];
    final acceptedDrops = <PracticalDrop>[];
    var totalSpend = 0;
    var dedupedCount = 0;
    var prefilterDropped = 0;
    var shortTextSkipped = 0;
    var quarantinedCount = 0;
    var retryPendingCount = 0;
    var supportiveCount = 0;
    var consecutiveTransientErrors = 0;

    try {
      final discovery = await SourceDiscoveryAdapter(
        safeHttp: safeHttp,
        registry: registry,
        ncbiSpacing: _deps.ncbiSpacing ?? const Duration(milliseconds: 450),
        maxItemsPerSourceOverride: _deps.maxItemsPerSource,
      ).discoverAll(nowUtc: startedAt);

      for (final entry in discovery.sourceErrors.entries) {
        _err.writeln('SOURCE ERROR ${entry.key}: ${entry.value}');
      }
      for (final entry in discovery.sourceCounts.entries) {
        if (entry.value == 0 &&
            !discovery.sourceErrors.containsKey(entry.key)) {
          _out.writeln('SOURCE ZERO ${entry.key}: 0 items inside lookback.');
        }
      }

      final discoveredKeys = [
        for (final c in discovery.candidates) c.clusterKey,
      ];
      final seenBatch = await repo.findSeenUrlHashes(discoveredKeys);
      final retryBatch = await repo.findCandidateRetryCounts(discoveredKeys);
      final evaluatedThisRun = <String>{};
      for (final candidate in discovery.candidates) {
        if (seenBatch.contains(candidate.clusterKey)) {
          dedupedCount++;
          continue;
        }
        final preFindings = _rules.evaluateSourcePrefilter(
          sourceUrl: candidate.url,
          publishedOn: DateTime.tryParse(candidate.publishedOn),
          now: startedAt,
          maxAgeDays: sourceLookback[candidate.sourceId] ?? 10,
          trialStatus: candidate.trialStatus,
        );
        if (preFindings.isNotEmpty) {
          prefilterDropped++;
          if (!dryRun) {
            seenBatch.add(candidate.clusterKey);
            await _recordCandidateDecision(
              repo: repo,
              candidate: candidate,
              nowUtc: startedAt,
              status: 'dropped_prefilter',
              dropReason: preFindings.first.ruleId.name,
            );
          }
          continue;
        }

        final wordCount = countWords(candidate.sourceText);
        if (wordCount < 100) {
          shortTextSkipped++;
          _out.writeln(
            'SKIP short-source-text (${candidate.sourceId}, $wordCount words < 100): ${candidate.url}',
          );
          continue;
        }

        // Short-circuit Stage 3 triage calls when stream quotas are already full.
        if (acceptedStories.length >= 6 && acceptedDrops.length >= 4) {
          break;
        }
        if (candidate.stream == 'drop' && acceptedDrops.length >= 4) {
          continue;
        }
        if (candidate.stream != 'drop' && acceptedStories.length >= 6) {
          continue;
        }
        if (candidate.stream == 'supportive' && supportiveCount >= 2) {
          continue;
        }

        if (!evaluatedThisRun.add(candidate.clusterKey)) {
          dedupedCount++;
          continue;
        }

        final priorRetryCount = retryBatch[candidate.clusterKey] ?? 0;
        final groundedSourceText =
            (candidate.title.trim().isEmpty ||
                candidate.sourceText.contains(candidate.title))
            ? candidate.sourceText
            : '${candidate.title}\n${candidate.sourceText}';

        Future<void> handleRetryOrQuarantine({required String reason}) async {
          if (priorRetryCount == 0) {
            retryPendingCount++;
            if (!dryRun) {
              await _recordCandidateDecision(
                repo: repo,
                candidate: candidate,
                nowUtc: startedAt,
                status: 'retry_pending',
                retryCount: 1,
                recordSeen: false,
              );
            }
          } else {
            quarantinedCount++;
            if (!dryRun) {
              await _recordCandidateDecision(
                repo: repo,
                candidate: candidate,
                nowUtc: startedAt,
                status: 'quarantined',
                dropReason: reason,
                retryCount: priorRetryCount + 1,
              );
            }
          }
        }

        var currentStage = 'triage';
        try {
          // Stage 3: Triage with gemini-3.5-flash-lite.
          final triageRes = await gemini.callTextRole(
            runId: runId,
            stage: 'triage',
            modelId: 'gemini-3.5-flash-lite',
            systemInstruction: triagePrompt,
            prompt: jsonEncode({
              'stream': candidate.stream,
              'title': candidate.title,
              'url': candidate.url,
              'source_text': candidate.sourceText,
            }),
            maxOutputTokens: 1500,
            perCallCapMicroUsd: SpendCalculator.perCallTextHardStopMicroUsd,
          );
          totalSpend += triageRes.costMicroUsd;
          final triageJson = _parseJsonObject(triageRes.text);
          final triageAccepted =
              triageJson['keep'] == true || triageJson['accept'] == true;
          final isDrop =
              candidate.stream == 'drop' || triageJson['stream'] == 'drop';
          final effectiveStream = isDrop ? 'drop' : 'story';
          final rawStage = (triageJson['evidence_stage'] as String?)?.trim();
          final validTriageStage =
              isDrop ||
              (rawStage != null && _allowedEvidenceStages.contains(rawStage));
          if (!triageAccepted || !validTriageStage) {
            consecutiveTransientErrors = 0;
            final rawReason = (triageJson['drop_reason'] as String?)?.trim();
            final reason = (rawReason != null && rawReason.isNotEmpty)
                ? rawReason
                : (!triageAccepted
                      ? 'rejected_by_triage'
                      : 'invalid_or_missing_evidence_stage');
            _out.writeln(
              'DROP [triage] stream=$effectiveStream stage=${rawStage ?? 'null'} '
              'url=${candidate.url} reason=$reason',
            );
            if (triageAccepted) {
              await handleRetryOrQuarantine(reason: 'invalid_triage_stage');
              continue;
            }
            if (!dryRun) {
              await _recordCandidateDecision(
                repo: repo,
                candidate: candidate,
                nowUtc: startedAt,
                status: 'dropped_triage',
                dropReason: reason,
                retryCount: priorRetryCount,
              );
            }
            continue;
          }

          if (isDrop && acceptedDrops.length >= 4) {
            consecutiveTransientErrors = 0;
            continue;
          }
          final isSupportive =
              candidate.stream == 'supportive' ||
              triageJson['supportive_care'] == true;
          if (!isDrop &&
              (acceptedStories.length >= 6 ||
                  (isSupportive && supportiveCount >= 2))) {
            consecutiveTransientErrors = 0;
            continue;
          }

          // Stage 4: Draft with gemini-helium.
          currentStage = 'draft';
          final draftRes = await gemini.callTextRole(
            runId: runId,
            stage: 'draft',
            modelId: 'gemini-helium',
            systemInstruction: isDrop ? draftDropPrompt : draftStoryPrompt,
            prompt: jsonEncode({
              'title': candidate.title,
              'source_url': candidate.url,
              'source_text': candidate.sourceText,
              'evidence_stage': triageJson['evidence_stage'],
            }),
            maxOutputTokens: 8192,
            thinkingLevel: 'low',
            perCallCapMicroUsd: 75000,
          );
          totalSpend += draftRes.costMicroUsd;
          final draftJson = _parseJsonObject(draftRes.text);

          // Stage 5: Deterministic 82-rule gate before Stage 6 auditors.
          final itemId = candidate.clusterKey.substring(0, 12);
          List<RuleFinding> stage5Findings;
          ResearchStory? story;
          PracticalDrop? drop;
          if (isDrop) {
            drop = PracticalDrop(
              id: 'drop-$itemId',
              badge: (draftJson['badge'] as String? ?? '').trim(),
              headline: (draftJson['headline'] as String? ?? '').trim(),
              body: (draftJson['body'] as String? ?? '').trim(),
              skepticNote: (draftJson['skeptic_note'] as String? ?? '').trim(),
              sourceUrl: candidate.url,
              publishedDate: editionDate,
            );
            stage5Findings = _rules.evaluateDrop(
              drop,
              sourceText: groundedSourceText,
            );
          } else {
            final rawTakeaways =
                (draftJson['takeaways'] as List<Object?>? ?? const []);
            final rawGlossary =
                (draftJson['glossary'] as List<Object?>? ?? const []);
            final rawDraftStage = (draftJson['evidence_stage'] as String?)
                ?.trim();
            final rawTriageStage = (triageJson['evidence_stage'] as String?)
                ?.trim();
            final resolvedStage =
                (rawDraftStage != null && rawDraftStage.isNotEmpty)
                ? rawDraftStage
                : rawTriageStage;
            final validStage =
                resolvedStage != null &&
                _allowedEvidenceStages.contains(resolvedStage);
            story = ResearchStory(
              id: 'story-$itemId',
              badge: (draftJson['badge'] as String? ?? '').trim(),
              headline: (draftJson['headline'] as String? ?? '').trim(),
              whyItMatters: (draftJson['why_it_matters'] as String? ?? '')
                  .trim(),
              evidenceStage: validStage
                  ? EvidenceStage.fromWire(resolvedStage)
                  : EvidenceStage.phase2,
              takeaways: rawTakeaways
                  .whereType<Map<Object?, Object?>>()
                  .map(
                    (m) => StoryTakeaway.fromJson(Map<String, Object?>.from(m)),
                  )
                  .toList(growable: false),
              howItWorks: (draftJson['how_it_works'] as String? ?? '').trim(),
              whatsMissing: (draftJson['whats_missing'] as String? ?? '')
                  .trim(),
              sourceUrl: candidate.url,
              sourceCredit: candidate.sourceCredit,
              glossary: rawGlossary
                  .whereType<Map<Object?, Object?>>()
                  .map(
                    (m) => GlossaryEntry.fromJson(Map<String, Object?>.from(m)),
                  )
                  .toList(growable: false),
              topicTags:
                  (triageJson['topic_tags'] as List<Object?>? ?? const [])
                      .whereType<String>()
                      .toList(growable: false),
              supportiveCare: isSupportive,
              caregiverRelevant: isSupportive,
              publishedDate: editionDate,
            );
            stage5Findings = _rules.evaluateStory(
              story,
              sourceText: groundedSourceText,
            );
            if (!validStage) {
              stage5Findings = [
                RuleFinding(
                  ruleId: RuleId.requiredField,
                  field: 'evidence_stage',
                  message:
                      'Invalid or missing evidence_stage: "${resolvedStage ?? ""}".',
                ),
                ...stage5Findings,
              ];
            }
          }
          if (stage5Findings.isNotEmpty) {
            consecutiveTransientErrors = 0;
            _out.writeln(
              'REJECT stage=stage_5 rule=${stage5Findings.first.ruleId.name} '
              'url=${candidate.url} retry_count=$priorRetryCount '
              'findings=${jsonEncode(stage5Findings.map((f) => f.toString()).toList())}',
            );
            await handleRetryOrQuarantine(
              reason: stage5Findings.first.ruleId.name,
            );
            continue;
          }

          // Stage 6A: Isolated quote grounding audit (gemini-helium).
          currentStage = 'audit_grounding';
          final auditPayload = jsonEncode({
            'title': candidate.title,
            'source_text': groundedSourceText,
            'draft_json': isDrop ? drop!.toJson() : story!.toJson(),
          });
          final audit6ARes = await gemini.callTextRole(
            runId: runId,
            stage: 'audit_grounding',
            modelId: 'gemini-helium',
            systemInstruction: auditGroundingPrompt,
            prompt: auditPayload,
            maxOutputTokens: 8192,
            temperature: 0.0,
            thinkingLevel: 'low',
            perCallCapMicroUsd: SpendCalculator.perCallAuditorHardStopMicroUsd,
          );
          totalSpend += audit6ARes.costMicroUsd;
          final audit6AJson = _parseJsonObject(audit6ARes.text);

          // Stage 6B: Isolated clinical/anti-woo audit (gemini-4-neon, low thinking, no temperature).
          currentStage = 'audit_clinical_safety';
          final audit6BRes = await gemini.callTextRole(
            runId: runId,
            stage: 'audit_clinical_safety',
            modelId: 'gemini-4-neon',
            systemInstruction: auditSafetyPrompt,
            prompt: auditPayload,
            maxOutputTokens: 6144,
            thinkingLevel: 'low',
            perCallCapMicroUsd: SpendCalculator.perCallAuditorHardStopMicroUsd,
          );
          totalSpend += audit6BRes.costMicroUsd;
          final audit6BJson = _parseJsonObject(audit6BRes.text);

          final quotes =
              (audit6AJson['source_quotes'] as List<Object?>? ?? const [])
                  .whereType<Map<Object?, Object?>>()
                  .map((m) => (m['source_quote'] as String? ?? '').trim())
                  .where((q) => q.isNotEmpty)
                  .toList(growable: false);
          final postAuditFindings = _rules.evaluateInput(
            RuleInput(
              sourceText: groundedSourceText,
              sourceQuotes: quotes,
              auditor6APass: audit6AJson['pass'] == true,
              auditor6BPass: audit6BJson['pass'] == true,
              requireAuditor6AGrounding: true,
              requireAuditor6BScores: true,
              compositeScore: (audit6BJson['composite_score'] as num?)?.toInt(),
              evidenceStageScore: (audit6BJson['evidence_stage_score'] as num?)
                  ?.toInt(),
              constructiveHopeScore:
                  (audit6BJson['constructive_hope_score'] as num?)?.toInt(),
              clarityScore: (audit6BJson['clarity_score'] as num?)?.toInt(),
            ),
          );
          if (postAuditFindings.isNotEmpty) {
            consecutiveTransientErrors = 0;
            final failed6a =
                audit6AJson['pass'] != true ||
                quotes.isEmpty ||
                postAuditFindings.any(
                  (f) => f.ruleId == RuleId.verbatimQuoteUnmatched,
                );
            final failed6b =
                audit6BJson['pass'] != true ||
                postAuditFindings.any(
                  (f) =>
                      f.ruleId == RuleId.autonomousScoreGate ||
                      f.ruleId == RuleId.surrogateHopeCap,
                );
            final auditStageLabel = (failed6a && failed6b)
                ? 'stage_6a_6b'
                : (failed6a ? 'stage_6a' : 'stage_6b');
            _out.writeln(
              'REJECT stage=$auditStageLabel rule=${postAuditFindings.first.ruleId.name} '
              'url=${candidate.url} retry_count=$priorRetryCount '
              'findings_6a=${jsonEncode(audit6AJson['findings'] ?? const [])} '
              'findings_6b=${jsonEncode(audit6BJson['findings'] ?? const [])}',
            );
            await handleRetryOrQuarantine(
              reason: postAuditFindings.first.ruleId.name,
            );
            continue;
          }

          final surfaceEnvelope = isDrop
              ? _singleDropSurface(drop!)
              : _singleStorySurface(story!);
          final compiledEditionCheck = ChairsideSurfaceCompiler(catalog)
              .compileEdition(
                EditionPayload(
                  editionDate: editionDate,
                  publishedAt: startedAt,
                  summary: 'Validation check.',
                  stories: isDrop ? const [] : [story!],
                  drops: isDrop ? [drop!] : const [],
                  lifelines: const [],
                  resets: const [],
                  corrections: const [],
                ),
              );
          final surfaceFindings = catalog.validateEnvelopes([
            surfaceEnvelope,
            ...compiledEditionCheck,
          ]);
          if (surfaceFindings.isNotEmpty) {
            consecutiveTransientErrors = 0;
            _out.writeln(
              'REJECT stage=a2ui_surface rule=${surfaceFindings.first.ruleId.name} '
              'url=${candidate.url} retry_count=$priorRetryCount '
              'findings=${jsonEncode(surfaceFindings.map((f) => f.toString()).toList())}',
            );
            await handleRetryOrQuarantine(
              reason: surfaceFindings.first.ruleId.name,
            );
            continue;
          }

          if (!dryRun) {
            final quoteHashes = <String>[
              for (final q in quotes) await sha256Hex(utf8.encode(q)),
            ];
            final auditRecord = <String, Object?>{
              '6a': {
                'pass': audit6AJson['pass'],
                'findings': audit6AJson['findings'] ?? const [],
                'source_quote_sha256s': quoteHashes,
              },
              '6b': audit6BJson,
            };
            await _recordCandidateDecision(
              repo: repo,
              candidate: candidate,
              nowUtc: startedAt,
              status: 'accepted',
              retryCount: priorRetryCount,
            );
            await repo.upsertPublishedItem(
              itemId: isDrop ? drop!.id : story!.id,
              itemKind: isDrop ? 'drop' : 'story',
              editionDate: editionDate,
              itemJson: jsonEncode(isDrop ? drop!.toJson() : story!.toJson()),
              a2uiSurfaceJson: jsonEncode(surfaceEnvelope),
              auditJson: jsonEncode(auditRecord),
              status: 'active',
              nowUtc: startedAt,
            );
          }

          if (isDrop) {
            acceptedDrops.add(drop!);
            _out.writeln('ACCEPTED DROP JSON: ${jsonEncode(drop.toJson())}');
          } else {
            acceptedStories.add(story!);
            _out.writeln('ACCEPTED STORY JSON: ${jsonEncode(story.toJson())}');
            if (isSupportive) {
              supportiveCount++;
            }
          }
          consecutiveTransientErrors = 0;
        } on D1Exception {
          rethrow;
        } on SpendCapReachedException catch (e) {
          _err.writeln(
            'WARNING spend-cap-reached: $e; stopping candidate loop and publishing accepted items.',
          );
          break;
        } on GeminiContentBlockedException catch (e) {
          consecutiveTransientErrors = 0;
          quarantinedCount++;
          _out.writeln(
            'REJECT stage=${e.stage} rule=content_blocked_${e.stage} '
            'url=${candidate.url} retry_count=$priorRetryCount '
            'api_status=${e.apiStatus} message=${jsonEncode(e.sanitizedMessage)}',
          );
          if (!dryRun) {
            await _recordCandidateDecision(
              repo: repo,
              candidate: candidate,
              nowUtc: startedAt,
              status: 'quarantined',
              dropReason: 'content_blocked_${e.stage}',
              retryCount: priorRetryCount,
            );
          }
        } on GeminiIncompleteException catch (e) {
          totalSpend += e.costMicroUsd;
          consecutiveTransientErrors = 0;
          _out.writeln(
            'REJECT stage=${e.stage} rule=gemini_incomplete_${e.status} '
            'url=${candidate.url} retry_count=$priorRetryCount '
            'cost_micro_usd=${e.costMicroUsd}',
          );
          await handleRetryOrQuarantine(reason: 'gemini_incomplete_${e.stage}');
        } on FormatException catch (e) {
          consecutiveTransientErrors = 0;
          _out.writeln(
            'REJECT stage=$currentStage rule=json_format_exception '
            'url=${candidate.url} retry_count=$priorRetryCount '
            'detail=${jsonEncode(e.toString())}',
          );
          await handleRetryOrQuarantine(reason: 'Stage JSON parse failure: $e');
        } on GeminiTransientException catch (e) {
          consecutiveTransientErrors++;
          _err.writeln(
            'WARNING transient-gemini ($consecutiveTransientErrors/3) for ${candidate.url}: $e',
          );
          if (consecutiveTransientErrors >= 3) {
            _err.writeln(
              'WARNING transient-abort: 3 consecutive transient Gemini errors; aborting candidate loop.',
            );
            break;
          }
        } on GeminiConfigException catch (e) {
          _err.writeln(
            'ERROR gemini-config: $e; aborting run without recording seen_urls.',
          );
          await repo.recordPipelineRun(
            runId: runId,
            jobType: dryRun ? 'daily_edition_dry_run' : 'daily_edition',
            startedAtUtc: startedAt,
            finishedAtUtc: _clock().toUtc(),
            status: 'failed_gemini_config',
            counts: {
              'discovered': discovery.candidates.length,
              'deduped': dedupedCount,
              'prefilter_dropped': prefilterDropped,
              'short_text_skipped': shortTextSkipped,
              'retry_pending': retryPendingCount,
              'quarantined': quarantinedCount,
              'stories': acceptedStories.length,
              'drops': acceptedDrops.length,
              'status_code': e.statusCode,
            },
            geminiMicroUsd: totalSpend,
          );
          return 78;
        } catch (e) {
          if (e is StateError && e.message.contains('SpendBudgetGuard')) {
            rethrow;
          }
          consecutiveTransientErrors = 0;
          quarantinedCount++;
          _err.writeln('Quarantined candidate ${candidate.url}: $e');
          if (!dryRun) {
            await _recordCandidateDecision(
              repo: repo,
              candidate: candidate,
              nowUtc: startedAt,
              status: 'quarantined',
              dropReason: 'candidate_processing_error',
              retryCount: priorRetryCount,
            );
          }
        }
      }

      if (dryRun) {
        await repo.recordPipelineRun(
          runId: runId,
          jobType: 'daily_edition_dry_run',
          startedAtUtc: startedAt,
          finishedAtUtc: _clock().toUtc(),
          status: 'succeeded',
          counts: {
            'discovered': discovery.candidates.length,
            'deduped': dedupedCount,
            'prefilter_dropped': prefilterDropped,
            'short_text_skipped': shortTextSkipped,
            'retry_pending': retryPendingCount,
            'quarantined': quarantinedCount,
            'stories': acceptedStories.length,
            'drops': acceptedDrops.length,
            'source_errors': discovery.sourceErrors.length,
          },
          geminiMicroUsd: totalSpend,
        );
        for (final s in acceptedStories) {
          _out.writeln(
            'DRY-RUN STORY [${s.evidenceStage.wireValue}] ${s.headline} | ${s.sourceUrl}',
          );
        }
        for (final d in acceptedDrops) {
          _out.writeln('DRY-RUN DROP [drop] ${d.headline} | ${d.sourceUrl}');
        }
        _out.writeln(
          'Daily edition dry-run complete: ${acceptedStories.length} stories, '
          '${acceptedDrops.length} drops, deduped=$dedupedCount, '
          'short_text_skipped=$shortTextSkipped, '
          'retry_pending=$retryPendingCount, '
          'quarantined=$quarantinedCount, spend=$totalSpend micro_usd.',
        );
        return 0;
      }

      final payload = await _assembleEditionPayload(
        repo: repo,
        nowUtc: startedAt,
      );
      final deployResult = await _signPersistAndDeployEdition(
        repo: repo,
        payload: payload,
        signingPem: signingPem,
        cfAccountId: cfAccountId,
        cfToken: cfToken,
        nowUtc: startedAt,
        outEnvelopePath: outEnvelopePath,
      );
      await repo.purgeExpiredSourceText(startedAt);
      await repo.recordPipelineRun(
        runId: runId,
        jobType: 'daily_edition',
        startedAtUtc: startedAt,
        finishedAtUtc: _clock().toUtc(),
        status: 'succeeded',
        counts: {
          'discovered': discovery.candidates.length,
          'deduped': dedupedCount,
          'prefilter_dropped': prefilterDropped,
          'short_text_skipped': shortTextSkipped,
          'retry_pending': retryPendingCount,
          'quarantined': quarantinedCount,
          'stories': payload.stories.length,
          'drops': payload.drops.length,
          'source_errors': discovery.sourceErrors.length,
          'deployed_assets': deployResult.assetCount,
        },
        geminiMicroUsd: totalSpend,
      );

      _out.writeln(
        'Published edition ${payload.editionDate}: ${payload.stories.length} stories, '
        '${payload.drops.length} drops, deduped=$dedupedCount, '
        'retry_pending=$retryPendingCount, '
        'quarantined=$quarantinedCount, spend=$totalSpend micro_usd, '
        'deployed=${deployResult.scriptName} (${deployResult.assetCount} assets, '
        'observability=${deployResult.observabilityEnabled}).',
      );
      return 0;
    } finally {
      if (ownsHttp) {
        safeHttp.close();
      }
    }
  }

  Future<void> _recordCandidateDecision({
    required ChairsideD1Repository repo,
    required DiscoveredCandidate candidate,
    required DateTime nowUtc,
    required String status,
    String? dropReason,
    int retryCount = 0,
    bool recordSeen = true,
  }) async {
    if (recordSeen) {
      await repo.recordSeenUrl(
        urlHash: candidate.clusterKey,
        sourceId: candidate.sourceId,
        canonicalUrl: candidate.url,
        status: status,
        dropReason: dropReason,
        nowUtc: nowUtc,
      );
    }
    await repo.upsertCandidate(
      clusterKey: candidate.clusterKey,
      stream: candidate.stream,
      sourceId: candidate.sourceId,
      url: candidate.url,
      title: candidate.title,
      publishedOn: candidate.publishedOn,
      sourceText: candidate.sourceText,
      licenseTier: candidate.licenseTier,
      retryCount: retryCount,
      pipelineStatus: status,
      decisionAt: nowUtc,
    );
  }

  Future<EditionPayload> _assembleEditionPayload({
    required ChairsideD1Repository repo,
    required DateTime nowUtc,
    Map<String, ResetAudioAsset> extraAudioByReset = const {},
  }) async {
    final cutoffDay = DateTime.utc(
      nowUtc.year,
      nowUtc.month,
      nowUtc.day,
    ).subtract(const Duration(days: 14));
    final storedItems = await repo.listActivePublishedItems(
      sinceEditionDate: _isoDate(cutoffDay),
    );
    final stories = <ResearchStory>[];
    final drops = <PracticalDrop>[];
    final titleById = <String, String>{};
    for (final item in storedItems) {
      final decoded = jsonDecode(item.itemJson) as Map<String, Object?>;
      if (decoded['headline'] is String) {
        titleById[item.itemId] = decoded['headline']! as String;
      }
      final itemDate = DateTime.tryParse(item.editionDate);
      if (itemDate == null || itemDate.isBefore(cutoffDay)) {
        continue;
      }
      if (item.itemKind == 'story' &&
          (item.status == 'active' ||
              item.status == 'corrected' ||
              item.status == 'retracted') &&
          stories.length < 6) {
        final patched = Map<String, Object?>.from(decoded);
        patched.putIfAbsent('published_date', () => item.editionDate);
        if (item.status == 'retracted' || patched['retracted'] == true) {
          final note = (patched['correction_note'] as String?)?.trim();
          final notice = (note != null && note.isNotEmpty)
              ? note
              : 'This update has been retracted.';
          patched['retracted'] = true;
          patched['correction_note'] = notice;
          patched['why_it_matters'] = notice;
          patched['takeaways'] = const <Object?>[];
          patched['how_it_works'] = '';
          patched['whats_missing'] = '';
          patched['glossary'] = const <Object?>[];
        }
        stories.add(ResearchStory.fromJson(patched));
      } else if (item.itemKind == 'drop' &&
          (item.status == 'active' ||
              item.status == 'corrected' ||
              item.status == 'retracted') &&
          drops.length < 4) {
        final patched = Map<String, Object?>.from(decoded);
        patched.putIfAbsent('published_date', () => item.editionDate);
        if (item.status == 'retracted' || patched['retracted'] == true) {
          final note = (patched['correction_note'] as String?)?.trim();
          final notice = (note != null && note.isNotEmpty)
              ? note
              : 'This item has been retracted.';
          patched['retracted'] = true;
          patched['correction_note'] = notice;
          patched['body'] = notice;
          patched['skeptic_note'] = '';
        }
        drops.add(PracticalDrop.fromJson(patched));
      }
    }
    final lifelines = await repo.listLifelines();
    for (final lifeline in lifelines) {
      titleById.putIfAbsent(lifeline.id, () => lifeline.name);
    }
    final rawCorrections = await repo.listCorrections();
    final missingTitleIds = rawCorrections
        .where(
          (c) => c.targetTitle == null && !titleById.containsKey(c.targetId),
        )
        .map((c) => c.targetId)
        .toSet();
    if (missingTitleIds.isNotEmpty) {
      titleById.addAll(await repo.listPublishedHeadlinesById(missingTitleIds));
    }
    final corrections = rawCorrections
        .map(
          (c) => CorrectionEntry(
            id: c.id,
            targetId: c.targetId,
            actionKind: c.actionKind,
            publicNote: c.publicNote,
            createdAt: c.createdAt,
            targetTitle: c.targetTitle ?? titleById[c.targetId],
          ),
        )
        .toList(growable: false);
    final storedAudio = await repo.listAudioAssets()
      ..sort((a, b) {
        final cmp = b.uploadedAt.compareTo(a.uploadedAt);
        if (cmp != 0) return cmp;
        return a.clipId.compareTo(b.clipId);
      });
    final audioByReset = <String, ResetAudioAsset>{};
    for (final a in storedAudio) {
      audioByReset.putIfAbsent(a.resetId, a.toResetAudioAsset);
    }
    final resets = _loadResetSeeds()
        .map(
          (r) => GroundedReset(
            id: r.id,
            situation: r.situation,
            title: r.title,
            subtitle: r.subtitle,
            durationSeconds: r.durationSeconds,
            evidenceMechanism: r.evidenceMechanism,
            skepticNote: r.skepticNote,
            citationUrl: r.citationUrl,
            hapticPattern: r.hapticPattern,
            transcript: r.transcript,
            audio: extraAudioByReset[r.id] ?? audioByReset[r.id],
          ),
        )
        .toList(growable: false);

    final latest = await repo.getLatestEditionMetadata();
    var publishedAt = nowUtc.toUtc();
    if (latest != null) {
      final prior = DateTime.tryParse(latest.publishedAt)?.toUtc();
      if (prior != null && !publishedAt.isAfter(prior)) {
        publishedAt = prior.add(const Duration(seconds: 1));
      }
    }

    final catalog = ChairsideA2uiCatalog.fromJson(
      jsonDecode(
        File(p.join(repoRoot, 'config', 'chairside_a2ui_catalog.json'))
            .readAsStringSync(),
      ) as Map<String, Object?>,
    );
    final editionDate = _isoDate(publishedAt);
    final checkTime = EditionPayload.formatPacificTime(publishedAt);
    final activeStoryCount = stories.where((s) => !s.retracted).length;
    final newStoriesToday = stories
        .where(
          (s) =>
              !s.retracted && (s.publishedDate ?? editionDate) == editionDate,
        )
        .length;
    final newDropsToday = drops
        .where((d) => !d.retracted && d.publishedDate == editionDate)
        .length;
    final basePayload = EditionPayload(
      editionDate: editionDate,
      publishedAt: publishedAt,
      summary: stories.isEmpty
          ? 'Checked 17 sources at $checkTime: no active research dispatches in the current window; vetted lifelines and grounded resets are ready offline.'
          : (newStoriesToday == 0 && newDropsToday == 0)
          ? 'Checked 17 sources at $checkTime: no new qualifying studies today. Carrying forward $activeStoryCount verified update(s) from the past 14 days.'
          : 'Checked at $checkTime: $newStoriesToday new update(s) today, $activeStoryCount active in the 14-day window.',
      stories: stories,
      drops: drops,
      lifelines: lifelines,
      resets: resets,
      corrections: corrections,
    );
    final surfaces = ChairsideSurfaceCompiler(catalog)
        .compileEdition(basePayload);
    return EditionPayload(
      editionDate: basePayload.editionDate,
      publishedAt: basePayload.publishedAt,
      summary: basePayload.summary,
      stories: basePayload.stories,
      drops: basePayload.drops,
      lifelines: basePayload.lifelines,
      resets: basePayload.resets,
      corrections: basePayload.corrections,
      a2uiSurfaces: surfaces,
    );
  }

  Future<CfDeployResult> _signPersistAndDeployEdition({
    required ChairsideD1Repository repo,
    required EditionPayload payload,
    required String signingPem,
    required String cfAccountId,
    required String cfToken,
    required DateTime nowUtc,
    Directory? stagingDir,
    String? outEnvelopePath,
    List<
          ({
            String editionDate,
            String publishedAt,
            String keyId,
            String payloadSha256,
            String envelopeJson,
          })
        >
        updatedArchives =
        const [],
  }) async {
    final keySet = _loadKeySet();
    final signer = EditionSigner.fromPkcs8Pem(
      keyId: keySet.activeKeyId,
      pem: signingPem,
    );
    final envelope = await signer.signPayload(payload);
    final envelopeJson = jsonEncode(envelope.toJson());
    final rawEnvelopeBytes = Uint8List.fromList(utf8.encode(envelopeJson));

    // Self-verify fail-closed with anti-rollback watermark before staging or deploying.
    final latestBefore = await repo.getLatestEditionMetadata();
    final priorPublishedAt = latestBefore == null
        ? null
        : DateTime.tryParse(latestBefore.publishedAt)?.toUtc();
    await EditionVerifier(keySet: keySet).verifyAndDecode(
      rawEnvelopeBytes: rawEnvelopeBytes,
      lastAcceptedPublishedAt: priorPublishedAt,
    );

    final payloadBytes = base64Decode(envelope.payloadBase64);
    final payloadSha = await sha256Hex(payloadBytes);

    final ownsTemp = stagingDir == null;
    final tempDir =
        stagingDir ?? Directory.systemTemp.createTempSync('chairside-edition-');
    try {
      final latestFile = File(
        p.join(tempDir.path, 'edition', 'v1', 'latest.json'),
      );
      latestFile.parent.createSync(recursive: true);
      latestFile.writeAsStringSync(envelopeJson);

      final archiveDir = Directory(
        p.join(tempDir.path, 'edition', 'v1', 'archive'),
      )..createSync(recursive: true);
      for (final updated in updatedArchives) {
        if (updated.editionDate != payload.editionDate) {
          File(p.join(archiveDir.path, '${updated.editionDate}.json'))
              .writeAsStringSync(updated.envelopeJson);
        }
      }
      File(p.join(archiveDir.path, '${payload.editionDate}.json'))
          .writeAsStringSync(envelopeJson);

      final audioHashes = await repo.listAudioAssetHashes();
      final archiveHashes = await repo.listEditionAssetHashes();
      final preserved = <String, ({String hash, int size})>{
        for (final entry in audioHashes.entries)
          '/audio/v1/${entry.key}': entry.value,
        for (final entry in archiveHashes.entries)
          '/edition/v1/archive/${entry.key}.json': entry.value,
      };
      final deployer = _buildDeployer(accountId: cfAccountId, token: cfToken);
      final deployResult = await deployer.deployDirectory(
        scriptName: 'chairside-edition',
        assetsDir: tempDir.path,
        headersPath: p.join(repoRoot, 'edge', 'edition_headers'),
        preservedManifest: preserved,
        missingAssetFetcher: _safeFallbackFetcher(repo: repo),
      );

      // Persist edition rows only after Cloudflare deployment succeeds.
      for (final updated in updatedArchives) {
        if (updated.editionDate == payload.editionDate) continue;
        await repo.upsertEdition(
          editionDate: updated.editionDate,
          publishedAt: updated.publishedAt,
          keyId: updated.keyId,
          payloadSha256: updated.payloadSha256,
          envelopeJson: updated.envelopeJson,
        );
      }
      await repo.upsertEdition(
        editionDate: payload.editionDate,
        publishedAt: payload.publishedAt.toIso8601String(),
        keyId: envelope.keyId,
        payloadSha256: payloadSha,
        envelopeJson: envelopeJson,
      );
      if (outEnvelopePath != null && outEnvelopePath.trim().isNotEmpty) {
        final outFile = File(outEnvelopePath.trim());
        outFile.parent.createSync(recursive: true);
        outFile.writeAsStringSync(envelopeJson);
      }
      return deployResult;
    } finally {
      if (ownsTemp && tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    }
  }

  Future<Map<String, ({String hash, int size})>> _buildPreservedManifest({
    required ChairsideD1Repository repo,
    required Map<String, ({String hash, int size})> priorAudioHashes,
    required String deployRoot,
  }) async {
    final archiveHashes = await repo.listEditionAssetHashes();
    final preserved = <String, ({String hash, int size})>{
      for (final entry in priorAudioHashes.entries)
        '/audio/v1/${entry.key}': entry.value,
      for (final entry in archiveHashes.entries)
        '/edition/v1/archive/${entry.key}.json': entry.value,
    };
    final latest = await repo.getLatestEdition();
    if (latest != null) {
      final edDir = Directory(p.join(deployRoot, 'edition', 'v1', 'archive'))
        ..createSync(recursive: true);
      File(p.join(deployRoot, 'edition', 'v1', 'latest.json'))
          .writeAsStringSync(latest.envelopeJson);
      File(p.join(edDir.path, '${latest.editionDate}.json'))
          .writeAsStringSync(latest.envelopeJson);
    }
    return preserved;
  }

  static final RegExp _archiveAssetPathRegex = RegExp(
    r'^/edition/v1/archive/(\d{4}-\d{2}-\d{2})\.json$',
  );

  Future<List<int>?> Function(String assetPath, String hash)
  _safeFallbackFetcher({ChairsideD1Repository? repo}) {
    final safeHttp = _deps.safeHttp ?? SafeHttpClient();
    return (String assetPath, String hash) async {
      if (repo != null) {
        final match = _archiveAssetPathRegex.firstMatch(assetPath);
        if (match != null) {
          final ed = await repo.getEditionByDate(match.group(1)!);
          if (ed != null) {
            return utf8.encode(ed.envelopeJson);
          }
        }
      }
      final uri = Uri.parse('https://readchairside.com$assetPath');
      final resp = await safeHttp.getBytes(uri);
      if (resp.statusCode == 200) {
        return resp.bytes;
      }
      if (resp.statusCode == 404 || resp.statusCode == 410) {
        return null;
      }
      throw StateError(
        'Preserved asset fetch failed with HTTP ${resp.statusCode} for $assetPath.',
      );
    };
  }

  void _validateLocalAssetsOffline(SourceRegistry registry) {
    if (registry.sources.length != 17) {
      throw StateError(
        'Expected 17 discovery sources in config/sources.json, got ${registry.sources.length}.',
      );
    }
    for (final name in const [
      'triage.v1.md',
      'draft_story.v1.md',
      'draft_drop.v1.md',
      'draft_reset_script.v1.md',
      'audit_grounding.v1.md',
      'audit_clinical_safety.v1.md',
    ]) {
      _readPrompt(name);
    }
    _loadKeySet();
    _loadLifelineSeeds();
    _loadResetSeeds();
  }

  String _readPrompt(String filename) =>
      File(p.join(repoRoot, 'prompts', filename)).readAsStringSync();

  EditionKeySet _loadKeySet() {
    if (_deps.keySet != null) {
      return _deps.keySet!;
    }
    final json = jsonDecode(
      File(p.join(repoRoot, 'config', 'edition_keys.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    return EditionKeySet.fromJson(json);
  }

  List<LifelineProgram> _loadLifelineSeeds() {
    final json = jsonDecode(
      File(p.join(repoRoot, 'config', 'lifelines_seed.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    return (json['lifelines']! as List<Object?>)
        .map((e) => LifelineProgram.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
  }

  List<GroundedReset> _loadResetSeeds() =>
      (jsonDecode(
            File(p.join(repoRoot, 'config', 'resets_seed.json'))
                .readAsStringSync(),
          ) as List<Object?>)
          .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
          .toList(growable: false);

  D1Queryable? _buildD1OrNull() {
    if (_deps.d1 != null) {
      return _deps.d1;
    }
    final accountId = _env['CLOUDFLARE_ACCOUNT_ID'] ?? '';
    final databaseId = _env['CLOUDFLARE_D1_DATABASE_ID'] ?? '';
    final apiToken = _env['CLOUDFLARE_API_TOKEN'] ?? '';
    if (accountId.isEmpty || databaseId.isEmpty || apiToken.isEmpty) {
      return null;
    }
    return CloudflareD1Client(
      accountId: accountId,
      databaseId: databaseId,
      apiToken: apiToken,
    );
  }

  ({int dailyHardCap, int monthlyWarnThreshold, int monthlyHardCap})
  _resolveSpendCaps() {
    int parseEnv(String key, int fallback) {
      final raw = _env[key];
      if (raw == null || raw.trim().isEmpty) {
        return fallback;
      }
      final parsed = int.tryParse(raw.trim());
      if (parsed == null || parsed <= 0) {
        throw FormatException(
          'Invalid spend cap environment variable $key: expected a positive integer.',
        );
      }
      return parsed;
    }

    return (
      dailyHardCap: parseEnv(
        'GEMINI_DAILY_HARD_CAP_MICRO_USD',
        SpendCalculator.dailyHardStopMicroUsd,
      ),
      monthlyWarnThreshold: parseEnv(
        'GEMINI_MONTHLY_WARN_MICRO_USD',
        SpendCalculator.monthlyWarnMicroUsd,
      ),
      monthlyHardCap: parseEnv(
        'GEMINI_MONTHLY_HARD_CAP_MICRO_USD',
        SpendCalculator.monthlyHardStopMicroUsd,
      ),
    );
  }

  Map<String, int> _loadStageDailyCallCaps() {
    final file = File(p.join(repoRoot, 'config', 'ai_models.json'));
    if (!file.existsSync()) return const {};
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final roles = decoded['roles'] as Map<String, Object?>?;
    if (roles == null) return const {};
    final caps = <String, int>{};
    for (final entry in roles.entries) {
      final role = entry.value as Map<String, Object?>?;
      final cap = (role?['daily_call_cap'] as num?)?.toInt();
      if (cap != null && cap > 0) {
        caps[entry.key] = cap;
      }
    }
    return caps;
  }

  SpendBudgetGuard _buildBudgetGuard(
    D1Queryable d1, {
    bool isBootstrapDay = false,
  }) {
    final caps = _resolveSpendCaps();
    return SpendBudgetGuard(
      d1: d1,
      isBootstrapDay: isBootstrapDay,
      dailyHardCap: caps.dailyHardCap,
      monthlyWarnThreshold: caps.monthlyWarnThreshold,
      monthlyHardCap: caps.monthlyHardCap,
      stageDailyCallCaps: _loadStageDailyCallCaps(),
    );
  }

  GeminiPipelineClient _buildGeminiClient({
    required String apiKey,
    required SpendBudgetGuard guard,
  }) => GeminiPipelineClient(
    apiKey: apiKey,
    budgetGuard: guard,
    httpClient: _deps.geminiHttpClient,
    minSpacing: _deps.apiSpacing ?? const Duration(seconds: 6),
    clock: _clock,
    errorSink: _err,
  );

  CloudflareDirectDeployer _buildDeployer({
    required String accountId,
    required String token,
  }) => CloudflareDirectDeployer(
    accountId: accountId,
    apiToken: token,
    httpClient: _deps.cloudflareHttpClient,
    warningSink: _err,
  );

  Map<String, Object?> _parseJsonObject(String? rawText) {
    if (rawText == null || rawText.trim().isEmpty) {
      throw const FormatException('Model returned empty JSON text.');
    }
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Expected JSON object from model.');
    }
    return decoded;
  }

  Map<String, Object?> _singleStorySurface(ResearchStory story) => {
    'version': '1.0',
    'createSurface': {
      'surfaceId': story.id,
      'catalogId': ChairsideA2uiCatalog.catalogId,
      'components': [
        {
          'id': story.id,
          'component': 'StorySurface',
          'storyId': story.id,
          'badge': story.badge,
          'headline': story.headline,
          'whyItMatters': story.whyItMatters,
          'sourceUrl': story.sourceUrl,
        },
      ],
    },
  };

  Map<String, Object?> _singleDropSurface(PracticalDrop drop) => {
    'version': '1.0',
    'createSurface': {
      'surfaceId': drop.id,
      'catalogId': ChairsideA2uiCatalog.catalogId,
      'components': [
        {
          'id': drop.id,
          'component': 'StillUsCard',
          'variant': 'still_us',
          'title': drop.headline,
          'body': drop.body,
        },
      ],
    },
  };

  String _isoDate(DateTime utc) =>
      '${utc.year.toString().padLeft(4, '0')}-'
      '${utc.month.toString().padLeft(2, '0')}-'
      '${utc.day.toString().padLeft(2, '0')}';
}
