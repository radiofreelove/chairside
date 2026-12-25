import 'dart:math' as math;

import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../logging/public_exception.dart';
import '../storage/d1_client.dart';
import '../storage/spend_ledger.dart';
import 'ai_models.dart';

/// A paid call was not sent, because it could have passed a spending cap.
final class BudgetStopException implements PublicException {
  /// Creates an exception for [decision].
  const BudgetStopException(this.decision);

  /// The cap that stood in the way.
  final SpendDecision decision;

  @override
  String toString() =>
      'The spending guard stopped a Gemini call (${decision.wire}).';
}

/// A Workers AI call was not sent, because the day's Neurons are used up.
final class NeuronStopException implements PublicException {
  /// Creates an exception.
  const NeuronStopException(this.softStop);

  /// The limit that stood in the way.
  final int softStop;

  @override
  String toString() => 'The day would pass the soft stop of $softStop Neurons.';
}

/// A stage has made all the calls that one day allows.
final class CallCapException implements PublicException {
  /// Creates an exception for [stage].
  const CallCapException(this.stage);

  /// The stage that is done for the day.
  final String stage;

  @override
  String toString() => 'The stage $stage has used all its calls for today.';
}

/// A Gemini call that may be sent. Its worst case is already in the ledger.
@immutable
final class ReservedCall {
  const ReservedCall._({
    required this._id,
    required this._pricing,
    required this._maxOutputTokens,
    required this.worstCase,
    required this.decision,
  });

  final int _id;
  final GeminiPricing _pricing;
  final int _maxOutputTokens;

  /// What the call costs at most.
  final GeminiCharge worstCase;

  /// The guard's answer, for the last check before the call is sent.
  final SpendDecision decision;
}

/// Decides before every Gemini call whether there is money for it.
///
/// The ledger in the database is asked each time. If it does not answer, or
/// answers nonsense, the error goes to the caller and nothing is sent.
final class SpendBudgetGuard {
  /// Creates a guard for the run [runId].
  SpendBudgetGuard({
    required this._ledger,
    required this.caps,
    required this.runId,
    required this._now,
  });

  final SpendLedger _ledger;

  /// The caps in force.
  final SpendCaps caps;

  /// The run that the calls belong to.
  final String runId;

  final DateTime Function() _now;
  final _turns = _Turns();
  final _today = _Tally();
  final _month = _Tally();
  final _calls = <String, _Tally>{};

  /// What the month has cost, as far as this run knows.
  int get spentThisMonthMicroUsd => _month.latest;

  /// What this run has cost.
  int get spentByRunMicroUsd => _month.own;

  /// How many more calls [stage] can make today.
  Future<int> callsLeft({required GeminiRole role, required String stage}) =>
      _turns.take(() async {
        final use = await _ledger.geminiUse(now: _now());
        return math.max(0, role.dailyCallCap - _madeWith(stage, use.calls));
      });

  int _floorOf(String stage) => _calls[stage]?.floor ?? 0;

  int _made(String stage, Map<String, int> calls) =>
      (_calls[stage] ??= _Tally()).read(calls[stage] ?? 0);

  /// The calls of [stage] and of every stage that shares its cap.
  int _madeWith(String stage, Map<String, int> calls) =>
      [for (final each in stagesOf(stage)) _made(each, calls)].sum;

  /// Reserves a call of [requestBytes] for [stage].
  ///
  /// Calls that arrive together are decided one after another, so two of them
  /// can never take the same money. A [stageCap] limits one stage of a role
  /// that has several.
  Future<ReservedCall> checkBeforeCall({
    required GeminiRole role,
    required String stage,
    required int requestBytes,
    int? stageCap,
  }) => _turns.take(() async {
    final inputTokens = estimateMaxInputTokens(requestBytes);
    final worstCase = geminiCostFor(
      usage: null,
      estimatedMaxInputTokens: inputTokens,
      maxOutputTokens: role.maxOutputTokens,
      pricing: role.pricing,
    );
    if (worstCase.costMicroUsd > caps.perCallMicroUsd) {
      throw const BudgetStopException(SpendDecision.overPerCallCap);
    }

    final now = _now();
    final result = await _ledger.reserveGeminiIfAllowed(
      runId: runId,
      stage: stage,
      modelId: role.modelId,
      thinkingLevel: role.thinkingLevel,
      worstCase: worstCase,
      caps: caps,
      dailyCallCap: role.dailyCallCap,
      sharedStageFloors: {
        for (final each in stagesOf(stage)) each: _floorOf(each),
      },
      stageCap: stageCap,
      todayFloor: _today.floor,
      monthFloor: _month.floor,
      now: now,
    );

    final today = _today.read(result.today);
    final month = _month.read(result.month);
    if (_madeWith(stage, result.calls) >= role.dailyCallCap ||
        (stageCap != null && _made(stage, result.calls) >= stageCap)) {
      throw CallCapException(stage);
    }

    final decision = caps.decide(
      spentTodayMicroUsd: today,
      spentThisMonthMicroUsd: month,
      worstCaseMicroUsd: worstCase.costMicroUsd,
    );
    if (decision != SpendDecision.allowed) throw BudgetStopException(decision);

    final id = result.id;
    if (id == null) throw unknownDatabaseAnswer;

    _today.add(worstCase.costMicroUsd);
    _month.add(worstCase.costMicroUsd);
    _calls[stage]!.add(1);
    return ReservedCall._(
      id: id,
      pricing: role.pricing,
      maxOutputTokens: role.maxOutputTokens,
      worstCase: worstCase,
      decision: decision,
    );
  });

  /// The stages that share one daily cap with [stage].
  static Set<String> stagesOf(String stage) =>
      const {'draft', 'repair'}.contains(stage)
      ? const {'draft', 'repair'}
      : {stage};

  /// Corrects a call to its real cost. Without [usage] it stays at the worst.
  Future<void> settle(
    ReservedCall call,
    GeminiUsage? usage,
    AiCallStatus status,
  ) => _settle(
    call,
    geminiCostFor(
      usage: usage,
      estimatedMaxInputTokens: call.worstCase.inputTokens,
      maxOutputTokens: call._maxOutputTokens,
      pricing: call._pricing,
    ),
    status,
  );

  /// Notes that a call was turned away before a model saw it.
  Future<void> settleRefused(ReservedCall call) =>
      _settle(call, _nothing, AiCallStatus.apiError);

  static const _nothing = GeminiCharge(
    inputTokens: 0,
    outputTokens: 0,
    thoughtTokens: 0,
    billableOutputTokens: 0,
    costMicroUsd: 0,
  );

  Future<void> _settle(
    ReservedCall call,
    GeminiCharge charge,
    AiCallStatus status,
  ) async {
    await _ledger.settleGemini(call._id, charge: charge, status: status);
    final difference = charge.costMicroUsd - call.worstCase.costMicroUsd;
    _today.add(difference);
    _month.add(difference);
  }
}

/// A Workers AI call that may be sent.
@immutable
final class ReservedNeurons {
  const ReservedNeurons._(this._id, this._pricing, this.neurons);

  final int _id;
  final NeuronPricing _pricing;

  /// The most that the call can use.
  final int neurons;
}

/// Decides before every Workers AI call whether the free quota allows it.
final class NeuronBudgetGuard {
  /// Creates a guard for the run [runId].
  NeuronBudgetGuard({
    required this._ledger,
    required this.caps,
    required this.runId,
    required this._now,
  });

  final SpendLedger _ledger;

  /// The budget in force.
  final NeuronBudgetCaps caps;

  /// The run that the calls belong to.
  final String runId;

  final DateTime Function() _now;
  final _turns = _Turns();
  final _today = _Tally();
  final _calls = <String, _Tally>{};

  /// What the day has used, as far as this run knows.
  int get usedTodayNeurons => _today.latest;

  /// What this run has used.
  int get usedByRunNeurons => _today.own;

  /// How many more calls the auditor in [role] can make today.
  Future<int> callsLeft(AuditorRole role) => minCallsLeft([role]);

  /// The fewest calls remaining today across all [roles].
  Future<int> minCallsLeft(Iterable<AuditorRole> roles) =>
      _turns.take(() async {
        final roleList = roles.toList(growable: false);
        if (roleList.isEmpty) return 0;
        final use = await _ledger.neuronUse(now: _now());
        var fewest = math.max(
          0,
          roleList.first.dailyCallCap - _made(roleList.first.stage, use.calls),
        );
        for (final role in roleList.skip(1)) {
          final left = math.max(
            0,
            role.dailyCallCap - _made(role.stage, use.calls),
          );
          if (left < fewest) fewest = left;
        }
        return fewest;
      });

  int _floorOf(String stage) => _calls[stage]?.floor ?? 0;

  int _made(String stage, Map<String, int> calls) =>
      (_calls[stage] ??= _Tally()).read(calls[stage] ?? 0);

  /// Reserves a call of [requestBytes] to [model].
  Future<ReservedNeurons> checkBeforeCall({
    required AuditorRole role,
    required AuditorModel model,
    required int requestBytes,
  }) => _turns.take(() async {
    final now = _now();
    final stage = role.stage;
    final inputTokens = estimateMaxInputTokens(requestBytes);
    final neurons = model.pricing.neuronsFor(
      inputTokens: inputTokens,
      outputTokens: role.maxOutputTokens,
    );
    final result = await _ledger.reserveNeuronsIfAllowed(
      runId: runId,
      stage: stage,
      modelId: model.modelId,
      inputTokens: inputTokens,
      outputTokens: role.maxOutputTokens,
      neurons: neurons,
      softStopNeurons: caps.softStopNeurons,
      dailyCallCap: role.dailyCallCap,
      todayFloor: _today.floor,
      stageFloor: _floorOf(stage),
      now: now,
    );
    final today = _today.read(result.today);
    if (_made(stage, result.calls) >= role.dailyCallCap) {
      throw CallCapException(stage);
    }
    if (!caps.allows(usedToday: today, worstCase: neurons)) {
      throw NeuronStopException(caps.softStopNeurons);
    }
    final id = result.id;
    if (id == null) throw unknownDatabaseAnswer;

    _today.add(neurons);
    _calls[stage]!.add(1);
    return ReservedNeurons._(id, model.pricing, neurons);
  });

  /// Corrects a call to what it really used.
  Future<void> settle(
    ReservedNeurons call, {
    required int inputTokens,
    required int outputTokens,
  }) async {
    final neurons = call._pricing.neuronsFor(
      inputTokens: inputTokens,
      outputTokens: outputTokens,
    );
    await _ledger.settleNeurons(
      call._id,
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      neurons: neurons,
    );
    _today.add(neurons - call.neurons);
  }

  /// Notes that a call was turned away before a model saw it.
  Future<void> settleRefused(ReservedNeurons call) =>
      settle(call, inputTokens: 0, outputTokens: 0);
}

/// Lets one decision finish before the next one starts.
final class _Turns {
  Future<void> _last = Future.value();

  Future<T> take<T>(Future<T> Function() decide) {
    final turn = _last.then((_) => decide());
    _last = turn.then((_) {}, onError: (Object _) {});
    return turn;
  }
}

/// A total from the ledger that can never fall below what this run knows.
final class _Tally {
  int? _atStart;

  /// What this run added.
  int own = 0;

  /// The best known total.
  int latest = 0;

  /// The lowest total that [read] can return, from what this run already knows.
  int get floor => _atStart == null ? 0 : math.max(0, _atStart! + own);

  int read(int fromLedger) =>
      latest = math.max(fromLedger, (_atStart ??= fromLedger) + own);

  void add(int amount) {
    own += amount;
    latest += amount;
  }
}
