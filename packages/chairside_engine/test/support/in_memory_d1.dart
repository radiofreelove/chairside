import 'package:chairside_engine/chairside_engine.dart';

/// In-memory fake implementing [D1Queryable] for all 9 schema tables plus audio hashes.
final class InMemoryD1Database implements D1Queryable {
  /// All SQL statements executed against this fake database.
  final List<String> executedSql = [];

  /// Whether queries should fail closed with [D1Exception].
  bool fail = false;

  /// `seen_urls` keyed by `url_hash`.
  final Map<String, Map<String, Object?>> seenUrls = {};

  /// `candidates` keyed by `cluster_key`.
  final Map<String, Map<String, Object?>> candidates = {};

  /// `lifelines` keyed by `id`.
  final Map<String, Map<String, Object?>> lifelines = {};

  /// `published_items` keyed by `item_id`.
  final Map<String, Map<String, Object?>> publishedItems = {};

  /// `audio_assets` keyed by `clip_id`.
  final Map<String, Map<String, Object?>> audioAssets = {};

  /// `audio_asset_hashes` keyed by `filename`.
  final Map<String, Map<String, Object?>> audioAssetHashes = {};

  /// `edition_asset_hashes` keyed by `edition_date`.
  final Map<String, Map<String, Object?>> editionAssetHashes = {};

  /// `seed_meta` keyed by `seed_key`.
  final Map<String, Map<String, Object?>> seedMeta = {};

  /// `corrections_ledger` keyed by `id`.
  final Map<String, Map<String, Object?>> corrections = {};

  /// `editions` keyed by `edition_date`.
  final Map<String, Map<String, Object?>> editions = {};

  /// `ai_spend_ledger` rows.
  final List<Map<String, Object?>> spendLedger = [];

  /// `pipeline_runs` keyed by `run_id`.
  final Map<String, Map<String, Object?>> pipelineRuns = {};

  int _nextSpendId = 1;

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> params = const [],
  ]) async {
    executedSql.add(sql);
    if (fail) {
      throw const D1Exception('D1 offline');
    }
    final normalized = sql.replaceAll(RegExp(r'\s+'), ' ').trim();
    final upper = normalized.toUpperCase();

    if (upper.startsWith('CREATE TABLE') ||
        upper.startsWith('CREATE INDEX') ||
        upper.startsWith('ALTER TABLE LIFELINES ADD COLUMN RETIRED_AT') ||
        upper.startsWith(
          'ALTER TABLE CORRECTIONS_LEDGER ADD COLUMN TARGET_TITLE',
        )) {
      return const [];
    }
    if (upper.startsWith('PRAGMA TABLE_INFO(LIFELINES)')) {
      return [
        {'name': 'id'},
        {'name': 'retired_at'},
      ];
    }
    if (upper.startsWith('PRAGMA TABLE_INFO(CORRECTIONS_LEDGER)')) {
      return [
        {'name': 'id'},
        {'name': 'target_title'},
      ];
    }
    if (normalized ==
        'SELECT sha256, row_count FROM seed_meta WHERE seed_key = ?') {
      final row = seedMeta[params[0]! as String];
      return row == null ? const [] : [Map<String, Object?>.from(row)];
    }
    if (upper.startsWith('INSERT OR REPLACE INTO SEED_META')) {
      final key = params[0]! as String;
      seedMeta[key] = {
        'seed_key': key,
        'sha256': params[1],
        'row_count': params[2],
        'updated_at': params[3],
      };
      return const [];
    }
    if (normalized ==
        'SELECT COUNT(*) AS total_count FROM corrections_ledger') {
      return [
        {'total_count': corrections.length},
      ];
    }
    if (normalized == 'SELECT 1 AS ok') {
      return [
        {'ok': 1},
      ];
    }
    if (normalized == 'SELECT 1 FROM ai_spend_ledger LIMIT 1' ||
        normalized == 'SELECT 1 FROM seen_urls LIMIT 1' ||
        normalized == 'SELECT 1 FROM pipeline_runs LIMIT 1') {
      return const [];
    }
    if (normalized.contains('FROM ai_spend_ledger WHERE utc_month = ?') &&
        !upper.startsWith('INSERT INTO AI_SPEND_LEDGER')) {
      final utcDay = params[0]! as String;
      final utcMonth = params[1]! as String;
      var daily = 0;
      var monthly = 0;
      var calls = 0;
      var ttsCalls = 0;
      for (final row in spendLedger) {
        if (row['utc_month'] == utcMonth) {
          final amount = row['status'] == 'reserved'
              ? (row['reserved_micro_usd']! as int)
              : (row['cost_micro_usd']! as int);
          monthly += amount;
          if (row['utc_day'] == utcDay) {
            daily += amount;
            calls++;
            if (row['stage'] == 'tts_voice') {
              ttsCalls++;
            }
          }
        }
      }
      return [
        {
          'daily_total': daily,
          'monthly_total': monthly,
          'daily_calls': calls,
          'daily_tts_calls': ttsCalls,
        },
      ];
    }
    if (upper.startsWith('INSERT INTO AI_SPEND_LEDGER')) {
      final utcMonth = params[0]! as String;
      final utcDay = params[1]! as String;
      final stage = params[3]! as String;
      final reserved = params[5]! as int;
      if (params.length >= 15) {
        final effectiveDailyCap = params[11]! as int;
        final monthlyCap = params[14]! as int;
        var daily = 0;
        var monthly = 0;
        var stageCalls = 0;
        for (final row in spendLedger) {
          if (row['utc_month'] == utcMonth) {
            final amount = row['status'] == 'reserved'
                ? (row['reserved_micro_usd']! as int)
                : (row['cost_micro_usd']! as int);
            monthly += amount;
            if (row['utc_day'] == utcDay) {
              daily += amount;
              if (row['stage'] == stage) {
                stageCalls++;
              }
            }
          }
        }
        if (daily + reserved > effectiveDailyCap ||
            monthly + reserved > monthlyCap) {
          return const [];
        }
        if (params.length >= 19) {
          final stageCallCap = params[15]! as int;
          if (stageCallCap > 0 && stageCalls >= stageCallCap) {
            return const [];
          }
        }
      }
      final id = _nextSpendId++;
      spendLedger.add({
        'id': id,
        'utc_month': utcMonth,
        'utc_day': utcDay,
        'run_id': params[2],
        'provider': 'google_gemini',
        'stage': stage,
        'model_id': params[4],
        'store_flag': 0,
        'input_tokens': 0,
        'output_tokens': 0,
        'thought_tokens': 0,
        'reserved_micro_usd': reserved,
        'cost_micro_usd': params[6],
        'status': 'reserved',
        'created_at': params[7],
      });
      return [
        {'id': id},
      ];
    }
    if (upper.startsWith('UPDATE AI_SPEND_LEDGER')) {
      final id = params[4]! as int;
      final row = spendLedger.firstWhere((r) => r['id'] == id);
      row['input_tokens'] = params[0];
      row['output_tokens'] = params[1];
      row['thought_tokens'] = params[2];
      row['cost_micro_usd'] = params[3];
      row['status'] = 'settled';
      return const [];
    }
    if (upper.startsWith(
      "DELETE FROM LIFELINES WHERE ID IN ('LAZAREX-CANCER-FOUNDATION', 'PAN-FOUNDATION')",
    )) {
      lifelines.remove('lazarex-cancer-foundation');
      lifelines.remove('pan-foundation');
      return const [];
    }
    if (upper.startsWith('INSERT INTO LIFELINES') ||
        upper.startsWith('INSERT OR IGNORE INTO LIFELINES')) {
      final id = params[0]! as String;
      final existing = lifelines[id];
      if (existing == null) {
        lifelines[id] = {
          'id': id,
          'name': params[1],
          'category': params[2],
          'kids_only': params[3],
          'tagline': params[4],
          'what_it_actually_is': params[5],
          'who_really_qualifies': params[6],
          'the_catch': params[7],
          'apply_minutes': params[8],
          'url': params[9],
          'closed_regex_json': params[10],
          'live_status': params[11],
          'status_note': params[12],
          'consecutive_fetch_failures': 0,
          'last_checked_at': params[13],
          'retired_at': null,
        };
      } else if (upper.contains('ON CONFLICT(ID) DO UPDATE') &&
          existing['retired_at'] == null) {
        existing['name'] = params[1];
        existing['category'] = params[2];
        existing['kids_only'] = params[3];
        existing['tagline'] = params[4];
        existing['what_it_actually_is'] = params[5];
        existing['who_really_qualifies'] = params[6];
        existing['the_catch'] = params[7];
        existing['apply_minutes'] = params[8];
        existing['url'] = params[9];
        existing['closed_regex_json'] = params[10];
        if (id == 'healthwell-foundation' || id == 'totalassist') {
          existing['live_status'] = 'verify_on_site';
          existing['status_note'] = params[12];
        }
      }
      return const [];
    }
    if (normalized.contains('COUNT(*) AS total_count') &&
        normalized.contains('FROM lifelines')) {
      final total = lifelines.length;
      final active = lifelines.values
          .where((r) => r['retired_at'] == null)
          .length;
      return [
        {'total_count': total, 'active_count': active},
      ];
    }
    if (normalized == 'SELECT id FROM lifelines WHERE id = ?') {
      final row = lifelines[params[0]! as String];
      return row == null
          ? const []
          : [
              {'id': row['id']},
            ];
    }
    if (normalized.contains(
      'SELECT id, consecutive_fetch_failures FROM lifelines',
    )) {
      return lifelines.values
          .where((r) => r['retired_at'] == null)
          .map(
            (r) => {
              'id': r['id'],
              'consecutive_fetch_failures': r['consecutive_fetch_failures'],
            },
          )
          .toList(growable: false);
    }
    if (normalized.contains('FROM lifelines') &&
        normalized.contains('ORDER BY id')) {
      final sorted =
          lifelines.values.where((r) => r['retired_at'] == null).toList()..sort(
            (a, b) => (a['id']! as String).compareTo(b['id']! as String),
          );
      return sorted;
    }
    if (upper.startsWith('UPDATE LIFELINES SET LIVE_STATUS = CASE ID')) {
      final casePattern = RegExp(
        r'CASE ID\s+((?:WHEN \? THEN \?\s*)+)ELSE \? END',
      );
      final matches = casePattern.allMatches(upper).toList(growable: false);
      if (matches.length == 3) {
        final whenCounts = [
          for (final m in matches) 'WHEN ?'.allMatches(m.group(1)!).length,
        ];
        var idx = 0;
        Map<String, Object?> readCase(int count) {
          final map = <String, Object?>{};
          for (var i = 0; i < count; i++) {
            final id = params[idx++]! as String;
            final val = params[idx++];
            map[id] = val;
          }
          final fallback = params[idx++];
          map['__else__'] = fallback;
          return map;
        }

        final statusMap = readCase(whenCounts[0]);
        final noteMap = readCase(whenCounts[1]);
        final failMap = readCase(whenCounts[2]);
        final checkedAt = params[idx++];
        final targetIds = params.sublist(idx).whereType<String>();
        for (final id in targetIds) {
          final row = lifelines[id];
          if (row != null && row['retired_at'] == null) {
            row['live_status'] = statusMap.containsKey(id)
                ? statusMap[id]
                : statusMap['__else__'];
            row['status_note'] = noteMap.containsKey(id)
                ? noteMap[id]
                : noteMap['__else__'];
            row['consecutive_fetch_failures'] = failMap.containsKey(id)
                ? failMap[id]
                : failMap['__else__'];
            row['last_checked_at'] = checkedAt;
          }
        }
      }
      return const [];
    }
    if (upper.startsWith(
      'UPDATE LIFELINES SET LIVE_STATUS = ?, STATUS_NOTE = ?, CONSECUTIVE_FETCH_FAILURES',
    )) {
      final id = params[4]! as String;
      final row = lifelines[id];
      if (row != null && row['retired_at'] == null) {
        row['live_status'] = params[0];
        row['status_note'] = params[1];
        row['consecutive_fetch_failures'] = params[2];
        row['last_checked_at'] = params[3];
      }
      return const [];
    }
    if (upper.startsWith(
      'UPDATE LIFELINES SET LIVE_STATUS = ?, STATUS_NOTE = ?, RETIRED_AT',
    )) {
      final id = params[4]! as String;
      final row = lifelines[id];
      if (row != null) {
        row['live_status'] = params[0];
        row['status_note'] = params[1];
        row['retired_at'] = params[2];
        row['last_checked_at'] = params[3];
      }
      return const [];
    }
    if (upper.startsWith(
      'UPDATE LIFELINES SET LIVE_STATUS = ?, STATUS_NOTE = ?, LAST_CHECKED_AT',
    )) {
      final id = params[3]! as String;
      final row = lifelines[id];
      if (row != null) {
        row['live_status'] = params[0];
        row['status_note'] = params[1];
        row['last_checked_at'] = params[2];
      }
      return const [];
    }
    if (normalized.contains('FROM seen_urls WHERE url_hash = ?')) {
      final row = seenUrls[params[0]! as String];
      return row == null
          ? const []
          : [
              {'url_hash': row['url_hash']},
            ];
    }
    if (normalized.contains('FROM seen_urls WHERE url_hash IN (')) {
      final wanted = params.whereType<String>().toSet();
      return seenUrls.values
          .where((r) => wanted.contains(r['url_hash']))
          .map((r) => {'url_hash': r['url_hash']})
          .toList(growable: false);
    }
    if (upper.startsWith('INSERT OR REPLACE INTO SEEN_URLS')) {
      final key = params[0]! as String;
      seenUrls[key] = {
        'url_hash': key,
        'source_id': params[1],
        'canonical_url': params[2],
        'first_seen_at': params[3],
        'status': params[4],
        'drop_reason': params[5],
      };
      return const [];
    }
    if (normalized.contains('FROM candidates WHERE cluster_key = ?')) {
      final row = candidates[params[0]! as String];
      return row == null
          ? const []
          : [
              {'retry_count': row['retry_count'] ?? 0},
            ];
    }
    if (normalized.contains('FROM candidates WHERE cluster_key IN (')) {
      final wanted = params.whereType<String>().toSet();
      return candidates.values
          .where((r) => wanted.contains(r['cluster_key']))
          .map(
            (r) => {
              'cluster_key': r['cluster_key'],
              'retry_count': r['retry_count'] ?? 0,
            },
          )
          .toList(growable: false);
    }
    if (upper.startsWith('INSERT OR REPLACE INTO CANDIDATES')) {
      final key = params[0]! as String;
      candidates[key] = {
        'cluster_key': key,
        'stream': params[1],
        'source_id': params[2],
        'url': params[3],
        'title': params[4],
        'published_on': params[5],
        'source_text': params[6],
        'license_tier': params[7],
        'retry_count': params[8],
        'pipeline_status': params[9],
        'decision_at': params[10],
        'source_text_purged_at': null,
      };
      return const [];
    }
    if (upper.startsWith('UPDATE CANDIDATES SET SOURCE_TEXT = NULL')) {
      final nowIso = params[0]! as String;
      final cutoffIso = params[1]! as String;
      final cutoff = DateTime.parse(cutoffIso).toUtc();
      for (final row in candidates.values) {
        final tier = row['license_tier'] as String?;
        final text = row['source_text'];
        final decRaw = row['decision_at'] as String?;
        if (tier != 'public_domain' && text != null && decRaw != null) {
          final dec = DateTime.parse(decRaw).toUtc();
          if (dec.isBefore(cutoff)) {
            row['source_text'] = null;
            row['source_text_purged_at'] = nowIso;
          }
        }
      }
      return const [];
    }
    if (upper.startsWith('INSERT OR REPLACE INTO PUBLISHED_ITEMS')) {
      final id = params[0]! as String;
      publishedItems[id] = {
        'item_id': id,
        'item_kind': params[1],
        'edition_date': params[2],
        'item_json': params[3],
        'a2ui_surface_json': params[4],
        'audit_json': params[5],
        'status': params[6],
        'updated_at': params[7],
      };
      return const [];
    }
    if (normalized.contains('FROM published_items WHERE item_id = ?')) {
      final row = publishedItems[params[0]! as String];
      return row == null ? const [] : [Map<String, Object?>.from(row)];
    }
    if (normalized.startsWith(
      'SELECT item_id, item_json FROM published_items WHERE item_id IN (',
    )) {
      final wanted = params.whereType<String>().toSet();
      return publishedItems.values
          .where((r) => wanted.contains(r['item_id']))
          .map((r) => {'item_id': r['item_id'], 'item_json': r['item_json']})
          .toList(growable: false);
    }
    if (normalized == 'SELECT item_id, item_json FROM published_items') {
      return publishedItems.values
          .map((r) => {'item_id': r['item_id'], 'item_json': r['item_json']})
          .toList(growable: false);
    }
    if (normalized.contains('FROM published_items WHERE edition_date >= ?')) {
      final cutoff = params[0]! as String;
      final rows =
          publishedItems.values
              .where(
                (r) => (r['edition_date']! as String).compareTo(cutoff) >= 0,
              )
              .toList()
            ..sort((a, b) {
              final cmp = (b['edition_date']! as String).compareTo(
                a['edition_date']! as String,
              );
              if (cmp != 0) {
                return cmp;
              }
              return (a['item_id']! as String).compareTo(
                b['item_id']! as String,
              );
            });
      return rows.map((r) => Map<String, Object?>.from(r)).toList();
    }
    if (normalized.contains('FROM published_items ORDER BY')) {
      final rows = publishedItems.values.toList()
        ..sort((a, b) {
          final cmp = (b['edition_date']! as String).compareTo(
            a['edition_date']! as String,
          );
          if (cmp != 0) {
            return cmp;
          }
          return (a['item_id']! as String).compareTo(b['item_id']! as String);
        });
      return rows.map((r) => Map<String, Object?>.from(r)).toList();
    }
    if (upper.startsWith('UPDATE PUBLISHED_ITEMS SET ITEM_JSON = ?')) {
      final id = params[3]! as String;
      final row = publishedItems[id];
      if (row != null) {
        row['item_json'] = params[0];
        row['status'] = params[1];
        row['updated_at'] = params[2];
      }
      return const [];
    }
    if (upper.startsWith('INSERT OR REPLACE INTO CORRECTIONS_LEDGER')) {
      final id = params[0]! as String;
      corrections[id] = {
        'id': id,
        'target_id': params[1],
        'target_title': params[2],
        'action_kind': params[3],
        'public_note': params[4],
        'created_at': params[5],
      };
      return const [];
    }
    if (normalized.contains('FROM corrections_ledger ORDER BY')) {
      final rows = corrections.values.toList()
        ..sort(
          (a, b) => (b['created_at']! as String).compareTo(
            a['created_at']! as String,
          ),
        );
      return rows;
    }
    if (upper.startsWith('INSERT OR REPLACE INTO AUDIO_ASSETS')) {
      final id = params[0]! as String;
      audioAssets[id] = {
        'clip_id': id,
        'reset_id': params[1],
        'version': params[2],
        'sha256': params[3],
        'filename': params[4],
        'bytes': params[5],
        'duration_seconds': params[6],
        'voice_id': params[7],
        'transcript_sha256': params[8],
        'uploaded_at': params[9],
      };
      return const [];
    }
    if (normalized.contains('FROM audio_assets ORDER BY')) {
      final rows = audioAssets.values.toList()
        ..sort((a, b) {
          final cmp = (b['uploaded_at']! as String).compareTo(
            a['uploaded_at']! as String,
          );
          if (cmp != 0) return cmp;
          return (a['clip_id']! as String).compareTo(b['clip_id']! as String);
        });
      return rows;
    }
    if (upper.startsWith('INSERT OR REPLACE INTO AUDIO_ASSET_HASHES')) {
      final filename = params[0]! as String;
      audioAssetHashes[filename] = {
        'filename': filename,
        'blake3_hash': params[1],
        'bytes': params[2],
        'sha256': params[3],
        'updated_at': params[4],
      };
      return const [];
    }
    if (normalized.contains('FROM audio_asset_hashes')) {
      return audioAssetHashes.values.toList(growable: false);
    }
    if (upper.startsWith('INSERT OR REPLACE INTO EDITION_ASSET_HASHES')) {
      final date = params[0]! as String;
      editionAssetHashes[date] = {
        'edition_date': date,
        'blake3_hash': params[1],
        'bytes': params[2],
        'updated_at': params[3],
      };
      return const [];
    }
    if (normalized.contains(
      'WHERE edition_date NOT IN (SELECT edition_date FROM edition_asset_hashes)',
    )) {
      return editions.values
          .where((r) => !editionAssetHashes.containsKey(r['edition_date']))
          .map(
            (r) => {
              'edition_date': r['edition_date'],
              'published_at': r['published_at'],
              'envelope_json': r['envelope_json'],
            },
          )
          .toList(growable: false);
    }
    if (normalized.contains('FROM edition_asset_hashes')) {
      return editionAssetHashes.values.toList(growable: false);
    }
    if (upper.startsWith('INSERT OR REPLACE INTO EDITIONS')) {
      final date = params[0]! as String;
      editions[date] = {
        'edition_date': date,
        'published_at': params[1],
        'key_id': params[2],
        'payload_sha256': params[3],
        'envelope_json': params[4],
      };
      return const [];
    }
    if (normalized.contains('FROM editions WHERE edition_date = ?')) {
      final row = editions[params[0]! as String];
      return row == null ? const [] : [Map<String, Object?>.from(row)];
    }
    if (normalized.contains(
      'FROM editions WHERE edition_date >= ? OR (edition_date >= ? AND edition_date <= ?)',
    )) {
      final recent = params[0]! as String;
      final winStart = params[1]! as String;
      final winEnd = params[2]! as String;
      final rows =
          editions.values.where((r) {
            final d = r['edition_date']! as String;
            return d.compareTo(recent) >= 0 ||
                (d.compareTo(winStart) >= 0 && d.compareTo(winEnd) <= 0);
          }).toList()..sort(
            (a, b) => (b['edition_date']! as String).compareTo(
              a['edition_date']! as String,
            ),
          );
      return rows;
    }
    if (normalized.contains(
      'FROM editions WHERE edition_date >= ? ORDER BY edition_date DESC',
    )) {
      final recent = params[0]! as String;
      final rows =
          editions.values
              .where(
                (r) => (r['edition_date']! as String).compareTo(recent) >= 0,
              )
              .toList()
            ..sort(
              (a, b) => (b['edition_date']! as String).compareTo(
                a['edition_date']! as String,
              ),
            );
      return rows;
    }
    if (normalized.contains(
      'FROM editions ORDER BY published_at DESC LIMIT 1',
    )) {
      if (editions.isEmpty) {
        return const [];
      }
      final rows = editions.values.toList()
        ..sort(
          (a, b) => (b['published_at']! as String).compareTo(
            a['published_at']! as String,
          ),
        );
      return [rows.first];
    }
    if (normalized.contains('FROM editions ORDER BY edition_date DESC')) {
      final rows = editions.values.toList()
        ..sort(
          (a, b) => (b['edition_date']! as String).compareTo(
            a['edition_date']! as String,
          ),
        );
      return rows;
    }
    if (upper.startsWith('INSERT OR REPLACE INTO PIPELINE_RUNS')) {
      final runId = params[0]! as String;
      pipelineRuns[runId] = {
        'run_id': runId,
        'job_type': params[1],
        'started_at': params[2],
        'finished_at': params[3],
        'status': params[4],
        'counts_json': params[5],
        'gemini_micro_usd': params[6],
        'error_summary': params[7],
      };
      return const [];
    }
    throw StateError('Unhandled fake D1 SQL: $normalized');
  }
}
