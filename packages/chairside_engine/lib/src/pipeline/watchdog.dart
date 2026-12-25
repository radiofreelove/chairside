import 'package:chairside_core/chairside_core.dart';

import '../alerts/alert.dart';
import '../alerts/alert_desk.dart';
import '../storage/pipeline_stores.dart';
import '../storage/run_log.dart';

/// Looks once a day at what the month has cost and whether the other jobs
/// still do their work.
final class Watchdog {
  /// Creates a watchdog.
  Watchdog({
    required this._runId,
    required this._stores,
    required this._caps,
    required this._alerts,
    required this._now,
  });

  final String _runId;
  final PipelineStores _stores;
  final SpendCaps _caps;
  final AlertDesk _alerts;
  final DateTime Function() _now;

  /// The daily run may miss one day.
  static const _dailyLimit = Duration(days: 2);

  /// The weekly sweep may miss one week.
  static const _sweepLimit = Duration(days: 14);

  /// Raises an alert for everything that needs a look.
  Future<void> run() =>
      _stores.runs.record(_runId, JobType.watchdog, now: _now, work: _look);

  Future<Map<String, int>> _look() async {
    final month = '${CalendarDate.fromInstant(_now())}'.substring(0, 7);
    final spendFuture = _stores.ledger.month(month);
    final healthFuture = _stores.runs.health();
    await Future.wait([spendFuture, healthFuture]);
    final spent = (await spendFuture).microUsd;
    final health = await healthFuture;
    final alerts = [
      if (_caps.isAtWarning(spent))
        Alert.spendWarning(month: month, spentMicroUsd: spent, caps: _caps),
      if (_caps.isAtHardStop(spent))
        Alert.spendHalted(month: month, spentMicroUsd: spent, caps: _caps),
      if (health.dailyFailuresInARow >= 2)
        Alert.pipelineHealth(PipelineProblem.repeatedFailure),
      if (_isOverdue(health.dailyLastSuccess, health.firstStart, _dailyLimit))
        Alert.pipelineHealth(PipelineProblem.staleDaily),
      if (_isOverdue(health.sweepLastSuccess, health.firstStart, _sweepLimit))
        Alert.pipelineHealth(PipelineProblem.staleSweep),
    ];
    for (final alert in alerts) {
      await _alerts.raise(alert);
    }
    return {'alerts': alerts.length};
  }

  /// Whether a job has not done its work for longer than [limit].
  ///
  /// A job that never did is measured from [firstStart], the very first run of
  /// any kind.
  bool _isOverdue(DateTime? lastSuccess, DateTime? firstStart, Duration limit) {
    final since = lastSuccess ?? firstStart;
    return since != null && _now().difference(since) > limit;
  }
}
