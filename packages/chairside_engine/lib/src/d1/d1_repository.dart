import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

import '../sources/source_registry.dart';
import 'd1_client.dart';

/// Aggregated UTC day and month Gemini spend totals read from D1.
final class SpendSummary {
  /// Creates a spend summary.
  const SpendSummary({
    required this.utcDay,
    required this.utcMonth,
    required this.dailyMicroUsd,
    required this.monthlyMicroUsd,
    required this.dailyCallCount,
    this.dailyTtsCallCount = 0,
  });

  /// UTC calendar day (`YYYY-MM-DD`).
  final String utcDay;

  /// UTC calendar month (`YYYY-MM`).
  final String utcMonth;

  /// Total settled plus reserved spend for [utcDay].
  final int dailyMicroUsd;

  /// Total settled plus reserved spend for [utcMonth].
  final int monthlyMicroUsd;

  /// Total ledger entries recorded for [utcDay].
  final int dailyCallCount;

  /// Total `tts_voice` ledger entries recorded for [utcDay].
  final int dailyTtsCallCount;
}

/// Stored metadata for a synthesized `.m4a` reset audio clip in D1.
final class StoredAudioAsset {
  /// Creates a stored audio asset record.
  const StoredAudioAsset({
    required this.clipId,
    required this.resetId,
    required this.version,
    required this.sha256,
    required this.filename,
    required this.bytes,
    required this.durationSeconds,
    required this.voiceId,
    required this.transcriptSha256,
    required this.uploadedAt,
  });

  /// Parses a D1 `audio_assets` row.
  factory StoredAudioAsset.fromRow(Map<String, Object?> row) =>
      StoredAudioAsset(
        clipId: row['clip_id']! as String,
        resetId: row['reset_id']! as String,
        version: (row['version']! as num).toInt(),
        sha256: row['sha256']! as String,
        filename: row['filename']! as String,
        bytes: (row['bytes']! as num).toInt(),
        durationSeconds: (row['duration_seconds']! as num).toInt(),
        voiceId: row['voice_id']! as String,
        transcriptSha256: row['transcript_sha256']! as String,
        uploadedAt: row['uploaded_at']! as String,
      );

  /// Unique clip identifier.
  final String clipId;

  /// Parent grounded reset ID.
  final String resetId;

  /// Monotonic clip version.
  final int version;

  /// 64-character lowercase SHA-256 hex digest.
  final String sha256;

  /// Content-addressed filename under `/audio/v1/`.
  final String filename;

  /// Encoded byte count.
  final int bytes;

  /// Rounded duration in seconds.
  final int durationSeconds;

  /// Gemini TTS voice label.
  final String voiceId;

  /// SHA-256 hex digest of the spoken transcript.
  final String transcriptSha256;

  /// ISO-8601 UTC upload timestamp.
  final String uploadedAt;

  /// Converts this record to a [ResetAudioAsset] for edition payloads.
  ResetAudioAsset toResetAudioAsset() => ResetAudioAsset(
    url: 'https://readchairside.com/audio/v1/$filename',
    sha256: sha256,
    bytes: bytes,
    durationSeconds: durationSeconds,
    voiceId: voiceId,
  );
}

/// Stored metadata for a published story or practical drop in D1.
final class StoredPublishedItem {
  /// Creates a stored published item.
  const StoredPublishedItem({
    required this.itemId,
    required this.itemKind,
    required this.editionDate,
    required this.itemJson,
    required this.a2uiSurfaceJson,
    required this.auditJson,
    required this.status,
    required this.updatedAt,
  });

  /// Parses a D1 `published_items` row.
  factory StoredPublishedItem.fromRow(Map<String, Object?> row) =>
      StoredPublishedItem(
        itemId: row['item_id']! as String,
        itemKind: row['item_kind']! as String,
        editionDate: row['edition_date']! as String,
        itemJson: row['item_json']! as String,
        a2uiSurfaceJson: row['a2ui_surface_json']! as String,
        auditJson: row['audit_json']! as String,
        status: row['status']! as String,
        updatedAt: row['updated_at']! as String,
      );

  /// Stable story or drop ID.
  final String itemId;

  /// Item kind (`story` or `drop`).
  final String itemKind;

  /// Calendar date (`YYYY-MM-DD`).
  final String editionDate;

  /// Serialized JSON object for the story or drop.
  final String itemJson;

  /// Serialized A2UI surface JSON.
  final String a2uiSurfaceJson;

  /// Serialized audit metadata JSON.
  final String auditJson;

  /// Publication status (`active`, `retracted`, `corrected`).
  final String status;

  /// ISO-8601 UTC update timestamp.
  final String updatedAt;
}

/// Stored signed edition row from D1 `editions`.
final class StoredEdition {
  /// Creates a stored edition record.
  const StoredEdition({
    required this.editionDate,
    required this.publishedAt,
    required this.keyId,
    required this.payloadSha256,
    required this.envelopeJson,
  });

  /// Parses a D1 `editions` row.
  factory StoredEdition.fromRow(Map<String, Object?> row) => StoredEdition(
    editionDate: row['edition_date']! as String,
    publishedAt: row['published_at']! as String,
    keyId: row['key_id']! as String,
    payloadSha256: row['payload_sha256']! as String,
    envelopeJson: row['envelope_json']! as String,
  );

  /// Edition calendar date (`YYYY-MM-DD`).
  final String editionDate;

  /// ISO-8601 UTC publication timestamp.
  final String publishedAt;

  /// Signing key ID from `config/edition_keys.json`.
  final String keyId;

  /// Lowercase hex SHA-256 of the raw payload JSON bytes.
  final String payloadSha256;

  /// Signed envelope JSON string.
  final String envelopeJson;
}

/// Typed D1 repository backing schema initialization, pipeline state, and ledgers.
final class ChairsideD1Repository {
  /// Creates a repository backed by [d1].
  const ChairsideD1Repository(this.d1);

  /// Underlying D1 query runner.
  final D1Queryable d1;

  /// Checks live D1 connectivity via `SELECT 1 AS ok`.
  Future<bool> ping() async {
    final rows = await d1.query('SELECT 1 AS ok');
    return rows.isNotEmpty;
  }

  /// Ensures tables exist for read-only dry-runs without mutating seeded lifelines or corrections.
  Future<void> ensureTablesForDryRun({required String repoRoot}) async {
    try {
      await d1.query('SELECT 1 FROM ai_spend_ledger LIMIT 1');
      await d1.query('SELECT 1 FROM seen_urls LIMIT 1');
      await d1.query('SELECT 1 FROM pipeline_runs LIMIT 1');
      return;
    } on D1Exception {
      final sqlText = File(
        p.join(repoRoot, 'migrations', '0001_initial_d1.sql'),
      ).readAsStringSync();
      for (final raw in sqlText.split(';')) {
        final stmt = raw.trim();
        if (stmt.isEmpty) {
          continue;
        }
        await d1.query(stmt);
      }
    }
  }

  /// Applies idempotent schema and seeds default lifelines and corrections from [repoRoot].
  Future<void> ensureSchemaAndSeeds({
    required String repoRoot,
    DateTime? nowUtc,
  }) => ensureSchemaAndSeedsFromPaths(
    migrationSqlPath: p.join(repoRoot, 'migrations', '0001_initial_d1.sql'),
    lifelinesSeedPath: p.join(repoRoot, 'config', 'lifelines_seed.json'),
    correctionsSeedPath: p.join(repoRoot, 'config', 'corrections.json'),
    nowUtc: nowUtc,
  );

  /// Applies idempotent SQL statements and seeds default lifelines from explicit paths.
  Future<void> ensureSchemaAndSeedsFromPaths({
    required String migrationSqlPath,
    required String lifelinesSeedPath,
    String? correctionsSeedPath,
    DateTime? nowUtc,
  }) async {
    final sqlText = File(migrationSqlPath).readAsStringSync();
    for (final raw in sqlText.split(';')) {
      final stmt = raw.trim();
      if (stmt.isEmpty) {
        continue;
      }
      await d1.query(stmt);
    }

    await d1.query(
      'CREATE TABLE IF NOT EXISTS audio_asset_hashes ('
      'filename TEXT PRIMARY KEY, '
      'blake3_hash TEXT NOT NULL, '
      'bytes INTEGER NOT NULL, '
      'sha256 TEXT NOT NULL, '
      'updated_at TEXT NOT NULL)',
    );

    try {
      await d1.query('ALTER TABLE lifelines ADD COLUMN retired_at TEXT');
    } on D1Exception catch (e) {
      final msg = e.message.toLowerCase();
      if (!msg.contains('duplicate column')) {
        // Ignore already-migrated databases whose D1 REST error omits text only
        // when the column check succeeds right below.
        final probe = await d1.query('PRAGMA table_info(lifelines)');
        final hasCol = probe.any((r) => r['name'] == 'retired_at');
        if (!hasCol) {
          rethrow;
        }
      }
    }

    try {
      await d1.query(
        'ALTER TABLE corrections_ledger ADD COLUMN target_title TEXT',
      );
    } on D1Exception catch (e) {
      final msg = e.message.toLowerCase();
      if (!msg.contains('duplicate column')) {
        final probe = await d1.query('PRAGMA table_info(corrections_ledger)');
        final hasCol = probe.any((r) => r['name'] == 'target_title');
        if (!hasCol) {
          rethrow;
        }
      }
    }

    await d1.query(
      "DELETE FROM lifelines WHERE id IN ('lazarex-cancer-foundation', 'pan-foundation')",
    );

    final seedJson = jsonDecode(
      File(lifelinesSeedPath).readAsStringSync(),
    ) as Map<String, Object?>;
    final closedRegex = seedJson['closed_grant_regex'] as String?;
    final closedRegexJson = closedRegex == null
        ? null
        : jsonEncode([closedRegex]);
    final timestamp = (nowUtc ?? DateTime.now()).toUtc().toIso8601String();
    final items = seedJson['lifelines']! as List<Object?>;
    for (final raw in items) {
      final item = LifelineProgram.fromJson(raw! as Map<String, Object?>);
      await d1.query(
        'INSERT INTO lifelines '
        '(id, name, category, kids_only, tagline, what_it_actually_is, who_really_qualifies, the_catch, apply_minutes, url, closed_regex_json, live_status, status_note, consecutive_fetch_failures, last_checked_at, retired_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, NULL) '
        'ON CONFLICT(id) DO UPDATE SET '
        'name = excluded.name, '
        'category = excluded.category, '
        'kids_only = excluded.kids_only, '
        'tagline = excluded.tagline, '
        'what_it_actually_is = excluded.what_it_actually_is, '
        'who_really_qualifies = excluded.who_really_qualifies, '
        'the_catch = excluded.the_catch, '
        'apply_minutes = excluded.apply_minutes, '
        'url = excluded.url, '
        'closed_regex_json = excluded.closed_regex_json, '
        "live_status = CASE WHEN excluded.id IN ('healthwell-foundation', 'totalassist') THEN 'verify_on_site' ELSE lifelines.live_status END, "
        "status_note = CASE WHEN excluded.id IN ('healthwell-foundation', 'totalassist') THEN excluded.status_note ELSE lifelines.status_note END "
        'WHERE lifelines.retired_at IS NULL',
        [
          item.id,
          item.name,
          item.category,
          item.kidsOnly ? 1 : 0,
          item.tagline,
          item.whatItActuallyIs,
          item.whoReallyQualifies,
          item.theCatch,
          item.applyMinutes,
          item.url,
          closedRegexJson,
          item.liveStatus.wireValue,
          item.statusNote,
          timestamp,
        ],
      );
    }

    if (correctionsSeedPath != null) {
      final corrFile = File(correctionsSeedPath);
      if (corrFile.existsSync()) {
        final decoded =
            jsonDecode(corrFile.readAsStringSync()) as Map<String, Object?>;
        final entries = decoded['entries'] as List<Object?>? ?? const [];
        for (final raw in entries) {
          final entry = CorrectionEntry.fromJson(raw! as Map<String, Object?>);
          await insertCorrection(entry);
        }
      }
    }
  }

  /// Queries settled plus reserved spend totals for the current UTC day and month.
  Future<SpendSummary> querySpendSummary(DateTime nowUtc) async {
    final utc = nowUtc.toUtc();
    final utcMonth =
        '${utc.year.toString().padLeft(4, '0')}-${utc.month.toString().padLeft(2, '0')}';
    final utcDay = '$utcMonth-${utc.day.toString().padLeft(2, '0')}';
    final rows = await d1.query(
      'SELECT '
      "COALESCE(SUM(CASE WHEN utc_day = ? THEN CASE WHEN status = 'reserved' THEN reserved_micro_usd ELSE cost_micro_usd END ELSE 0 END), 0) AS daily_total, "
      "COALESCE(SUM(CASE WHEN utc_month = ? THEN CASE WHEN status = 'reserved' THEN reserved_micro_usd ELSE cost_micro_usd END ELSE 0 END), 0) AS monthly_total, "
      'COALESCE(SUM(CASE WHEN utc_day = ? THEN 1 ELSE 0 END), 0) AS daily_calls, '
      "COALESCE(SUM(CASE WHEN utc_day = ? AND stage = 'tts_voice' THEN 1 ELSE 0 END), 0) AS daily_tts_calls "
      'FROM ai_spend_ledger WHERE utc_month = ?',
      [utcDay, utcMonth, utcDay, utcDay, utcMonth],
    );
    final row = rows.isEmpty ? const <String, Object?>{} : rows.first;
    return SpendSummary(
      utcDay: utcDay,
      utcMonth: utcMonth,
      dailyMicroUsd: (row['daily_total'] as num?)?.toInt() ?? 0,
      monthlyMicroUsd: (row['monthly_total'] as num?)?.toInt() ?? 0,
      dailyCallCount: (row['daily_calls'] as num?)?.toInt() ?? 0,
      dailyTtsCallCount: (row['daily_tts_calls'] as num?)?.toInt() ?? 0,
    );
  }

  /// Lists all non-retired lifelines stored in D1.
  Future<List<LifelineProgram>> listLifelines() async {
    final rows = await d1.query(
      'SELECT id, name, category, kids_only, tagline, what_it_actually_is, '
      'who_really_qualifies, the_catch, apply_minutes, url, live_status, status_note '
      'FROM lifelines WHERE retired_at IS NULL ORDER BY id',
    );
    return rows
        .map(
          (row) => LifelineProgram(
            id: row['id']! as String,
            name: row['name']! as String,
            category: row['category']! as String,
            kidsOnly: ((row['kids_only'] as num?)?.toInt() ?? 0) != 0,
            tagline: row['tagline']! as String,
            whatItActuallyIs: row['what_it_actually_is']! as String,
            whoReallyQualifies: row['who_really_qualifies']! as String,
            theCatch: row['the_catch']! as String,
            applyMinutes: (row['apply_minutes']! as num).toInt(),
            url: row['url']! as String,
            liveStatus: LifelineLiveStatus.fromWire(
              row['live_status'] as String?,
            ),
            statusNote: row['status_note'] as String? ?? '',
          ),
        )
        .toList(growable: false);
  }

  /// Returns active (non-retired) and total seeded lifeline row counts.
  Future<({int active, int total})> countLifelines() async {
    final rows = await d1.query(
      'SELECT COUNT(*) AS total_count, '
      'COALESCE(SUM(CASE WHEN retired_at IS NULL THEN 1 ELSE 0 END), 0) AS active_count '
      'FROM lifelines',
    );
    if (rows.isEmpty) {
      return (active: 0, total: 0);
    }
    final row = rows.first;
    return (
      active: (row['active_count'] as num?)?.toInt() ?? 0,
      total: (row['total_count'] as num?)?.toInt() ?? 0,
    );
  }

  /// Reads prior consecutive fetch failure counts keyed by active lifeline ID.
  Future<Map<String, int>> listLifelineFailureCounts() async {
    final rows = await d1.query(
      'SELECT id, consecutive_fetch_failures FROM lifelines WHERE retired_at IS NULL',
    );
    return {
      for (final row in rows)
        row['id']! as String:
            (row['consecutive_fetch_failures'] as num?)?.toInt() ?? 0,
    };
  }

  /// Persists the watchdog probe result for a single active lifeline row.
  Future<void> updateLifelineProbe(
    WatchdogProbeResult result,
    DateTime checkedAtUtc,
  ) async {
    await d1.query(
      'UPDATE lifelines SET live_status = ?, status_note = ?, '
      'consecutive_fetch_failures = ?, last_checked_at = ? '
      'WHERE id = ? AND retired_at IS NULL',
      [
        result.status.wireValue,
        result.statusNote,
        result.consecutiveFetchFailures,
        checkedAtUtc.toUtc().toIso8601String(),
        result.lifelineId,
      ],
    );
  }

  /// Marks a known lifeline as paused/retired following an owner override.
  Future<void> retireLifeline(String id, String note, DateTime nowUtc) async {
    final existing = await d1.query('SELECT id FROM lifelines WHERE id = ?', [
      id,
    ]);
    if (existing.isEmpty) {
      throw StateError('Unknown lifeline ID: $id');
    }
    final ts = nowUtc.toUtc().toIso8601String();
    await d1.query(
      'UPDATE lifelines SET live_status = ?, status_note = ?, retired_at = ?, last_checked_at = ? WHERE id = ?',
      [LifelineLiveStatus.paused.wireValue, note, ts, ts, id],
    );
  }

  /// Returns whether [urlHash] already exists in `seen_urls`.
  Future<bool> isUrlSeen(String urlHash) async {
    final rows = await d1.query(
      'SELECT url_hash FROM seen_urls WHERE url_hash = ?',
      [urlHash],
    );
    return rows.isNotEmpty;
  }

  /// Records a discovered or dropped URL inside `seen_urls`.
  Future<void> recordSeenUrl({
    required String urlHash,
    required String sourceId,
    required String canonicalUrl,
    required String status,
    String? dropReason,
    required DateTime nowUtc,
  }) async {
    await d1.query(
      'INSERT OR REPLACE INTO seen_urls '
      '(url_hash, source_id, canonical_url, first_seen_at, status, drop_reason) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [
        urlHash,
        sourceId,
        canonicalUrl,
        nowUtc.toUtc().toIso8601String(),
        status,
        dropReason,
      ],
    );
  }

  /// Returns the stored retry count for [clusterKey], or `0` if absent.
  Future<int> getCandidateRetryCount(String clusterKey) async {
    final rows = await d1.query(
      'SELECT retry_count FROM candidates WHERE cluster_key = ?',
      [clusterKey],
    );
    if (rows.isEmpty) {
      return 0;
    }
    return (rows.first['retry_count'] as num?)?.toInt() ?? 0;
  }

  /// Inserts or updates a candidate record in `candidates`.
  Future<void> upsertCandidate({
    required String clusterKey,
    required String stream,
    required String sourceId,
    required String url,
    required String title,
    required String publishedOn,
    required String? sourceText,
    required String licenseTier,
    int retryCount = 0,
    required String pipelineStatus,
    required DateTime? decisionAt,
  }) async {
    await d1.query(
      'INSERT OR REPLACE INTO candidates '
      '(cluster_key, stream, source_id, url, title, published_on, source_text, license_tier, retry_count, pipeline_status, decision_at, source_text_purged_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)',
      [
        clusterKey,
        stream,
        sourceId,
        url,
        title,
        publishedOn,
        sourceText,
        licenseTier,
        retryCount,
        pipelineStatus,
        decisionAt?.toUtc().toIso8601String(),
      ],
    );
  }

  /// Inserts or updates a published story or drop in `published_items`.
  Future<void> upsertPublishedItem({
    required String itemId,
    required String itemKind,
    required String editionDate,
    required String itemJson,
    required String a2uiSurfaceJson,
    required String auditJson,
    required String status,
    required DateTime nowUtc,
  }) async {
    await d1.query(
      'INSERT OR REPLACE INTO published_items '
      '(item_id, item_kind, edition_date, item_json, a2ui_surface_json, audit_json, status, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        itemId,
        itemKind,
        editionDate,
        itemJson,
        a2uiSurfaceJson,
        auditJson,
        status,
        nowUtc.toUtc().toIso8601String(),
      ],
    );
  }

  /// Lists all active, corrected, or retracted published items.
  Future<List<StoredPublishedItem>> listActivePublishedItems() async {
    final rows = await d1.query(
      'SELECT item_id, item_kind, edition_date, item_json, a2ui_surface_json, '
      'audit_json, status, updated_at FROM published_items ORDER BY edition_date DESC, item_id ASC',
    );
    return rows.map(StoredPublishedItem.fromRow).toList(growable: false);
  }

  /// Looks up a single published item by [itemId].
  Future<StoredPublishedItem?> getPublishedItem(String itemId) async {
    final rows = await d1.query(
      'SELECT item_id, item_kind, edition_date, item_json, a2ui_surface_json, '
      'audit_json, status, updated_at FROM published_items WHERE item_id = ?',
      [itemId],
    );
    if (rows.isEmpty) {
      return null;
    }
    return StoredPublishedItem.fromRow(rows.first);
  }

  /// Updates a stored story or drop JSON and status, stripping body fields when retracted.
  Future<void> updatePublishedItemStatus({
    required String itemId,
    required bool retracted,
    required String note,
    required DateTime nowUtc,
  }) async {
    final existing = await getPublishedItem(itemId);
    if (existing == null) {
      throw StateError('Published item not found in D1: $itemId');
    }
    final decoded = jsonDecode(existing.itemJson) as Map<String, Object?>;
    decoded['retracted'] = retracted;
    decoded['correction_note'] = note;
    if (retracted) {
      if (existing.itemKind == 'drop') {
        decoded['body'] = note;
        decoded['skeptic_note'] = '';
      } else {
        decoded['why_it_matters'] = note;
        decoded['takeaways'] = const <Object?>[];
        decoded['how_it_works'] = '';
        decoded['whats_missing'] = '';
        decoded['glossary'] = const <Object?>[];
      }
    }
    final nextStatus = retracted ? 'retracted' : 'corrected';
    await d1.query(
      'UPDATE published_items SET item_json = ?, status = ?, updated_at = ? WHERE item_id = ?',
      [
        jsonEncode(decoded),
        nextStatus,
        nowUtc.toUtc().toIso8601String(),
        itemId,
      ],
    );
  }

  /// Alias for [updatePublishedItemStatus] kept for existing callers.
  Future<void> updatePublishedStoryStatus({
    required String itemId,
    required bool retracted,
    required String note,
    required DateTime nowUtc,
  }) => updatePublishedItemStatus(
    itemId: itemId,
    retracted: retracted,
    note: note,
    nowUtc: nowUtc,
  );

  /// Appends a correction or retraction record to `corrections_ledger`.
  Future<void> insertCorrection(CorrectionEntry entry) async {
    await d1.query(
      'INSERT OR REPLACE INTO corrections_ledger '
      '(id, target_id, target_title, action_kind, public_note, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [
        entry.id,
        entry.targetId,
        entry.targetTitle,
        entry.actionKind,
        entry.publicNote,
        entry.createdAt,
      ],
    );
  }

  /// Lists all public corrections ordered newest first.
  Future<List<CorrectionEntry>> listCorrections() async {
    final rows = await d1.query(
      'SELECT id, target_id, target_title, action_kind, public_note, created_at '
      'FROM corrections_ledger ORDER BY created_at DESC, id DESC',
    );
    return rows.map(CorrectionEntry.fromJson).toList(growable: false);
  }

  /// Lists all uploaded audio assets stored in D1.
  Future<List<StoredAudioAsset>> listAudioAssets() async {
    final rows = await d1.query(
      'SELECT clip_id, reset_id, version, sha256, filename, bytes, '
      'duration_seconds, voice_id, transcript_sha256, uploaded_at '
      'FROM audio_assets ORDER BY uploaded_at DESC, clip_id ASC',
    );
    return rows.map(StoredAudioAsset.fromRow).toList(growable: false);
  }

  /// Inserts or replaces an uploaded audio asset record.
  Future<void> upsertAudioAsset({
    required String clipId,
    required String resetId,
    required int version,
    required String sha256,
    required String filename,
    required int bytes,
    required int durationSeconds,
    required String voiceId,
    required String transcriptSha256,
    required DateTime uploadedAtUtc,
  }) async {
    await d1.query(
      'INSERT OR REPLACE INTO audio_assets '
      '(clip_id, reset_id, version, sha256, filename, bytes, duration_seconds, voice_id, transcript_sha256, uploaded_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        clipId,
        resetId,
        version,
        sha256,
        filename,
        bytes,
        durationSeconds,
        voiceId,
        transcriptSha256,
        uploadedAtUtc.toUtc().toIso8601String(),
      ],
    );
  }

  /// Reads stored BLAKE3 digests keyed by filename for preserved manifest builds.
  Future<Map<String, ({String hash, int size})>> listAudioAssetHashes() async {
    final rows = await d1.query(
      'SELECT filename, blake3_hash, bytes FROM audio_asset_hashes',
    );
    return {
      for (final row in rows)
        row['filename']! as String: (
          hash: row['blake3_hash']! as String,
          size: (row['bytes']! as num).toInt(),
        ),
    };
  }

  /// Stores the BLAKE3 digest and byte size of an uploaded audio file.
  Future<void> upsertAudioAssetHash({
    required String filename,
    required String blake3Hash,
    required int bytes,
    required String sha256,
    required DateTime updatedAtUtc,
  }) async {
    await d1.query(
      'INSERT OR REPLACE INTO audio_asset_hashes '
      '(filename, blake3_hash, bytes, sha256, updated_at) '
      'VALUES (?, ?, ?, ?, ?)',
      [
        filename,
        blake3Hash,
        bytes,
        sha256,
        updatedAtUtc.toUtc().toIso8601String(),
      ],
    );
  }

  /// Reads the most recently published signed edition, if any.
  Future<StoredEdition?> getLatestEdition() async {
    final rows = await d1.query(
      'SELECT edition_date, published_at, key_id, payload_sha256, envelope_json '
      'FROM editions ORDER BY published_at DESC LIMIT 1',
    );
    if (rows.isEmpty) {
      return null;
    }
    return StoredEdition.fromRow(rows.first);
  }

  /// Lists all archived editions stored in D1.
  Future<List<StoredEdition>> listAllEditions() async {
    final rows = await d1.query(
      'SELECT edition_date, published_at, key_id, payload_sha256, envelope_json '
      'FROM editions ORDER BY edition_date DESC',
    );
    return rows.map(StoredEdition.fromRow).toList(growable: false);
  }

  /// Inserts or replaces a signed edition record in D1.
  Future<void> upsertEdition({
    required String editionDate,
    required String publishedAt,
    required String keyId,
    required String payloadSha256,
    required String envelopeJson,
  }) async {
    await d1.query(
      'INSERT OR REPLACE INTO editions '
      '(edition_date, published_at, key_id, payload_sha256, envelope_json) '
      'VALUES (?, ?, ?, ?, ?)',
      [editionDate, publishedAt, keyId, payloadSha256, envelopeJson],
    );
  }

  /// Records a pipeline run summary row inside `pipeline_runs`.
  Future<void> recordPipelineRun({
    required String runId,
    required String jobType,
    required DateTime startedAtUtc,
    DateTime? finishedAtUtc,
    required String status,
    required Map<String, Object?> counts,
    int geminiMicroUsd = 0,
    String? errorSummary,
  }) async {
    await d1.query(
      'INSERT OR REPLACE INTO pipeline_runs '
      '(run_id, job_type, started_at, finished_at, status, counts_json, gemini_micro_usd, error_summary) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        runId,
        jobType,
        startedAtUtc.toUtc().toIso8601String(),
        finishedAtUtc?.toUtc().toIso8601String(),
        status,
        jsonEncode(counts),
        geminiMicroUsd,
        errorSummary,
      ],
    );
  }

  /// Purges non-public-domain `source_text` rows older than 14 days.
  Future<void> purgeExpiredSourceText(DateTime nowUtc) async {
    final cutoff = nowUtc
        .toUtc()
        .subtract(const Duration(days: 14))
        .toIso8601String();
    await d1.query(
      'UPDATE candidates SET source_text = NULL, source_text_purged_at = ? '
      "WHERE license_tier != 'public_domain' AND source_text IS NOT NULL AND decision_at < ?",
      [nowUtc.toUtc().toIso8601String(), cutoff],
    );
  }
}
