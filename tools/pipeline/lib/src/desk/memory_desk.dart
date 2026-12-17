/// The desk contract held in memory, for tests and dry runs.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart' show identifierKeys;

import '../ai/drafting.dart';
import '../ai/fact_check.dart';
import '../ai/ledger.dart';
import '../ai/steps.dart';
import '../ai/triage.dart';
import '../desk_enums.dart';
import '../intake.dart';
import '../screen/screener.dart';
import '../sources/source_config.dart';
import 'desk.dart';

/// A candidate row in a [MemoryDesk].
final class MemoryCandidate {
  MemoryCandidate({
    required this.id,
    required this.sourceId,
    required this.url,
    required this.urlKey,
    required this.title,
    required this.licenseTier,
    required this.status,
    required this.createdAt,
    this.clusterKey,
    this.statusReason,
    this.publicText,
    this.publisher,
    this.publishedOn,
    this.doi,
    this.nct,
    this.pmid,
    this.registryMetadata,
    this.integrity = const {},
    this.textPurgeAfter,
  });

  final String id;
  final String sourceId;
  final String url;
  final String urlKey;
  final String title;
  final LicenseTier licenseTier;
  final DateTime createdAt;
  final String? clusterKey;
  final String? publisher;
  final CalendarDate? publishedOn;
  final String? doi;
  final String? nct;
  final String? pmid;
  final Map<String, Object?> integrity;
  CandidateStatus status;
  String? statusReason;
  String? publicText;
  String? registryMetadata;
  Map<String, Object?>? triage;
  String? editorNote;
  int attempts = 0;
  String? lastError;
  DateTime? textPurgeAfter;

  DeskCandidate get asDesk => DeskCandidate(
    id: id,
    sourceId: sourceId,
    url: url,
    title: title,
    licenseTier: licenseTier,
    status: status,
    attempts: attempts,
    publicText: publicText,
    publisher: publisher,
    publishedOn: publishedOn,
    doi: doi,
    nct: nct,
    pmid: pmid,
    registryMetadata: registryMetadata,
    triage: triage,
    editorNote: editorNote,
  );
}

/// A draft row in a [MemoryDesk].
final class MemoryDraft {
  MemoryDraft(this.id, this.row, this.createdAt);

  final String id;
  final Map<String, Object?> row;
  final DateTime createdAt;
  List<Map<String, Object?>>? factCheck;
  int? factCheckFlags;
}

/// A run row in a [MemoryDesk].
final class MemoryRun {
  MemoryRun(this.id, this.startedAt, this.githubRunId);

  final int id;
  final DateTime startedAt;
  final String? githubRunId;
  String status = 'running';
  DateTime? finishedAt;
  String? stopReason;
  Map<String, Object?> counts = {};
  final Map<String, PendingBatch> pending = {};
  int spendMicros = 0;
}

/// A source row in a [MemoryDesk].
final class MemorySource {
  MemorySource(this.config);

  SourceConfig config;
  bool enabled = true;
  int consecutiveFailures = 0;
  int? lastItemCount;
  String? lastError;
  DateTime? lastAttemptAt;
  DateTime? lastSuccessAt;
}

/// The desk contract in memory. [now] is the desk's clock.
final class MemoryDesk implements Desk {
  MemoryDesk({DateTime Function()? now, this.startingSpendMicros = 0})
    : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// Spend recorded before the ledger rows this desk holds.
  final int startingSpendMicros;

  final Map<String, MemorySource> sources = {};
  final List<MemoryCandidate> candidateRows = [];
  final List<MemoryDraft> draftRows = [];
  final List<MemoryRun> runs = [];
  final List<(int, LedgerEntry, DateTime)> ledgerRows = [];
  int _ids = 0;

  String _newId() {
    _ids++;
    return '00000000-0000-4000-8000-${_ids.toString().padLeft(12, '0')}';
  }

  @override
  Future<int> startRun({String? githubRunId}) async {
    final now = _now();
    for (final run in runs) {
      if (run.status == 'running' &&
          now.difference(run.startedAt) > const Duration(hours: 7)) {
        run
          ..status = 'failed'
          ..finishedAt = now
          ..stopReason = 'The run did not finish';
      }
    }
    final run = MemoryRun(runs.length + 1, now, githubRunId);
    runs.add(run);
    return run.id;
  }

  @override
  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  }) async {
    final run = runs.firstWhere((r) => r.id == runId);
    run
      ..status = status.wire
      ..finishedAt = _now()
      ..stopReason = stopReason
      ..counts = {...counts}
      ..spendMicros = ledgerRows
          .where((e) => e.$1 == runId)
          .fold<int>(0, (sum, e) => sum + e.$2.costMicros);
  }

  @override
  Future<void> syncSources(List<SourceConfig> list) async {
    final ids = {for (final s in list) s.id};
    for (final source in list) {
      final row = sources.putIfAbsent(source.id, () => MemorySource(source));
      row
        ..config = source
        ..enabled = source.enabled;
    }
    for (final row in sources.values) {
      if (!ids.contains(row.config.id)) row.enabled = false;
    }
  }

  @override
  Future<void> recordSourceHealth(List<SourceHealth> health) async {
    for (final h in health) {
      final row = sources[h.sourceId];
      if (row == null) continue;
      final at = _now().toUtc();
      row.lastAttemptAt = at;
      if (h.ok) {
        row
          ..consecutiveFailures = 0
          ..lastItemCount = h.itemCount
          ..lastSuccessAt = at;
      } else {
        row
          ..consecutiveFailures += 1
          ..lastError = h.error;
      }
    }
  }

  @override
  Future<DateTime?> lastSourceAttempt() async {
    DateTime? latest;
    for (final row in sources.values) {
      if (!row.enabled) continue;
      final at = row.lastAttemptAt;
      if (at != null && (latest == null || at.isAfter(latest))) {
        latest = at;
      }
    }
    return latest;
  }

  @override
  Future<KnownKeys> knownKeys() async {
    final since = _now().subtract(const Duration(days: 180));
    const activeStatuses = {
      CandidateStatus.awaitingTriage,
      CandidateStatus.awaitingDraft,
      CandidateStatus.drafted,
    };
    return (
      urlKeys: {
        for (final c in candidateRows)
          if (c.createdAt.isAfter(since)) c.urlKey,
      },
      clusterKeys: {
        for (final c in candidateRows)
          if (activeStatuses.contains(c.status)) ...[
            ?c.clusterKey,
            ...identifierKeys(doi: c.doi, nct: c.nct, pmid: c.pmid),
          ],
      },
    );
  }

  @override
  Future<int> storeCandidates(List<ScreenedCandidate> candidates) async {
    var stored = 0;
    final held = {for (final c in candidateRows) c.urlKey};
    for (final candidate in candidates) {
      if (!held.add(candidate.urlKey)) continue;
      final item = candidate.item;
      final filtered = candidate.status == CandidateStatus.filteredOut;
      candidateRows.add(
        MemoryCandidate(
          id: _newId(),
          sourceId: item.source.id,
          url: item.url,
          urlKey: candidate.urlKey,
          clusterKey: candidate.clusterKey,
          title: item.title,
          licenseTier: item.licenseTier,
          status: candidate.status,
          statusReason: candidate.reason,
          createdAt: _now(),
          publicText: filtered ? null : item.publicText,
          publisher: item.publisher,
          publishedOn: item.publishedOn,
          doi: validIdentifier(item.doi, doiPattern),
          nct: validIdentifier(item.nct, nctPattern),
          pmid: validIdentifier(item.pmid, pmidPattern),
          registryMetadata: filtered ? null : item.registryMetadata,
          integrity: {...candidate.integrity},
          textPurgeAfter: candidate.status == CandidateStatus.quarantined
              ? _purgeDate()
              : null,
        ),
      );
      stored++;
    }
    return stored;
  }

  DateTime _purgeDate() => _now().add(const Duration(days: sourceTextDays));

  int _authorityRank(MemoryCandidate c) =>
      sources[c.sourceId]?.config.authority.rank ??
      SourceAuthority.values.length;

  @override
  Future<List<DeskCandidate>> candidates(
    CandidateStatus status, {
    required int limit,
    Set<String> excluding = const {},
  }) async {
    final rows =
        candidateRows
            .where(
              (c) =>
                  c.status == status &&
                  c.attempts < maxAttempts &&
                  c.publicText != null &&
                  !excluding.contains(c.id),
            )
            .toList()
          ..sort((a, b) {
            final redraft = (b.editorNote != null ? 1 : 0).compareTo(
              a.editorNote != null ? 1 : 0,
            );
            if (redraft != 0) return redraft;
            final rank = _authorityRank(a).compareTo(_authorityRank(b));
            if (rank != 0) return rank;
            final aDate = a.publishedOn?.toString() ?? '';
            final bDate = b.publishedOn?.toString() ?? '';
            return bDate.compareTo(aDate);
          });
    return [for (final row in rows.take(limit)) row.asDesk];
  }

  @override
  Future<List<DeskCandidate>> candidatesById(Iterable<String> ids) async {
    final wanted = ids.toSet();
    return [
      for (final c in candidateRows)
        if (wanted.contains(c.id)) c.asDesk,
    ];
  }

  MemoryCandidate _candidate(String id) =>
      candidateRows.firstWhere((c) => c.id == id);

  @override
  Future<void> recordTriage(String candidateId, TriageDecision decision) async {
    final row = _candidate(candidateId);
    if (row.status != CandidateStatus.awaitingTriage) return;
    row
      ..triage = decision.toJson()
      ..status = statusAfterTriage(decision)
      ..lastError = null;
    if (row.status == CandidateStatus.awaitingDraft) {
      row.attempts = 0;
    } else if (row.status == CandidateStatus.notNews) {
      row.textPurgeAfter = _purgeDate();
    }
  }

  @override
  Future<void> recordFailure(String candidateId, String error) async {
    final row = _candidate(candidateId);
    if (row.attempts >= maxAttempts) return;
    row
      ..attempts += 1
      ..lastError = shortText(error);
    if (row.attempts >= maxAttempts) {
      row
        ..status = CandidateStatus.failed
        ..textPurgeAfter = _purgeDate();
    }
  }

  @override
  Future<String?> storeDraft(
    AssessedDraft assessed, {
    required String promptVersion,
    required String model,
  }) async {
    final candidateId = assessed.record.candidateId;
    final earlier = draftRows
        .where((d) => d.row['candidate_id'] == candidateId)
        .length;
    if (candidateId != null) {
      final candidate = _candidate(candidateId);
      if (candidate.status != CandidateStatus.awaitingDraft) return null;
      candidate
        ..status = CandidateStatus.drafted
        ..lastError = null
        ..editorNote = null;
    } else if (earlier > 0) {
      return null;
    }
    final row = {
      ...draftRow(assessed, promptVersion: promptVersion, model: model),
      'version': earlier + 1,
    };
    final draft = MemoryDraft(_newId(), row, _now());
    draftRows.add(draft);
    return draft.id;
  }

  DraftAwaitingCheck? _awaiting(MemoryDraft d) {
    final candidate = candidateRows
        .where((c) => c.id == d.row['candidate_id'])
        .firstOrNull;
    if (candidate == null || candidate.publicText == null) return null;
    final source = d.row['primary_source']! as Map<String, Object?>;
    return DraftAwaitingCheck(
      draftId: d.id,
      candidate: candidate.asDesk,
      draft: draftFromRow(
        badge: d.row['badge']! as String,
        headline: d.row['headline']! as String,
        whyItMatters: d.row['why_it_matters']! as String,
        layerTwoBody: d.row['layer_two_body']! as String,
        studyContext: d.row['study_context']! as String,
        url: source['url']! as String,
        glossary: d.row['glossary'],
      ),
      isRedraft: (d.row['version']! as int) > 1,
    );
  }

  @override
  Future<List<DraftAwaitingCheck>> draftsAwaitingFactCheck({
    required int limit,
    Set<String> excluding = const {},
  }) async {
    final since = _now().subtract(const Duration(days: 3));
    final awaiting = [
      for (final d in draftRows)
        if (d.factCheck == null &&
            d.createdAt.isAfter(since) &&
            !excluding.contains(d.id))
          ?_awaiting(d),
    ]..sort((a, b) => (b.isRedraft ? 1 : 0).compareTo(a.isRedraft ? 1 : 0));
    return awaiting.take(limit).toList();
  }

  @override
  Future<DraftAwaitingCheck?> draftAwaitingCheck(String draftId) async {
    final d = draftRows.where((d) => d.id == draftId).firstOrNull;
    return d == null || d.factCheck != null ? null : _awaiting(d);
  }

  @override
  Future<void> recordFactCheck(String draftId, FactCheck check) async {
    draftRows.firstWhere((d) => d.id == draftId)
      ..factCheck = check.toJson()
      ..factCheckFlags = check.flags;
  }

  @override
  Future<void> addPendingBatch(int runId, PendingBatch batch) async {
    runs.firstWhere((r) => r.id == runId).pending[batch.name] = batch;
  }

  @override
  Future<List<(int, PendingBatch)>> pendingBatches() async => [
    for (final run in runs)
      for (final batch in run.pending.values) (run.id, batch),
  ];

  @override
  Future<void> removePendingBatch(int runId, String name) async {
    runs.firstWhere((r) => r.id == runId).pending.remove(name);
  }

  @override
  Future<Map<AiJob, int>> requestsSince(DateTime since) async {
    final counts = <AiJob, int>{};
    void add(AiJob job, int n) =>
        counts.update(job, (v) => v + n, ifAbsent: () => n);
    for (final (_, entry, at) in ledgerRows) {
      if (!at.isBefore(since)) add(entry.job, 1);
    }
    for (final run in runs) {
      if (run.startedAt.isBefore(since)) continue;
      for (final batch in run.pending.values) {
        add(batch.job, batch.requests.length);
      }
    }
    return counts;
  }

  @override
  Future<Set<AiJob>> unreadableJobsSince(DateTime since) async {
    bool positive(Map<String, Object?> counts, String key) =>
        switch (counts[key]) {
          final int n => n > 0,
          _ => false,
        };
    final jobs = <AiJob>{};
    for (final run in runs) {
      if (run.startedAt.isBefore(since)) continue;
      if (positive(run.counts, 'triage_unreadable')) jobs.add(AiJob.triage);
      if (positive(run.counts, 'draft_unreadable')) jobs.add(AiJob.draft);
      if (positive(run.counts, 'fact_check_unreadable')) {
        jobs.add(AiJob.factCheck);
      }
    }
    return jobs;
  }

  @override
  Future<int> purgeExpiredText() async {
    var purged = 0;
    final now = _now();
    for (final c in candidateRows) {
      final after = c.textPurgeAfter;
      if (after == null ||
          after.isAfter(now) ||
          c.licenseTier == LicenseTier.publicDomain ||
          (c.publicText == null && c.registryMetadata == null)) {
        continue;
      }
      c
        ..publicText = null
        ..registryMetadata = null;
      purged++;
    }
    return purged;
  }

  @override
  SpendLedger ledger(int runId) => _MemoryDeskLedger(this, runId);
}

final class _MemoryDeskLedger implements SpendLedger {
  _MemoryDeskLedger(this._desk, this._runId);

  final MemoryDesk _desk;
  final int _runId;

  @override
  Future<int> monthToDateMicros() async =>
      _desk.startingSpendMicros +
      _desk.ledgerRows.fold<int>(0, (sum, e) => sum + e.$2.costMicros);

  @override
  Future<void> record(LedgerEntry entry) async =>
      _desk.ledgerRows.add((_runId, entry, _desk._now()));
}
