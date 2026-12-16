/// Steps 4 to 7 over a set of candidates, each as one batch.
library;

import 'dart:io';

import 'package:chairside_gemini/chairside_gemini.dart' show CallKind;
import 'package:chairside_rules/chairside_rules.dart' show Draft;

import 'batch_runner.dart';
import 'candidate_record.dart';
import 'drafting.dart';
import 'fact_check.dart';
import 'json_reading.dart';
import 'ledger.dart';
import 'prompts.dart';
import 'triage.dart';

/// A step's answer for one candidate: a value, why there is none, or
/// that its batch is still running.
final class StepResult<T> {
  const StepResult.ok(T this.value)
    : error = null,
      waiting = false,
      unreadable = false;

  /// A readable answer that a code check refused.
  const StepResult.refused(String this.error)
    : value = null,
      waiting = false,
      unreadable = false;

  /// No answer could be read: an API error for the request, no answer at
  /// all, or an answer that is not the JSON the schema asks for.
  const StepResult.unreadable(String this.error)
    : value = null,
      waiting = false,
      unreadable = true;

  /// The batch had not finished when the step stopped waiting. This is not
  /// a failure: a later run collects it.
  const StepResult.waiting(String this.error)
    : value = null,
      waiting = true,
      unreadable = false;

  final T? value;

  /// Why the step has no usable answer: an API error, invalid JSON, or a
  /// code check that refused the answer. The candidate is retried later.
  final String? error;
  final bool waiting;

  /// True when the failure came from the API or from the shape of the
  /// answer, not from a code check on a readable answer. When every answer
  /// in a batch is unreadable, the fault is the batch's, not the
  /// candidates' (see `NightlyRun`).
  final bool unreadable;

  bool get ok => error == null;
}

/// A code check refused an answer that was read without trouble. The
/// message is stored on the candidate as it is.
final class RefusedAnswer implements Exception {
  const RefusedAnswer(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A draft sent to the fact check: [key] names it in the batch (the desk's
/// draft id once stored).
final class DraftUnderCheck {
  const DraftUnderCheck({
    required this.key,
    required this.record,
    required this.draft,
  });

  final String key;
  final CandidateRecord record;
  final Draft draft;
}

/// The three prompts with their schemas.
final class PromptSet {
  const PromptSet({
    required this.triage,
    required this.draft,
    required this.factCheck,
  });

  /// Loads `triage.v1.md`, `draft.v1.md` and `fact_check.v1.md` (or the
  /// versions named) from [directory].
  factory PromptSet.load(
    String directory, {
    String triage = 'triage.v1',
    String draft = 'draft.v1',
    String factCheck = 'fact_check.v1',
  }) {
    final dir = Directory(directory);
    return PromptSet(
      triage: loadPrompt(dir, triage, triageSchema()),
      draft: loadPrompt(dir, draft, draftSchema()),
      factCheck: loadPrompt(dir, factCheck, factCheckSchema()),
    );
  }

  final PromptFile triage;
  final PromptFile draft;
  final PromptFile factCheck;
}

/// A batch Google accepted but this run has not collected. The desk keeps
/// it so the next run can collect it instead of paying twice.
final class PendingBatch {
  const PendingBatch({
    required this.job,
    required this.name,
    required this.estimateMicros,
    required this.requests,
  });

  /// Reads the form [toJson] writes. Throws [FormatException].
  factory PendingBatch.fromJson(String name, Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('A pending batch must be an object');
    }
    final job = AiJob.values.where((j) => j.wire == json['job']).firstOrNull;
    final estimate = json['estimate_micros'];
    final requests = json['requests'];
    if (job == null || estimate is! int || requests is! List<Object?>) {
      throw FormatException('Pending batch $name is incomplete');
    }
    return PendingBatch(
      job: job,
      name: name,
      estimateMicros: estimate,
      requests: [
        for (final entry in requests)
          switch (entry) {
            [final String key, final String? candidateId] => (
              key: key,
              candidateId: candidateId,
            ),
            _ => throw FormatException('Pending batch $name has a bad entry'),
          },
      ],
    );
  }

  final AiJob job;
  final String name;

  /// The estimate the spend guard approved, counted until collected.
  final int estimateMicros;

  /// Request keys in the order sent, with each one's desk candidate.
  final List<({String key, String? candidateId})> requests;

  /// A list rather than an object for the requests, because the desk
  /// stores JSON as jsonb, which does not keep key order.
  Map<String, Object?> toJson() => {
    'job': job.wire,
    'estimate_micros': estimateMicros,
    'requests': [
      for (final r in requests) [r.key, r.candidateId],
    ],
  };
}

/// Runs triage, drafting and the fact check as batches.
///
/// Each step either sends a new batch or, given `resume`, collects one an
/// earlier run sent. Records and drafts are matched to answers by key.
final class AiSteps {
  AiSteps({
    required this.runner,
    required this.prompts,
    String? label,
    this.onBatchStarted,
    this.resumeWait = const Duration(minutes: 20),
  }) : label = label ?? 'chairside';

  final BatchRunner runner;
  final PromptSet prompts;

  /// Prefix for batch display names.
  final String label;

  /// Called as soon as a batch is accepted, so the desk can remember it.
  final Future<void> Function(PendingBatch batch)? onBatchStarted;

  /// How long to wait for a batch from an earlier run.
  final Duration resumeWait;

  /// Batches this object sent, in order.
  final List<PendingBatch> started = [];

  /// Batches that were still running when their step stopped waiting.
  final List<PendingBatch> stillRunning = [];

  Future<Map<String, StepResult<TriageDecision>>> triage(
    List<CandidateRecord> records, {
    PendingBatch? resume,
  }) async {
    final outcome = await _outcome(
      AiJob.triage,
      resume,
      () => {
        for (final record in records)
          record.key: (
            candidateId: record.candidateId,
            request: triageRequest(prompts.triage, record),
          ),
      },
    );
    return {
      for (final record in records)
        record.key: _read(outcome, record.key, (text) {
          final decision = settleTriage(TriageDecision.parse(text), record);
          final problems = triageProblems(decision, record);
          if (problems.isNotEmpty) {
            throw RefusedAnswer('Triage refused: ${problems.join('; ')}');
          }
          return decision;
        }),
    };
  }

  Future<Map<String, StepResult<AssessedDraft>>> draft(
    List<(CandidateRecord, TriageDecision)> work, {
    PendingBatch? resume,
    CallKind kind = CallKind.scheduled,
  }) async {
    final outcome = await _outcome(
      AiJob.draft,
      resume,
      kind: kind,
      () => {
        for (final (record, decision) in work)
          record.key: (
            candidateId: record.candidateId,
            request: draftRequest(prompts.draft, record, decision),
          ),
      },
    );
    return {
      for (final (record, decision) in work)
        record.key: _read(
          outcome,
          record.key,
          (text) => assessDraft(DraftOutput.parse(text), record, decision),
        ),
    };
  }

  Future<Map<String, StepResult<FactCheck>>> factCheck(
    List<DraftUnderCheck> drafts, {
    PendingBatch? resume,
    CallKind kind = CallKind.scheduled,
  }) async {
    final outcome = await _outcome(
      AiJob.factCheck,
      resume,
      kind: kind,
      () => {
        for (final item in drafts)
          item.key: (
            candidateId: item.record.candidateId,
            request: factCheckRequest(
              prompts.factCheck,
              item.record,
              item.draft,
            ),
          ),
      },
    );
    return {
      for (final item in drafts)
        item.key: _read(
          outcome,
          item.key,
          (text) => parseFactCheck(text, item.record.sourceRecord),
        ),
    };
  }

  /// The prompt ids stored with each draft.
  String get draftPromptVersion =>
      '${prompts.draft.id}, ${prompts.factCheck.id}';

  Future<BatchOutcome?> _outcome(
    AiJob job,
    PendingBatch? resume,
    Map<String, KeyedRequest> Function() build, {
    CallKind kind = CallKind.scheduled,
  }) async {
    if (resume != null) {
      if (resume.job != job) {
        throw ArgumentError.value(resume.job, 'resume', 'is not a $job batch');
      }
      final outcome = await runner.collect(
        job: job,
        name: resume.name,
        candidates: {for (final r in resume.requests) r.key: r.candidateId},
        wait: resumeWait,
      );
      if (outcome.stillRunning) stillRunning.add(resume);
      return outcome;
    }
    final requests = build();
    if (requests.isEmpty) return null;
    final sent = [
      for (final MapEntry(:key, :value) in requests.entries)
        (key: key, candidateId: value.candidateId),
    ];
    PendingBatch? pending;
    final outcome = await runner.run(
      job: job,
      displayName: kind == CallKind.editorRequest
          ? '$label-redraft-${job.wire}'
          : '$label-${job.wire}',
      requests: requests,
      kind: kind,
      onCreated: (name, estimate) async {
        final batch = PendingBatch(
          job: job,
          name: name,
          estimateMicros: estimate,
          requests: sent,
        );
        pending = batch;
        started.add(batch);
        await onBatchStarted?.call(batch);
      },
    );
    if (outcome.stillRunning && pending != null) stillRunning.add(pending!);
    return outcome;
  }

  static StepResult<T> _read<T>(
    BatchOutcome? outcome,
    String key,
    T Function(String text) parse,
  ) {
    if (outcome == null) return const StepResult.unreadable('Not sent');
    if (outcome.stillRunning) {
      return StepResult.waiting('Batch ${outcome.name} is still running');
    }
    final result = outcome.results[key];
    if (result == null) {
      return StepResult.unreadable(outcome.errors[key] ?? 'No answer');
    }
    try {
      return StepResult.ok(parse(result.text));
    } on RefusedAnswer catch (refusal) {
      return StepResult.refused(refusal.message);
    } on FormatException catch (error) {
      return StepResult.unreadable(_withFields(error.message, result.text));
    } on ArgumentError catch (error) {
      return StepResult.unreadable(
        _withFields('${error.message}', result.text),
      );
    }
  }

  /// [message], followed by the answer's top-level field names when it is
  /// a JSON object, so a stored failure shows what came back.
  static String _withFields(String message, String text) {
    final fields = answerFields(text);
    return fields.isEmpty
        ? message
        : '$message (answer fields: ${fields.join(', ')})';
  }
}
