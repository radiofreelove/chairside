import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

import 'd1_client.dart';

/// How a call to an AI model ended.
enum AiCallStatus {
  /// The model finished its answer.
  completed('completed'),

  /// The model stopped early, usually at its token limit.
  incomplete('incomplete'),

  /// No usable answer came back, or the call is still open.
  apiError('api_error');

  const AiCallStatus(this.wire);

  /// The name in the database.
  final String wire;
}

/// What one UTC calendar month has used.
@immutable
final class SpendMonth {
  /// Creates a summary.
  const SpendMonth({
    required this.calls,
    required this.unfinishedCalls,
    required this.byDay,
    required this.neuronsByDay,
  });

  /// How many Gemini calls were made.
  final int calls;

  /// How many of them gave no complete answer.
  final int unfinishedCalls;

  /// Micro USD for Gemini on each day that had a call.
  final Map<String, int> byDay;

  /// Workers AI Neurons on each day that had a call.
  final Map<String, int> neuronsByDay;

  /// Micro USD for Gemini in the whole month.
  int get microUsd => byDay.values.fold(0, (sum, day) => sum + day);

  /// Workers AI Neurons in the whole month.
  int get neurons => neuronsByDay.values.fold(0, (sum, day) => sum + day);
}

/// The record of every paid or counted AI call.
///
/// A call is written down at its worst case before it is sent and corrected
/// afterwards. If the machine stops in between, the ledger says too much and
/// never too little.
final class SpendLedger {
  /// Creates a ledger in [_database].
  SpendLedger(this._database);

  final D1Client _database;

  /// What Gemini has cost in the UTC day and month of [now], in micro USD, and
  /// how many calls each stage made today.
  Future<({int today, int month, Map<String, int> calls})> geminiUse({
    required DateTime now,
  }) async {
    const costs = 'cost_micro_usd';
    const from = 'FROM ai_spend_ledger WHERE';
    final [today, month, calls] = await _database.batch([
      Sql('SELECT ${_sum(costs)} $from utc_day = ?', [_dayOf(now)]),
      Sql('SELECT ${_sum(costs)} $from utc_month = ?', [_monthOf(now)]),
      Sql('$_calls $from utc_day = ? GROUP BY stage', [_dayOf(now)]),
    ]);
    return (
      today: _total(today),
      month: _total(month),
      calls: _totals(calls, 'stage'),
    );
  }

  /// How many Workers AI Neurons the UTC day of [now] has used, and how many
  /// calls each stage made.
  Future<({int today, Map<String, int> calls})> neuronUse({
    required DateTime now,
  }) async {
    const from = 'FROM neuron_ledger WHERE utc_day = ?';
    final [today, calls] = await _database.batch([
      Sql('SELECT ${_sum('neurons_used')} $from', [_dayOf(now)]),
      Sql('$_calls $from GROUP BY stage', [_dayOf(now)]),
    ]);
    return (today: _total(today), calls: _totals(calls, 'stage'));
  }

  static String _sum(String column) =>
      'coalesce(sum($column), 0) AS total, '
      'coalesce(min($column), 0) AS lowest';

  static const _calls = 'SELECT stage, count(*) AS total, 0 AS lowest';

  /// Checks every cap and writes down a Gemini call at its [worstCase] in one
  /// database transaction.
  ///
  /// Returns the pre-reservation totals alongside the inserted row `id`, or
  /// `null` when a cap prevented the reservation.
  Future<({int? id, int today, int month, Map<String, int> calls})>
  reserveGeminiIfAllowed({
    required String runId,
    required String stage,
    required String modelId,
    required String thinkingLevel,
    required GeminiCharge worstCase,
    required SpendCaps caps,
    required int dailyCallCap,
    required Map<String, int> sharedStageFloors,
    required int todayFloor,
    required int monthFloor,
    required DateTime now,
    int? stageCap,
  }) async {
    const costs = 'cost_micro_usd';
    const from = 'FROM ai_spend_ledger WHERE';
    final day = _dayOf(now);
    final month = _monthOf(now);
    final floors = sharedStageFloors.isEmpty ? {stage: 0} : sharedStageFloors;
    final sharedTerms = <String>[];
    final insertParams = <Object?>[
      month,
      day,
      runId,
      stage,
      modelId,
      thinkingLevel,
      worstCase.inputTokens,
      worstCase.outputTokens,
      worstCase.thoughtTokens,
      worstCase.billableOutputTokens,
      worstCase.costMicroUsd,
      AiCallStatus.apiError.wire,
      formatUtcTimestamp(now),
      worstCase.costMicroUsd,
      caps.perCallMicroUsd,
      todayFloor,
      worstCase.costMicroUsd,
      caps.perDayMicroUsd,
      day,
      monthFloor,
      worstCase.costMicroUsd,
      caps.perMonthMicroUsd,
      month,
    ];
    for (final MapEntry(key: each, value: floor) in floors.entries) {
      sharedTerms.add(
        'MAX((SELECT count(*) $from utc_day = ? AND stage = ?), '
        'CAST(? AS INTEGER))',
      );
      insertParams.addAll([day, each, floor]);
    }
    insertParams.add(dailyCallCap);

    final stageCapClause = stageCap == null
        ? ''
        : ' AND MAX((SELECT count(*) $from utc_day = ? AND stage = ?), '
              'CAST(? AS INTEGER)) < CAST(? AS INTEGER)';
    if (stageCap != null) {
      insertParams.addAll([day, stage, floors[stage] ?? 0, stageCap]);
    }

    final [todayRows, monthRows, callRows, inserted] = await _database.batch([
      Sql('SELECT ${_sum(costs)} $from utc_day = ?', [day]),
      Sql('SELECT ${_sum(costs)} $from utc_month = ?', [month]),
      Sql('$_calls $from utc_day = ? GROUP BY stage', [day]),
      Sql(
        'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
        'stage, model_id, thinking_level, store_flag, input_tokens, '
        'output_tokens, thought_tokens, billable_output_tokens, '
        'cost_micro_usd, status, created_at) '
        "SELECT ?, ?, ?, 'google_gemini', ?, ?, ?, 0, "
        'CAST(? AS INTEGER), CAST(? AS INTEGER), CAST(? AS INTEGER), '
        'CAST(? AS INTEGER), CAST(? AS INTEGER), ?, ? '
        'WHERE CAST(? AS INTEGER) <= CAST(? AS INTEGER) '
        'AND (SELECT coalesce(min($costs), 0) >= 0 '
        'AND coalesce(sum($costs), 0) >= 0 '
        'AND MAX(coalesce(sum($costs), 0), CAST(? AS INTEGER)) + '
        'CAST(? AS INTEGER) <= CAST(? AS INTEGER) $from utc_day = ?) '
        'AND (SELECT coalesce(min($costs), 0) >= 0 '
        'AND coalesce(sum($costs), 0) >= 0 '
        'AND MAX(coalesce(sum($costs), 0), CAST(? AS INTEGER)) + '
        'CAST(? AS INTEGER) <= CAST(? AS INTEGER) $from utc_month = ?) '
        'AND (${sharedTerms.join(' + ')}) < CAST(? AS INTEGER)'
        '$stageCapClause '
        'RETURNING id',
        insertParams,
      ),
    ]);
    return (
      id: _optionalId(inserted),
      today: _total(todayRows),
      month: _total(monthRows),
      calls: _totals(callRows, 'stage'),
    );
  }

  /// Writes down a Gemini call at its [worstCase] and returns its number.
  Future<int> reserveGemini({
    required String runId,
    required String stage,
    required String modelId,
    required String thinkingLevel,
    required GeminiCharge worstCase,
    required DateTime now,
  }) async => _id(
    await _database.run(
      'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
      'stage, model_id, thinking_level, store_flag, input_tokens, '
      'output_tokens, thought_tokens, billable_output_tokens, '
      'cost_micro_usd, status, created_at) '
      "VALUES (?, ?, ?, 'google_gemini', ?, ?, ?, 0, ?, ?, ?, ?, ?, ?, ?) "
      'RETURNING id',
      [
        _monthOf(now),
        _dayOf(now),
        runId,
        stage,
        modelId,
        thinkingLevel,
        worstCase.inputTokens,
        worstCase.outputTokens,
        worstCase.thoughtTokens,
        worstCase.billableOutputTokens,
        worstCase.costMicroUsd,
        AiCallStatus.apiError.wire,
        formatUtcTimestamp(now),
      ],
    ),
  );

  /// Corrects the Gemini call [id] to what it really cost.
  Future<void> settleGemini(
    int id, {
    required GeminiCharge charge,
    required AiCallStatus status,
  }) => _database.run(
    'UPDATE ai_spend_ledger SET input_tokens = ?, output_tokens = ?, '
    'thought_tokens = ?, billable_output_tokens = ?, cost_micro_usd = ?, '
    'status = ? WHERE id = ?',
    [
      charge.inputTokens,
      charge.outputTokens,
      charge.thoughtTokens,
      charge.billableOutputTokens,
      charge.costMicroUsd,
      status.wire,
      id,
    ],
  );

  /// Checks every cap and writes down a Workers AI call at its most [neurons]
  /// in one database transaction.
  ///
  /// Returns the pre-reservation totals alongside the inserted row `id`, or
  /// `null` when a cap prevented the reservation.
  Future<({int? id, int today, Map<String, int> calls})>
  reserveNeuronsIfAllowed({
    required String runId,
    required String stage,
    required String modelId,
    required int inputTokens,
    required int outputTokens,
    required int neurons,
    required int softStopNeurons,
    required int dailyCallCap,
    required int todayFloor,
    required int stageFloor,
    required DateTime now,
  }) async {
    const used = 'neurons_used';
    const from = 'FROM neuron_ledger WHERE utc_day = ?';
    final day = _dayOf(now);
    final [todayRows, callRows, inserted] = await _database.batch([
      Sql('SELECT ${_sum(used)} $from', [day]),
      Sql('$_calls $from GROUP BY stage', [day]),
      Sql(
        'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
        'input_tokens, output_tokens, neurons_used, created_at) '
        'SELECT ?, ?, ?, ?, CAST(? AS INTEGER), CAST(? AS INTEGER), '
        'CAST(? AS INTEGER), ? '
        'WHERE (SELECT coalesce(min($used), 0) >= 0 '
        'AND coalesce(sum($used), 0) >= 0 '
        'AND MAX(coalesce(sum($used), 0), CAST(? AS INTEGER)) + '
        'CAST(? AS INTEGER) <= CAST(? AS INTEGER) $from) '
        'AND MAX((SELECT count(*) $from AND stage = ?), '
        'CAST(? AS INTEGER)) < CAST(? AS INTEGER) '
        'RETURNING id',
        [
          day,
          runId,
          stage,
          modelId,
          inputTokens,
          outputTokens,
          neurons,
          formatUtcTimestamp(now),
          todayFloor,
          neurons,
          softStopNeurons,
          day,
          day,
          stage,
          stageFloor,
          dailyCallCap,
        ],
      ),
    ]);
    return (
      id: _optionalId(inserted),
      today: _total(todayRows),
      calls: _totals(callRows, 'stage'),
    );
  }

  /// Writes down a Workers AI call at its most [neurons].
  Future<int> reserveNeurons({
    required String runId,
    required String stage,
    required String modelId,
    required int inputTokens,
    required int outputTokens,
    required int neurons,
    required DateTime now,
  }) async => _id(
    await _database.run(
      'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
      'input_tokens, output_tokens, neurons_used, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?) RETURNING id',
      [
        _dayOf(now),
        runId,
        stage,
        modelId,
        inputTokens,
        outputTokens,
        neurons,
        formatUtcTimestamp(now),
      ],
    ),
  );

  /// Corrects the Workers AI call [id] to what it really used.
  Future<void> settleNeurons(
    int id, {
    required int inputTokens,
    required int outputTokens,
    required int neurons,
  }) => _database.run(
    'UPDATE neuron_ledger SET input_tokens = ?, output_tokens = ?, '
    'neurons_used = ? WHERE id = ?',
    [inputTokens, outputTokens, neurons, id],
  );

  /// What the month [utcMonth], written like `2027-01`, has used.
  Future<SpendMonth> month(String utcMonth) async {
    final [gemini, workers] = await _database.batch([
      Sql(
        'SELECT utc_day, sum(cost_micro_usd) AS total, '
        'min(cost_micro_usd) AS lowest, count(*) AS calls, '
        "sum(status != 'completed') AS unfinished FROM ai_spend_ledger "
        'WHERE utc_month = ? GROUP BY utc_day ORDER BY utc_day',
        [utcMonth],
      ),
      Sql(
        'SELECT utc_day, sum(neurons_used) AS total, '
        'min(neurons_used) AS lowest FROM neuron_ledger '
        'WHERE utc_day >= ? AND utc_day <= ? '
        'GROUP BY utc_day ORDER BY utc_day',
        ['$utcMonth-01', '$utcMonth-31'],
      ),
    ]);
    int sum(String column) => gemini.fold(
      0,
      (sum, row) => switch (row[column]) {
        final int count => sum + count,
        _ => throw unknownDatabaseAnswer,
      },
    );
    return SpendMonth(
      calls: sum('calls'),
      unfinishedCalls: sum('unfinished'),
      byDay: _totals(gemini, 'utc_day'),
      neuronsByDay: _totals(workers, 'utc_day'),
    );
  }

  static String _dayOf(DateTime now) =>
      formatUtcTimestamp(now).substring(0, 10);

  static String _monthOf(DateTime now) => _dayOf(now).substring(0, 7);

  static int _id(List<Row> rows) => switch (rows) {
    [{'id': final int id}] => id,
    _ => throw unknownDatabaseAnswer,
  };

  static int? _optionalId(List<Row> rows) => switch (rows) {
    [] => null,
    [{'id': final int id}] => id,
    _ => throw unknownDatabaseAnswer,
  };

  static int _total(List<Row> rows) => switch (rows) {
    [final row] => _totalOf(row),
    _ => throw unknownDatabaseAnswer,
  };

  static Map<String, int> _totals(List<Row> rows, String name) => {
    for (final row in rows)
      switch (row[name]) {
        final String key => key,
        _ => throw unknownDatabaseAnswer,
      }: _totalOf(
        row,
      ),
  };

  /// Reads a sum. A negative entry means the ledger cannot be trusted, and
  /// then nothing may be spent.
  static int _totalOf(Row row) => switch (row) {
    {'total': final int total, 'lowest': final int lowest}
        when total >= 0 && lowest >= 0 =>
      total,
    _ => throw unknownDatabaseAnswer,
  };
}
