/// The nightly run: steps 1 to 7, with the desk as the only state.
///
/// Every step reads its work from the desk and writes its results back, so
/// a run that is cut short loses nothing: the next run picks up where it
/// stopped. Batches still running at Google are remembered on the run
/// record and collected the next night instead of being paid for twice.
library;

import 'dart:math';

import 'package:chairside_gemini/chairside_gemini.dart';

import 'ai/batch_runner.dart';
import 'ai/candidate_record.dart';
import 'ai/drafting.dart';
import 'ai/fact_check.dart';
import 'ai/ledger.dart';
import 'ai/steps.dart';
import 'ai/triage.dart';
import 'desk/desk.dart';
import 'desk_enums.dart';
import 'intake.dart';
import 'sources/source_config.dart';

/// How many model requests of each step one UTC day may send, across the
/// full run and its follow-ups. With the batch prices in
/// config/gemini_models.json, the worst case for these defaults is about
/// $0.41 a day (docs/gemini-and-budget.md).
final class NightlyLimits {
  const NightlyLimits({
    this.triage = 60,
    this.drafts = 12,
    this.factChecks = 12,
  });

  final int triage;
  final int drafts;
  final int factChecks;
}

/// Runs intake against the desk's known keys.
typedef RunIntake = Future<IntakeResult> Function({
  required Set<String> knownUrlKeys,
  required Set<String> knownClusterKeys,
});

/// What a run did.
final class NightlyReport {
  NightlyReport(this.runId);

  final int runId;
  RunStatus status = RunStatus.succeeded;
  String? stopReason;

  /// Stored on the run record for the desk's Health screen.
  final Map<String, int> counts = {};

  /// Faults that mark a run failed even though it ran to the end, such as
  /// a batch with no readable answer. Shown as the run's stop reason.
  final List<String> problems = [];

  void add(String key, [int by = 1]) =>
      counts.update(key, (n) => n + by, ifAbsent: () => by);
}

/// One nightly run.
final class NightlyRun {
  NightlyRun({
    required this.desk,
    required this.sources,
    required this.intake,
    required this.api,
    required this.config,
    required this.prompts,
    this.limits = const NightlyLimits(),
    this.useIntake = true,
    this.useModels = true,
    this.retryUnreadable = false,
    this.intakeIfStaleAfter,
    this.githubRunId,
    this.pollEvery = const Duration(minutes: 2),
    this.maxWait = const Duration(minutes: 10),
    this.resumeWait = Duration.zero,
    this._sleep,
    this._now,
    void Function(String line)? log,
  }) : _log = log ?? _quiet;

  static void _quiet(String line) {}

  final Desk desk;
  final SourceList sources;
  final RunIntake intake;
  final BatchApi api;
  final GeminiModelConfig config;
  final PromptSet prompts;
  final NightlyLimits limits;

  /// False for a follow-up run that only collects batches and sends the
  /// next steps' work, without reading sources.
  final bool useIntake;

  /// False for an intake-only run that sends nothing to a model.
  final bool useModels;

  /// When false, a step that already had an unreadable batch earlier the
  /// same UTC day is skipped so follow-up runs do not keep resending the
  /// same broken batch within the daily cap. Set true for a manual run
  /// after deploying a fix.
  final bool retryUnreadable;

  /// When [useIntake] is false, still run intake if no enabled source was
  /// attempted within this window.
  final Duration? intakeIfStaleAfter;
  final String? githubRunId;
  final Duration pollEvery;

  /// How long each new batch is waited for. A batch still running after
  /// this is left for a later run, which keeps idle runner time (and so
  /// GitHub Actions minutes) low.
  final Duration maxWait;

  /// How long a batch from an earlier run is waited for. Zero checks once.
  final Duration resumeWait;
  final Future<void> Function(Duration)? _sleep;
  final DateTime Function()? _now;
  final void Function(String line) _log;

  Future<NightlyReport> run() async {
    final runId = await desk.startRun(githubRunId: githubRunId);
    final report = NightlyReport(runId);
    _log('Run $runId started.');
    try {
      var runIntake = useIntake;
      if (!runIntake && intakeIfStaleAfter != null) {
        final now = (_now ?? DateTime.now)().toUtc();
        final last = await desk.lastSourceAttempt();
        if (last == null || now.difference(last) >= intakeIfStaleAfter!) {
          runIntake = true;
          _log('Last intake attempt is stale or missing; running intake.');
        }
      }
      if (runIntake) await _intake(report);
      if (useModels) await _models(runId, report);
    } on SpendStop catch (stop) {
      report
        ..status = RunStatus.stopped
        ..stopReason = stop.reason;
      _log('Stopped by the spend guard: ${stop.reason}');
    } on Object catch (error) {
      report
        ..status = RunStatus.failed
        ..stopReason = _describe(error);
      _log('Failed: ${report.stopReason}');
    }
    if (report.problems.isNotEmpty) {
      report.stopReason = shortText(
        [?report.stopReason, ...report.problems].join(' '),
      );
      if (report.status != RunStatus.failed) {
        report.status = RunStatus.failed;
      }
      _log('Problems: ${report.problems.join(' ')}');
    }
    try {
      report.add('purged', await desk.purgeExpiredText());
    } on Object catch (error) {
      if (report.status == RunStatus.succeeded) {
        report
          ..status = RunStatus.failed
          ..stopReason = 'Purge failed: ${_describe(error)}';
      }
    }
    await desk.finishRun(
      runId,
      status: report.status,
      counts: report.counts,
      stopReason: report.stopReason,
    );
    _log('Run $runId ${report.status.wire}: ${report.counts}');
    return report;
  }

  /// Error text for the run record. Exceptions here come from the desk,
  /// the network or Gemini, whose messages never carry the API key.
  static String _describe(Object error) => shortText(switch (error) {
    GeminiException(:final message) => 'Gemini: $message',
    FormatException(:final message) => message,
    StateError(:final message) => message,
    _ => error.toString(),
  });

  Future<void> _intake(NightlyReport report) async {
    await desk.syncSources(sources.sources);
    final known = await desk.knownKeys();
    final result = await intake(
      knownUrlKeys: known.urlKeys,
      knownClusterKeys: known.clusterKeys,
    );
    await desk.recordSourceHealth(result.health);
    report
      ..add('sources_read', result.health.where((h) => h.ok).length)
      ..add('sources_failed', result.health.where((h) => !h.ok).length)
      ..add('new_items', result.report.candidates.length);
    for (final c in result.report.candidates) {
      report.add('new_${c.status.wire}');
    }
    report.add('stored', await desk.storeCandidates(result.report.candidates));
    _log(
      'Intake: ${result.report.candidates.length} new items, '
      '${result.report.active.length} for triage.',
    );
  }

  Future<void> _models(int runId, NightlyReport report) async {
    final runner = BatchRunner(
      api: api,
      config: config,
      ledger: desk.ledger(runId),
      sleep: _sleep,
      now: _now,
      pollEvery: pollEvery,
      maxWait: maxWait,
    );
    final steps = AiSteps(
      runner: runner,
      prompts: prompts,
      label: 'chairside-run-$runId',
      resumeWait: resumeWait,
      onBatchStarted: (batch) => desk.addPendingBatch(runId, batch),
    );

    // Batches from earlier nights first, so their work is not sent again.
    final busy = <String>{};
    final earlier = await desk.pendingBatches();
    for (final (_, batch) in earlier) {
      runner.carry(batch.name, batch.estimateMicros);
    }
    for (final (ownerRun, batch) in earlier) {
      final finished = await _resume(steps, batch, report);
      if (finished) {
        await desk.removePendingBatch(ownerRun, batch.name);
        report.add('batches_collected');
      } else {
        busy.addAll(batch.requests.map((r) => r.key));
      }
    }

    // A batch sent and collected tonight no longer needs remembering. Its
    // results are already in the desk.
    final settled = <PendingBatch>{};
    Future<void> settle() async {
      for (final batch in steps.started) {
        if (steps.stillRunning.contains(batch) || !settled.add(batch)) {
          continue;
        }
        await desk.removePendingBatch(runId, batch.name);
      }
    }

    // The limits are per UTC day, so follow-up runs only use what the
    // day has left. A step that already hit an unreadable batch today is
    // paused until the next UTC day unless [retryUnreadable] is set.
    final now = (_now ?? DateTime.now)().toUtc();
    final dayStart = DateTime.utc(now.year, now.month, now.day);
    final used = await desk.requestsSince(dayStart);
    final blocked = retryUnreadable
        ? const <AiJob>{}
        : await desk.unreadableJobsSince(dayStart);
    bool unreadableToday(AiJob job) =>
        !retryUnreadable &&
        (blocked.contains(job) ||
            (report.counts['${job.wire}_unreadable'] ?? 0) > 0);
    int left(AiJob job, int limit) {
      if (unreadableToday(job)) {
        _log(
          'Skipping ${job.wire}: an unreadable batch already occurred today.',
        );
        return 0;
      }
      return max(0, limit - (used[job] ?? 0));
    }

    SpendStop? scheduledStop;
    Future<void> tryScheduled(Future<void> Function() step) async {
      if (scheduledStop != null) return;
      try {
        await step();
      } on SpendStop catch (stop) {
        scheduledStop = stop;
      }
    }

    final triageLeft = left(AiJob.triage, limits.triage);
    final toTriage = triageLeft == 0
        ? const <DeskCandidate>[]
        : await desk.candidates(
            CandidateStatus.awaitingTriage,
            limit: triageLeft,
            excluding: busy,
          );
    final triageRecords = await _records(toTriage, report);
    if (triageRecords.isNotEmpty) {
      await tryScheduled(() async {
        await _applyTriage(await steps.triage(triageRecords), report);
        await settle();
      });
    }

    final draftsLeft = left(AiJob.draft, limits.drafts);
    final toDraft = draftsLeft == 0
        ? const <DeskCandidate>[]
        : await desk.candidates(
            CandidateStatus.awaitingDraft,
            limit: draftsLeft,
            excluding: busy,
          );
    final work = await _draftWork(toDraft, report);
    final redraftWork = [
      for (final item in work)
        if (item.$1.editorNote != null) item,
    ];
    final scheduledWork = [
      for (final item in work)
        if (item.$1.editorNote == null) item,
    ];
    if (redraftWork.isNotEmpty) {
      await _applyDrafts(
        steps,
        await steps.draft(redraftWork, kind: CallKind.editorRequest),
        report,
      );
      await settle();
    }
    if (scheduledWork.isNotEmpty && !unreadableToday(AiJob.draft)) {
      await tryScheduled(() async {
        await _applyDrafts(steps, await steps.draft(scheduledWork), report);
        await settle();
      });
    }

    final checksLeft = left(AiJob.factCheck, limits.factChecks);
    final toCheck = checksLeft == 0
        ? const <DraftAwaitingCheck>[]
        : await desk.draftsAwaitingFactCheck(
            limit: checksLeft,
            excluding: busy,
          );
    final redraftIds = {
      for (final item in toCheck)
        if (item.isRedraft) item.draftId,
    };
    final checks = await _checkWork(toCheck, report);
    final redraftChecks = [
      for (final item in checks)
        if (redraftIds.contains(item.key)) item,
    ];
    final scheduledChecks = [
      for (final item in checks)
        if (!redraftIds.contains(item.key)) item,
    ];
    if (redraftChecks.isNotEmpty) {
      await _applyFactChecks(
        await steps.factCheck(redraftChecks, kind: CallKind.editorRequest),
        report,
      );
      await settle();
    }
    if (scheduledChecks.isNotEmpty && !unreadableToday(AiJob.factCheck)) {
      await tryScheduled(() async {
        await _applyFactChecks(await steps.factCheck(scheduledChecks), report);
        await settle();
      });
    }

    report.add('batches_left_running', steps.stillRunning.length);
    if (scheduledStop != null) throw scheduledStop!;
  }

  /// Collects one earlier batch and applies what came back. Returns false
  /// when it is still running.
  Future<bool> _resume(
    AiSteps steps,
    PendingBatch batch,
    NightlyReport report,
  ) async {
    final keys = [for (final r in batch.requests) r.key];
    switch (batch.job) {
      case AiJob.triage:
        final rows = await desk.candidatesById(keys);
        final records = await _records(
          rows.where((c) => c.status == CandidateStatus.awaitingTriage),
          report,
        );
        final results = await steps.triage(records, resume: batch);
        await _applyTriage(results, report);
        return !steps.stillRunning.contains(batch);
      case AiJob.draft:
        final rows = await desk.candidatesById(keys);
        final work = await _draftWork(
          rows.where((c) => c.status == CandidateStatus.awaitingDraft),
          report,
        );
        final results = await steps.draft(work, resume: batch);
        await _applyDrafts(steps, results, report);
        return !steps.stillRunning.contains(batch);
      case AiJob.factCheck:
        final awaiting = [
          for (final key in keys) ?await desk.draftAwaitingCheck(key),
        ];
        final results = await steps.factCheck(
          await _checkWork(awaiting, report),
          resume: batch,
        );
        await _applyFactChecks(results, report);
        return !steps.stillRunning.contains(batch);
    }
  }

  Future<List<CandidateRecord>> _records(
    Iterable<DeskCandidate> rows,
    NightlyReport report,
  ) async {
    final records = <CandidateRecord>[];
    for (final row in rows) {
      try {
        records.add(row.toRecord(sources));
      } on StateError catch (error) {
        await desk.recordFailure(row.id, error.message);
        report.add('unreadable');
      }
    }
    return records;
  }

  Future<List<(CandidateRecord, TriageDecision)>> _draftWork(
    Iterable<DeskCandidate> rows,
    NightlyReport report,
  ) async {
    final work = <(CandidateRecord, TriageDecision)>[];
    for (final row in rows) {
      try {
        work.add((row.toRecord(sources), row.triageDecision));
      } on StateError catch (error) {
        await desk.recordFailure(row.id, error.message);
        report.add('unreadable');
      } on FormatException catch (error) {
        await desk.recordFailure(row.id, 'Stored triage: ${error.message}');
        report.add('unreadable');
      }
    }
    return work;
  }

  Future<List<DraftUnderCheck>> _checkWork(
    Iterable<DraftAwaitingCheck> drafts,
    NightlyReport report,
  ) async {
    final work = <DraftUnderCheck>[];
    for (final item in drafts) {
      try {
        work.add(
          DraftUnderCheck(
            key: item.draftId,
            record: item.candidate.toRecord(sources),
            draft: item.draft,
          ),
        );
      } on StateError {
        report.add('unreadable');
      }
    }
    return work;
  }

  /// Base error message without the trailing `(answer fields: ...)` list,
  /// so frequency counting groups identical failures even when models return
  /// keys in different orders.
  static String _baseError(String error) {
    final index = error.indexOf(' (answer fields: ');
    return index < 0 ? error : error.substring(0, index);
  }

  /// Whether [results] shows a batch-level fault: either every answer in a
  /// batch of at least two is unreadable, or at least three and at least
  /// half of the answers are unreadable.
  ///
  /// When true, unreadable answers do not cost their candidates an attempt
  /// (any readable answers in the same batch are still applied), the step
  /// counts `<step>_unreadable`, and the run is marked failed with the most
  /// common error so the Health screen and the GitHub run show it.
  ///
  /// One lone unreadable answer is treated as the candidate's own failure,
  /// so a candidate that always breaks its answer still retires.
  static bool _batchFault<T>(
    String step,
    String countKey,
    Map<String, StepResult<T>> results,
    NightlyReport report, {
    bool chargesAttempts = true,
  }) {
    final answered = [
      for (final result in results.values)
        if (!result.waiting) result,
    ];
    final unreadable = [
      for (final result in answered)
        if (result.unreadable) result,
    ];
    final isFault =
        unreadable.length >= 2 &&
        (unreadable.length == answered.length ||
            (unreadable.length >= 3 &&
                unreadable.length * 2 >= answered.length));
    if (!isFault) return false;

    final counts = <String, int>{};
    final samples = <String, String>{};
    for (final result in unreadable) {
      final full = result.error!;
      final base = _baseError(full);
      counts.update(base, (n) => n + 1, ifAbsent: () => 1);
      samples.putIfAbsent(base, () => full);
    }
    final topBase = counts.entries
        .reduce((a, b) => b.value > a.value ? b : a)
        .key;
    final common = samples[topBase]!;
    final prefix = unreadable.length == answered.length
        ? 'Every $step answer was unreadable '
              '(${unreadable.length} of ${answered.length})'
        : '${unreadable.length} of ${answered.length} $step answers were '
              'unreadable';
    final consequence = chargesAttempts
        ? 'so no candidate lost an attempt'
        : 'so those drafts wait for a later check';
    report
      ..add('${countKey}_unreadable', unreadable.length)
      ..problems.add('$prefix, $consequence: $common');
    return true;
  }

  Future<void> _applyTriage(
    Map<String, StepResult<TriageDecision>> results,
    NightlyReport report,
  ) async {
    final fault = _batchFault('triage', 'triage', results, report);
    for (final MapEntry(:key, :value) in results.entries) {
      if (value.waiting || (fault && value.unreadable)) continue;
      final decision = value.value;
      if (decision == null) {
        await desk.recordFailure(key, value.error!);
        report.add('triage_failed');
        continue;
      }
      await desk.recordTriage(key, decision);
      report.add(decision.isPatientNews ? 'triage_news' : 'triage_not_news');
    }
  }

  Future<void> _applyDrafts(
    AiSteps steps,
    Map<String, StepResult<AssessedDraft>> results,
    NightlyReport report,
  ) async {
    final fault = _batchFault('draft', 'draft', results, report);
    final model = config.modelFor(AiJob.draft.role);
    for (final MapEntry(:key, :value) in results.entries) {
      if (value.waiting || (fault && value.unreadable)) continue;
      final assessed = value.value;
      if (assessed == null) {
        await desk.recordFailure(key, value.error!);
        report.add('draft_failed');
        continue;
      }
      if (assessed.record.publishedOn == null) {
        await desk.recordFailure(key, 'The source has no publication date');
        report.add('draft_failed');
        continue;
      }
      final id = await desk.storeDraft(
        assessed,
        promptVersion: steps.draftPromptVersion,
        model: model,
      );
      if (id == null) continue;
      report.add('drafted');
      if (assessed.gate.passes) report.add('drafts_passing_gate');
    }
  }

  Future<void> _applyFactChecks(
    Map<String, StepResult<FactCheck>> results,
    NightlyReport report,
  ) async {
    final fault = _batchFault(
      'fact check',
      'fact_check',
      results,
      report,
      chargesAttempts: false,
    );
    for (final MapEntry(:key, :value) in results.entries) {
      if (value.waiting || (fault && value.unreadable)) continue;
      final check = value.value;
      if (check == null) {
        report.add('fact_check_failed');
        continue;
      }
      await desk.recordFactCheck(key, check);
      report
        ..add('fact_checked')
        ..add('fact_check_flags', check.flags);
    }
  }
}
