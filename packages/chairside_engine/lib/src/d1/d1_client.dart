import 'dart:convert';
import 'dart:math' as math;

import 'package:chairside_core/chairside_core.dart';
import 'package:http/http.dart' as http;

import 'd1_repository.dart';

/// Error thrown when D1 fails closed or rejects a query.
final class D1Exception implements Exception {
  /// Creates a D1 exception.
  const D1Exception(this.message);

  /// Human-readable error detail.
  final String message;

  @override
  String toString() => 'D1Exception: $message';
}

/// Error thrown when a daily, monthly, or per-stage Gemini call cap is reached.
final class SpendCapReachedException implements Exception {
  /// Creates a spend-cap exception.
  const SpendCapReachedException(this.message);

  /// Human-readable budget cap detail.
  final String message;

  @override
  String toString() => 'SpendCapReachedException: $message';
}

/// Abstract query interface implemented by [CloudflareD1Client] and in-memory fakes.
abstract interface class D1Queryable {
  /// Executes parameterized SQL against Cloudflare D1.
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> params = const [],
  ]);
}

/// REST client for Cloudflare D1 (`POST /accounts/{account_id}/d1/database/{db_id}/query`).
final class CloudflareD1Client implements D1Queryable {
  /// Creates a D1 client.
  CloudflareD1Client({
    required this.accountId,
    required this.databaseId,
    required this.apiToken,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
  }) : _http = httpClient ?? http.Client();

  /// Cloudflare account ID.
  final String accountId;

  /// Cloudflare D1 database UUID.
  final String databaseId;

  /// Scoped API token (`D1: Edit`).
  final String apiToken;

  /// Per-query HTTP timeout (`30s` default).
  final Duration timeout;

  final http.Client _http;

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> params = const [],
  ]) async {
    final uri = Uri.parse(
      'https://api.cloudflare.com/client/v4/accounts/$accountId/d1/database/$databaseId/query',
    );
    final resp = await _http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $apiToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'sql': sql, 'params': params}),
        )
        .timeout(timeout);
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw D1Exception('D1 HTTP ${resp.statusCode} failure.');
    }
    final decoded = jsonDecode(resp.body) as Map<String, Object?>;
    if (decoded['success'] != true) {
      throw const D1Exception('D1 query envelope returned success=false.');
    }
    final results = decoded['result'] as List<Object?>? ?? const [];
    if (results.isEmpty) return const [];
    final first = results.first! as Map<String, Object?>;
    final rows = first['results'] as List<Object?>? ?? const [];
    return rows
        .map((r) => Map<String, Object?>.from(r! as Map<Object?, Object?>))
        .toList(growable: false);
  }

  /// Purges non-public-domain `source_text` rows older than 14 days.
  Future<void> purgeExpiredSourceText(DateTime nowUtc) async {
    final cutoff = nowUtc
        .toUtc()
        .subtract(const Duration(days: 14))
        .toIso8601String();
    await query(
      'UPDATE candidates SET source_text = NULL, source_text_purged_at = ? '
      "WHERE license_tier != 'public_domain' AND source_text IS NOT NULL AND decision_at < ?",
      [nowUtc.toUtc().toIso8601String(), cutoff],
    );
  }

  /// Applies idempotent SQL schema statements and seeds the 24 default lifelines.
  Future<void> initializeSchemaAndSeeds({
    required String migrationSqlPath,
    required String lifelinesSeedPath,
    String? correctionsSeedPath,
    DateTime? nowUtc,
  }) async {
    await ChairsideD1Repository(this).ensureSchemaAndSeedsFromPaths(
      migrationSqlPath: migrationSqlPath,
      lifelinesSeedPath: lifelinesSeedPath,
      correctionsSeedPath: correctionsSeedPath,
      nowUtc: nowUtc,
    );
  }
}

/// Fail-closed pre-debit budget guard backed by Cloudflare D1 `ai_spend_ledger`.
final class SpendBudgetGuard {
  /// Creates a budget guard.
  const SpendBudgetGuard({
    required this.d1,
    this.isBootstrapDay = false,
    this.dailyHardCap = SpendCalculator.dailyHardStopMicroUsd,
    this.monthlyWarnThreshold = SpendCalculator.monthlyWarnMicroUsd,
    this.monthlyHardCap = SpendCalculator.monthlyHardStopMicroUsd,
    this.stageDailyCallCaps = const {},
  });

  /// D1 backend storing `ai_spend_ledger` rows.
  final D1Queryable d1;

  /// Enables the USD 2.00 bootstrap-day ceiling when synthesizing initial audio.
  final bool isBootstrapDay;

  /// Daily hard stop in `micro_usd`.
  final int dailyHardCap;

  /// Monthly warn threshold in `micro_usd`.
  final int monthlyWarnThreshold;

  /// Monthly hard stop in `micro_usd`.
  final int monthlyHardCap;

  /// Optional per-stage daily call caps loaded from `config/ai_models.json`.
  final Map<String, int> stageDailyCallCaps;

  /// Reserves worst-case [reservedMicroUsd] atomically in D1 before calling Gemini.
  ///
  /// Returns the inserted reservation ledger ID, or throws [D1Exception],
  /// [SpendCapReachedException], or [StateError] if D1 is unreachable or any cap
  /// would be exceeded.
  Future<int> reserveBeforeCall({
    required String runId,
    required String stage,
    required String modelId,
    required int reservedMicroUsd,
    required int perCallCapMicroUsd,
    required DateTime nowUtc,
  }) async {
    final preCheck = SpendCalculator.evaluateReservation(
      reservedMicroUsd: reservedMicroUsd,
      currentDailyMicroUsd: 0,
      currentMonthlyMicroUsd: 0,
      perCallCapMicroUsd: perCallCapMicroUsd,
      isBootstrapDay: isBootstrapDay,
      monthlyWarnThreshold: monthlyWarnThreshold,
      monthlyHardCap: monthlyHardCap,
      dailyHardCap: dailyHardCap,
    );
    if (!preCheck.allowed) {
      final reason = preCheck.reason ?? '';
      if (reason.startsWith('Daily spend cap') ||
          reason.startsWith('Monthly spend cap')) {
        throw SpendCapReachedException('SpendBudgetGuard denied call: $reason');
      }
      throw StateError('SpendBudgetGuard denied call: $reason');
    }

    final utc = nowUtc.toUtc();
    final utcMonth =
        '${utc.year.toString().padLeft(4, '0')}-${utc.month.toString().padLeft(2, '0')}';
    final utcDay = '$utcMonth-${utc.day.toString().padLeft(2, '0')}';
    final bootstrapUnlocked =
        isBootstrapDay &&
        dailyHardCap >= SpendCalculator.bootstrapEligibleMinDailyCapMicroUsd;
    final effectiveDailyCap = isBootstrapDay
        ? (bootstrapUnlocked
              ? math.max(
                  dailyHardCap,
                  SpendCalculator.bootstrapDayHardStopMicroUsd,
                )
              : math.min(
                  dailyHardCap,
                  SpendCalculator.bootstrapDayHardStopMicroUsd,
                ))
        : dailyHardCap;
    final baseStageCallCap = stageDailyCallCaps[stage] ?? 0;
    final stageCallCap = bootstrapUnlocked
        ? baseStageCallCap * 2
        : baseStageCallCap;

    final inserted = await d1.query(
      'INSERT INTO ai_spend_ledger '
      '(utc_month, utc_day, run_id, provider, stage, model_id, store_flag, input_tokens, output_tokens, thought_tokens, reserved_micro_usd, cost_micro_usd, status, created_at) '
      "SELECT ?, ?, ?, 'google_gemini', ?, ?, 0, 0, 0, 0, ?, ?, 'reserved', ? "
      "WHERE (SELECT COALESCE(SUM(CASE WHEN utc_day = ? THEN CASE WHEN status = 'reserved' THEN reserved_micro_usd ELSE cost_micro_usd END ELSE 0 END), 0) FROM ai_spend_ledger WHERE utc_month = ?) + ? <= ? "
      "AND (SELECT COALESCE(SUM(CASE WHEN status = 'reserved' THEN reserved_micro_usd ELSE cost_micro_usd END), 0) FROM ai_spend_ledger WHERE utc_month = ?) + ? <= ? "
      'AND (? <= 0 OR (SELECT COUNT(*) FROM ai_spend_ledger WHERE utc_day = ? AND stage = ?) < ?) '
      'RETURNING id',
      [
        utcMonth,
        utcDay,
        runId,
        stage,
        modelId,
        reservedMicroUsd,
        reservedMicroUsd,
        utc.toIso8601String(),
        utcDay,
        utcMonth,
        reservedMicroUsd,
        effectiveDailyCap,
        utcMonth,
        reservedMicroUsd,
        monthlyHardCap,
        stageCallCap,
        utcDay,
        stage,
        stageCallCap,
      ],
    );
    if (inserted.isEmpty) {
      throw SpendCapReachedException(
        'SpendBudgetGuard denied call: daily ($effectiveDailyCap), monthly ($monthlyHardCap), or stage call cap ($stage:$stageCallCap) would be exceeded.',
      );
    }
    return (inserted.first['id']! as num).toInt();
  }

  /// Reconciles a completed HTTP 200 Gemini call downward to its actual token cost.
  Future<void> reconcileSuccess({
    required int ledgerId,
    required int inputTokens,
    required int outputTokens,
    required int thoughtTokens,
    required int actualCostMicroUsd,
  }) async {
    await d1.query(
      "UPDATE ai_spend_ledger SET input_tokens = ?, output_tokens = ?, thought_tokens = ?, cost_micro_usd = ?, status = 'settled' WHERE id = ?",
      [inputTokens, outputTokens, thoughtTokens, actualCostMicroUsd, ledgerId],
    );
  }
}
