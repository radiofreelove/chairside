/// The cost ledger: one row per model call, and the month's spend.
library;

import 'package:chairside_gemini/chairside_gemini.dart';

/// Which step made a call. Wire values match `ai_ledger.job`.
enum AiJob {
  triage('triage'),
  draft('draft'),
  factCheck('fact_check');

  const AiJob(this.wire);

  final String wire;

  /// The role in config/gemini_models.json that picks the model.
  String get role => wire;
}

/// One ledger row.
final class LedgerEntry {
  const LedgerEntry({
    required this.job,
    required this.model,
    required this.usage,
    required this.costMicros,
    required this.isBatch,
    required this.ok,
    this.modelVersion,
    this.batchName,
    this.candidateId,
  });

  final AiJob job;
  final String model;
  final String? modelVersion;
  final TokenUsage usage;

  /// Estimated from list prices, rounded up.
  final int costMicros;
  final bool isBatch;
  final String? batchName;
  final String? candidateId;

  /// Whether the call produced a usable answer.
  final bool ok;
}

/// Where ledger rows go and where the month's spend comes from. The
/// nightly job uses the desk; tests use [MemoryLedger].
abstract interface class SpendLedger {
  /// The month's spend so far (UTC calendar month), in micro-dollars.
  Future<int> monthToDateMicros();

  Future<void> record(LedgerEntry entry);
}

/// A ledger held in memory, starting from [startingMicros].
final class MemoryLedger implements SpendLedger {
  MemoryLedger({this.startingMicros = 0});

  final int startingMicros;
  final List<LedgerEntry> entries = [];

  @override
  Future<int> monthToDateMicros() async =>
      startingMicros + entries.fold<int>(0, (sum, e) => sum + e.costMicros);

  @override
  Future<void> record(LedgerEntry entry) async => entries.add(entry);
}
