import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

import '../http/cloudflare_api.dart';
import 'd1_client.dart';

/// One visit to a source to record in the health table.
@immutable
final class SourceHealthUpdate {
  /// Creates a source health update.
  ///
  /// The visit went well when [problem] is null.
  const SourceHealthUpdate({required this.sourceId, this.items, this.problem});

  /// The source that was visited.
  final String sourceId;

  /// How many items the source listed, if any.
  final int? items;

  /// What went wrong, or null when the visit went well.
  final String? problem;
}

/// The kinds of runs.
enum JobType {
  /// Finds, writes, checks, and publishes the day's stories.
  daily,

  /// Looks for retractions among the stories of the past year.
  sweep,

  /// Carries out one decision by the owner.
  override,

  /// Notices when the daily run did not happen.
  watchdog,
}

/// How a run stands.
enum RunStatus {
  /// It started and has not finished.
  running('running'),

  /// It did its work, even if there was nothing to publish.
  succeeded('succeeded'),

  /// It stopped before it could pass a spending cap.
  stoppedBudget('stopped_budget'),

  /// It broke.
  failed('failed');

  const RunStatus(this.wire);

  /// The name in the database.
  final String wire;
}

/// Health metrics of the scheduled pipeline runs, read together.
@immutable
final class PipelineHealth {
  /// Creates a snapshot of pipeline run health.
  const PipelineHealth({
    required this.dailyFailuresInARow,
    required this.dailyLastSuccess,
    required this.sweepLastSuccess,
    required this.firstStart,
  });

  /// How many of the newest daily runs failed, one after another.
  final int dailyFailuresInARow;

  /// When the daily run last did its work, or null if it never did.
  final DateTime? dailyLastSuccess;

  /// When the retraction sweep last did its work, or null if it never did.
  final DateTime? sweepLastSuccess;

  /// When the first run of any kind began, or null when there was none.
  final DateTime? firstStart;
}

/// Remembers each run, and how well each source answered.
final class RunLog {
  /// Creates a log in [_database].
  RunLog(this._database);

  final D1Client _database;

  /// Notes that the run [id] has begun.
  Future<void> start(String id, JobType job, {required DateTime now}) =>
      _database.run(
        'INSERT INTO pipeline_runs (run_id, job_type, started_at, status, '
        "counts_json) VALUES (?, ?, ?, 'running', '{}') "
        'ON CONFLICT (run_id) DO NOTHING',
        [id, job.name, formatUtcTimestamp(now)],
      );

  /// Notes how the run [id] ended.
  Future<void> finish(
    String id,
    RunStatus status, {
    required DateTime now,
    required Map<String, int> counts,
    int geminiMicroUsd = 0,
    int neurons = 0,
    String? problem,
  }) => _database.run(
    'UPDATE pipeline_runs SET finished_at = ?, status = ?, counts_json = ?, '
    'gemini_micro_usd = ?, workers_ai_neurons = ?, error_summary = ? '
    'WHERE run_id = ?',
    [
      formatUtcTimestamp(now),
      status.wire,
      jsonEncode(counts),
      geminiMicroUsd,
      neurons,
      problem,
      id,
    ],
  );

  /// Does [work] as the run [id] and notes how it ended.
  ///
  /// An error is noted by its type and then thrown on.
  Future<void> record(
    String id,
    JobType job, {
    required DateTime Function() now,
    required Future<Map<String, int>> Function() work,
  }) async {
    await start(id, job, now: now());
    try {
      final counts = await work();
      await finish(id, RunStatus.succeeded, now: now(), counts: counts);
    } on Object catch (error) {
      try {
        await finish(
          id,
          RunStatus.failed,
          now: now(),
          counts: const {},
          problem: '${error.runtimeType}',
        );
      } on CloudflareException {
        // The first error says more, and it still ends the run.
      }
      rethrow;
    }
  }

  /// How many of the newest runs of [job] failed, one after another.
  ///
  /// A run that never finished counts as failed. The run [except] is the one
  /// that asks, so it is left out.
  Future<int> failuresInARow(JobType job, {String? except}) async {
    final sql = _failuresInARowSql(job, except: except);
    return _countFailuresInARow(await _database.run(sql.text, sql.values));
  }

  /// When [job] last did its work, or null if it never did.
  Future<DateTime?> lastSuccess(JobType job) async {
    final sql = _lastSuccessSql(job);
    return _timeIn(await _database.run(sql.text, sql.values));
  }

  /// When the first run of any kind began, or null when there was none.
  Future<DateTime?> firstStart() async =>
      _timeIn(await _database.run(_firstStartSql.text, _firstStartSql.values));

  /// Reads the run health metrics that the watchdog checks in one batch.
  Future<PipelineHealth> health({String? except}) async {
    final [
      dailyFailures,
      dailySuccess,
      sweepSuccess,
      earliest,
    ] = await _database.batch([
      _failuresInARowSql(JobType.daily, except: except),
      _lastSuccessSql(JobType.daily),
      _lastSuccessSql(JobType.sweep),
      _firstStartSql,
    ]);
    return PipelineHealth(
      dailyFailuresInARow: _countFailuresInARow(dailyFailures),
      dailyLastSuccess: _timeIn(dailySuccess),
      sweepLastSuccess: _timeIn(sweepSuccess),
      firstStart: _timeIn(earliest),
    );
  }

  static Sql _failuresInARowSql(JobType job, {String? except}) => Sql(
    'SELECT status FROM pipeline_runs WHERE job_type = ? AND run_id != ? '
    'ORDER BY started_at DESC LIMIT 20',
    [job.name, except ?? ''],
  );

  static Sql _lastSuccessSql(JobType job) => Sql(
    'SELECT max(finished_at) AS at FROM pipeline_runs '
    'WHERE job_type = ? AND status IN (?, ?)',
    [job.name, RunStatus.succeeded.wire, RunStatus.stoppedBudget.wire],
  );

  static const _firstStartSql = Sql(
    'SELECT min(started_at) AS at FROM pipeline_runs',
  );

  static int _countFailuresInARow(List<Row> rows) {
    final failed = {RunStatus.failed.wire, RunStatus.running.wire};
    return rows.takeWhile((row) => failed.contains(row['status'])).length;
  }

  static DateTime? _timeIn(List<Row> rows) => switch (rows) {
    [{'at': null}] => null,
    [{'at': final String at}] => parseUtcTimestamp(at),
    _ => throw unknownDatabaseAnswer,
  };

  /// Notes one visit to a source and returns its failures in a row.
  ///
  /// The visit went well when [problem] is null.
  Future<int> recordSource(
    String sourceId, {
    required DateTime now,
    int? items,
    String? problem,
  }) async {
    final sql = _recordSourceSql(
      SourceHealthUpdate(sourceId: sourceId, items: items, problem: problem),
      at: formatUtcTimestamp(now),
    );
    return _failuresIn(await _database.run(sql.text, sql.values));
  }

  /// Notes visits to multiple sources in one transaction and returns each
  /// source's failures in a row, by source id.
  Future<Map<String, int>> recordSources(
    List<SourceHealthUpdate> updates, {
    required DateTime now,
  }) async {
    if (updates.isEmpty) return const {};
    final at = formatUtcTimestamp(now);
    final results = await _database.batch([
      for (final update in updates) _recordSourceSql(update, at: at),
    ]);
    return {
      for (final (index, rows) in results.indexed)
        updates[index].sourceId: _failuresIn(rows),
    };
  }

  static Sql _recordSourceSql(SourceHealthUpdate update, {required String at}) {
    final isFine = update.problem == null;
    return Sql(
      'INSERT INTO source_health (source_id, last_attempted_at, '
      'last_succeeded_at, consecutive_failures, last_item_count, last_error) '
      'VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (source_id) DO UPDATE SET '
      'last_attempted_at = excluded.last_attempted_at, '
      'last_succeeded_at = '
      'coalesce(excluded.last_succeeded_at, last_succeeded_at), '
      'consecutive_failures = iif(excluded.consecutive_failures = 0, 0, '
      'consecutive_failures + 1), '
      'last_item_count = iif(excluded.last_error IS NULL, '
      'excluded.last_item_count, last_item_count), '
      'last_error = excluded.last_error RETURNING consecutive_failures',
      [
        update.sourceId,
        at,
        if (isFine) at else null,
        if (isFine) 0 else 1,
        update.items ?? 0,
        update.problem,
      ],
    );
  }

  static int _failuresIn(List<Row> rows) => switch (rows) {
    [{'consecutive_failures': final int failures}] => failures,
    _ => throw unknownDatabaseAnswer,
  };
}
