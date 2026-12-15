/// Steps 4 to 7 over a set of candidates, each as one batch.
library;

import 'dart:io';

import 'batch_runner.dart';
import 'candidate_record.dart';
import 'drafting.dart';
import 'fact_check.dart';
import 'ledger.dart';
import 'prompts.dart';
import 'triage.dart';

/// A step's answer for one candidate: a value, or why there is none.
final class StepResult<T> {
  const StepResult.ok(T this.value) : error = null;
  const StepResult.failed(String this.error) : value = null;

  final T? value;

  /// Why the step has no usable answer: an API error, invalid JSON, or a
  /// code check that refused the answer. The candidate is retried later.
  final String? error;

  bool get ok => error == null;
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

/// The batches still running when a step stopped waiting, so the next
/// run can collect them.
final class RunningBatch {
  const RunningBatch(this.job, this.name, this.candidates);

  final AiJob job;
  final String name;
  final Map<String, String?> candidates;
}

/// Runs triage, drafting and the fact check as batches.
final class AiSteps {
  AiSteps({required this.runner, required this.prompts, String? label})
    : label = label ?? 'chairside';

  final BatchRunner runner;
  final PromptSet prompts;

  /// Prefix for batch display names.
  final String label;

  /// Batches that were still running when their step stopped waiting.
  final List<RunningBatch> stillRunning = [];

  Future<Map<String, StepResult<TriageDecision>>> triage(
    List<CandidateRecord> records,
  ) async {
    final outcome = await _run(AiJob.triage, {
      for (final record in records)
        record.key: (
          candidateId: record.candidateId,
          request: triageRequest(prompts.triage, record),
        ),
    });
    return {
      for (final record in records)
        record.key: _read(outcome, record.key, (text) {
          final decision = settleTriage(TriageDecision.parse(text), record);
          final problems = triageProblems(decision, record);
          if (problems.isNotEmpty) {
            throw FormatException('Triage refused: ${problems.join('; ')}');
          }
          return decision;
        }),
    };
  }

  Future<Map<String, StepResult<AssessedDraft>>> draft(
    List<(CandidateRecord, TriageDecision)> work,
  ) async {
    final outcome = await _run(AiJob.draft, {
      for (final (record, decision) in work)
        record.key: (
          candidateId: record.candidateId,
          request: draftRequest(prompts.draft, record, decision),
        ),
    });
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
    List<AssessedDraft> drafts,
  ) async {
    final outcome = await _run(AiJob.factCheck, {
      for (final assessed in drafts)
        assessed.record.key: (
          candidateId: assessed.record.candidateId,
          request: factCheckRequest(
            prompts.factCheck,
            assessed.record,
            assessed.draft,
          ),
        ),
    });
    return {
      for (final assessed in drafts)
        assessed.record.key: _read(
          outcome,
          assessed.record.key,
          (text) => parseFactCheck(text, assessed.record.sourceRecord),
        ),
    };
  }

  /// The prompt ids stored with each draft.
  String get draftPromptVersion =>
      '${prompts.draft.id}, ${prompts.factCheck.id}';

  Future<BatchOutcome?> _run(
    AiJob job,
    Map<String, KeyedRequest> requests,
  ) async {
    if (requests.isEmpty) return null;
    final outcome = await runner.run(
      job: job,
      displayName: '$label-${job.wire}',
      requests: requests,
    );
    if (outcome.stillRunning) {
      stillRunning.add(
        RunningBatch(job, outcome.name, {
          for (final MapEntry(:key, :value) in requests.entries)
            key: value.candidateId,
        }),
      );
    }
    return outcome;
  }

  static StepResult<T> _read<T>(
    BatchOutcome? outcome,
    String key,
    T Function(String text) parse,
  ) {
    if (outcome == null) return const StepResult.failed('Not sent');
    if (outcome.stillRunning) {
      return StepResult.failed('Batch ${outcome.name} is still running');
    }
    final result = outcome.results[key];
    if (result == null) {
      return StepResult.failed(outcome.errors[key] ?? 'No answer');
    }
    try {
      return StepResult.ok(parse(result.text));
    } on FormatException catch (error) {
      return StepResult.failed(error.message);
    } on ArgumentError catch (error) {
      return StepResult.failed('${error.message}');
    }
  }
}
