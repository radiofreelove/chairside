/// Running one step as a Gemini batch, inside the spend guard.
library;

import 'package:chairside_gemini/chairside_gemini.dart';

import 'ledger.dart';

/// The batch calls the runner needs. [GeminiBatchApi] is the real one.
abstract interface class BatchApi {
  Future<BatchJob> createBatch({
    required String model,
    required String displayName,
    required Map<String, GenerateRequest> requests,
  });

  Future<BatchJob> getBatch(String name, {List<String> keysInOrder});

  Future<void> cancelBatch(String name);
}

/// [BatchApi] over a [GeminiClient].
final class GeminiBatchApi implements BatchApi {
  const GeminiBatchApi(this._client);

  final GeminiClient _client;

  @override
  Future<BatchJob> createBatch({
    required String model,
    required String displayName,
    required Map<String, GenerateRequest> requests,
  }) => _client.createBatch(
    model: model,
    displayName: displayName,
    requests: requests,
  );

  @override
  Future<BatchJob> getBatch(
    String name, {
    List<String> keysInOrder = const [],
  }) => _client.getBatch(name, keysInOrder: keysInOrder);

  @override
  Future<void> cancelBatch(String name) => _client.cancelBatch(name);
}

/// The spend guard refused a batch. Nothing was sent.
final class SpendStop implements Exception {
  const SpendStop(this.reason);

  final String reason;

  @override
  String toString() => 'SpendStop: $reason';
}

/// One request in a batch: the desk candidate it is for, and the request.
typedef KeyedRequest = ({String? candidateId, GenerateRequest request});

/// What became of a batch.
final class BatchOutcome {
  const BatchOutcome({
    required this.name,
    required this.state,
    required this.results,
    required this.errors,
    this.jobError,
  });

  final String name;
  final BatchState state;

  /// Completed answers by request key.
  final Map<String, GenerateResult> results;

  /// Requests that failed or were cut short, by key, with why.
  final Map<String, String> errors;

  /// The job-level error, when the whole batch failed.
  final String? jobError;

  /// The batch had not finished when the runner stopped waiting. It keeps
  /// running at Google; [BatchRunner.collect] reads it later.
  bool get stillRunning => !state.finished;
}

/// Sends batches, waits for them, and writes the ledger.
///
/// Before each batch the runner adds up a deliberately high estimate (the
/// input at about three characters a token, and every request using its
/// whole output allowance) and asks the [SpendGuard] whether the month can
/// afford it. Batches it is still waiting on count against the month too.
final class BatchRunner {
  BatchRunner({
    required this.api,
    required this.config,
    required this.ledger,
    Future<void> Function(Duration)? sleep,
    DateTime Function()? now,
    this.pollEvery = const Duration(minutes: 2),
    this.maxWait = const Duration(hours: 4),
  }) : _sleep = sleep ?? Future<void>.delayed,
       _now = now ?? DateTime.now;

  final BatchApi api;
  final GeminiModelConfig config;
  final SpendLedger ledger;
  final Duration pollEvery;

  /// How long one call to [run] waits before handing back a running batch.
  final Duration maxWait;
  final Future<void> Function(Duration) _sleep;
  final DateTime Function() _now;

  /// Estimates for batches sent but not yet collected.
  final Map<String, int> _uncollected = {};

  /// The upper-bound cost of [requests] on [model] as a batch.
  int estimateMicros(String model, Iterable<GenerateRequest> requests) {
    var total = 0;
    for (final request in requests) {
      total += config.pricing.costMicros(
        model,
        TokenUsage(
          promptTokens: request.estimatedInputTokens,
          outputTokens: request.maxOutputTokens,
        ),
        batch: true,
      );
    }
    return total;
  }

  /// Sends [requests] as one batch for [job] and waits for it.
  ///
  /// Throws [SpendStop] when the guard refuses; nothing is sent then.
  ///
  /// [onCreated] runs as soon as Google accepts the batch, before any
  /// waiting, so the desk can remember it even if this run is cut short.
  Future<BatchOutcome> run({
    required AiJob job,
    required String displayName,
    required Map<String, KeyedRequest> requests,
    CallKind kind = CallKind.scheduled,
    Future<void> Function(String name, int estimateMicros)? onCreated,
  }) async {
    if (requests.isEmpty) {
      throw ArgumentError.value(requests, 'requests', 'must not be empty');
    }
    final model = config.modelFor(job.role);
    final estimate = estimateMicros(
      model,
      requests.values.map((r) => r.request),
    );
    final pending = _uncollected.values.fold<int>(0, (a, b) => a + b);
    final decision = config.guard.check(
      monthToDateMicros: await ledger.monthToDateMicros() + pending,
      estimatedMicros: estimate,
      kind: kind,
    );
    if (!decision.allowed) throw SpendStop(decision.reason);

    final created = await api.createBatch(
      model: model,
      displayName: displayName,
      requests: {
        for (final MapEntry(:key, :value) in requests.entries)
          key: value.request,
      },
    );
    _uncollected[created.name] = estimate;
    if (onCreated != null) await onCreated(created.name, estimate);
    return collect(
      job: job,
      name: created.name,
      candidates: {
        for (final MapEntry(:key, :value) in requests.entries)
          key: value.candidateId,
      },
    );
  }

  /// Counts a batch an earlier run sent, and has not collected, against
  /// the month until [collect] reads it.
  void carry(String name, int estimateMicros) {
    _uncollected[name] = estimateMicros;
  }

  /// Waits up to [maxWait] for batch [name], then writes its ledger rows
  /// and returns its results. [candidates] maps each request key, in the
  /// order sent, to its desk candidate.
  Future<BatchOutcome> collect({
    required AiJob job,
    required String name,
    required Map<String, String?> candidates,
    Duration? wait,
  }) async {
    final model = config.modelFor(job.role);
    final keys = candidates.keys.toList();
    final deadline = _now().add(wait ?? maxWait);
    var current = await api.getBatch(name, keysInOrder: keys);
    while (!current.state.finished && _now().isBefore(deadline)) {
      await _sleep(pollEvery);
      current = await api.getBatch(name, keysInOrder: keys);
    }
    if (!current.state.finished) {
      return BatchOutcome(
        name: name,
        state: current.state,
        results: const {},
        errors: const {},
      );
    }
    _uncollected.remove(name);

    final results = <String, GenerateResult>{};
    final errors = <String, String>{};
    final byKey = {for (final item in current.items) item.key: item};
    for (final key in keys) {
      final item = byKey[key];
      final result = item?.result;
      if (result == null) {
        errors[key] = item?.error ?? 'No response (${current.state.name})';
        await ledger.record(
          LedgerEntry(
            job: job,
            model: model,
            usage: TokenUsage.zero,
            costMicros: 0,
            isBatch: true,
            batchName: name,
            candidateId: candidates[key],
            ok: false,
          ),
        );
        continue;
      }
      if (result.completed) {
        results[key] = result;
      } else {
        errors[key] =
            'Incomplete answer (${result.blockReason ?? result.finishReason ?? 'no finish reason'})';
      }
      await ledger.record(
        LedgerEntry(
          job: job,
          model: model,
          modelVersion: result.modelVersion,
          usage: result.usage,
          costMicros: config.pricing.costMicros(
            model,
            result.usage,
            batch: true,
            modelVersion: result.modelVersion,
          ),
          isBatch: true,
          batchName: name,
          candidateId: candidates[key],
          ok: result.completed,
        ),
      );
    }
    return BatchOutcome(
      name: name,
      state: current.state,
      results: results,
      errors: errors,
      jobError: current.error,
    );
  }
}
