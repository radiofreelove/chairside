/// What the nightly run reads from and writes to the editorial desk.
///
/// [PostgresDesk] is the real desk (Supabase Postgres, signed in as the
/// `chairside_pipeline` role); [MemoryDesk] is the same contract in memory
/// for tests. Neither can publish: the role can only add drafts that wait
/// for review.
library;

import 'dart:convert';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';

import '../ai/candidate_record.dart';
import '../ai/drafting.dart';
import '../ai/fact_check.dart';
import '../ai/ledger.dart';
import '../ai/steps.dart';
import '../ai/triage.dart';
import '../desk_enums.dart';
import '../intake.dart';
import '../screen/screener.dart';
import '../sources/source_config.dart';

/// How many days stored source text is kept after a decision (the editor's,
/// or the pipeline's own: not news, quarantined, failed). Public-domain
/// text is kept.
const sourceTextDays = 14;

/// Attempts at a model step before a candidate is marked failed.
const maxAttempts = 3;

/// How a run ended, as `pipeline_runs.status` stores it.
enum RunStatus {
  succeeded('succeeded'),

  /// The spend guard refused a batch; nothing more was sent.
  stopped('stopped'),
  failed('failed');

  const RunStatus(this.wire);

  final String wire;
}

/// URL keys and study cluster keys the desk already holds.
typedef KnownKeys = ({Set<String> urlKeys, Set<String> clusterKeys});

/// A candidate row as the model steps need it.
final class DeskCandidate {
  const DeskCandidate({
    required this.id,
    required this.sourceId,
    required this.url,
    required this.title,
    required this.licenseTier,
    required this.status,
    required this.attempts,
    this.publicText,
    this.publisher,
    this.publishedOn,
    this.doi,
    this.nct,
    this.pmid,
    this.registryMetadata,
    this.triage,
    this.editorNote,
  });

  final String id;
  final String sourceId;
  final String url;
  final String title;
  final LicenseTier licenseTier;
  final CandidateStatus status;
  final int attempts;
  final String? publicText;
  final String? publisher;
  final CalendarDate? publishedOn;
  final String? doi;
  final String? nct;
  final String? pmid;
  final String? registryMetadata;

  /// The stored triage answer, as [TriageDecision.toJson] wrote it.
  final Map<String, Object?>? triage;

  /// The editor's note when they asked for a new draft.
  final String? editorNote;

  /// The record the model steps see, keyed by the candidate's id. Throws
  /// [StateError] when the source is no longer listed or the text is gone.
  CandidateRecord toRecord(SourceList sources) {
    final source = sources.byId(sourceId);
    if (source == null) {
      throw StateError('Source $sourceId is no longer in the source list');
    }
    final text = publicText;
    if (text == null) throw StateError('The source text has been purged');
    return CandidateRecord(
      key: id,
      candidateId: id,
      url: url,
      title: title,
      publicText: text,
      sourceName: source.name,
      lane: source.lane,
      authority: source.authority,
      licenseTier: licenseTier,
      publisher: publisher,
      publishedOn: publishedOn,
      registryMetadata: registryMetadata,
      sourceJurisdiction: source.jurisdiction,
      identifiers: StudyIdentifiers(doi: doi, nct: nct, pmid: pmid),
      editorNote: editorNote,
    );
  }

  /// The stored triage answer. Throws [FormatException] when there is none
  /// or it no longer reads.
  TriageDecision get triageDecision {
    final stored = triage;
    if (stored == null) throw const FormatException('No triage answer');
    return TriageDecision.parse(jsonEncode(stored));
  }
}

/// A stored draft waiting for its fact check.
final class DraftAwaitingCheck {
  const DraftAwaitingCheck({
    required this.draftId,
    required this.candidate,
    required this.draft,
    this.isRedraft = false,
  });

  final String draftId;
  final DeskCandidate candidate;
  final Draft draft;
  final bool isRedraft;
}

/// The desk, as the pipeline sees it.
abstract interface class Desk {
  /// Starts a run record and returns its id. Marks runs that never
  /// finished (a cancelled job, a lost runner) as failed.
  Future<int> startRun({String? githubRunId});

  /// Ends a run record. The run's spend is added up from the ledger.
  /// Pending batches stay on the record until collected.
  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  });

  /// Adds or updates every source from the source list, and turns off any
  /// the list no longer has.
  Future<void> syncSources(List<SourceConfig> sources);

  /// Records how each source's fetch went.
  Future<void> recordSourceHealth(List<SourceHealth> health);

  /// The most recent intake attempt time across enabled sources, or null.
  Future<DateTime?> lastSourceAttempt();

  /// URL keys fetched recently, and the cluster keys of studies already
  /// waiting for or past drafting.
  Future<KnownKeys> knownKeys();

  /// Stores new candidates. A URL the desk already holds is skipped.
  /// Returns how many were stored.
  Future<int> storeCandidates(List<ScreenedCandidate> candidates);

  /// Candidates in [status] with tries left and text to read, the most
  /// authoritative and newest first.
  Future<List<DeskCandidate>> candidates(
    CandidateStatus status, {
    required int limit,
    Set<String> excluding = const {},
  });

  Future<List<DeskCandidate>> candidatesById(Iterable<String> ids);

  /// Stores a triage answer and moves the candidate on.
  Future<void> recordTriage(String candidateId, TriageDecision decision);

  /// Counts a failed attempt; the third marks the candidate failed.
  Future<void> recordFailure(String candidateId, String error);

  /// Stores a draft for review and marks its candidate drafted. Returns
  /// the draft's id, or null when the candidate already has one.
  Future<String?> storeDraft(
    AssessedDraft assessed, {
    required String promptVersion,
    required String model,
  });

  /// Drafts made in the last three days that still wait for review and have
  /// no fact check, oldest first.
  Future<List<DraftAwaitingCheck>> draftsAwaitingFactCheck({
    required int limit,
    Set<String> excluding = const {},
  });

  Future<DraftAwaitingCheck?> draftAwaitingCheck(String draftId);

  Future<void> recordFactCheck(String draftId, FactCheck check);

  /// Remembers a batch Google accepted, on the run that sent it.
  Future<void> addPendingBatch(int runId, PendingBatch batch);

  /// Every batch an earlier run sent and has not collected.
  Future<List<(int, PendingBatch)>> pendingBatches();

  Future<void> removePendingBatch(int runId, String name);

  /// Model requests sent since [since], by step: ledger rows written since
  /// then, plus requests in batches still pending from runs started since
  /// then. A batch sent earlier and collected later counts on the day it
  /// was collected, which errs on the side of doing less.
  Future<Map<AiJob, int>> requestsSince(DateTime since);

  /// Steps that recorded an unreadable batch in a nightly run started at or
  /// after [since].
  Future<Set<AiJob>> unreadableJobsSince(DateTime since);

  /// Clears source text whose keeping period has ended. Returns how many
  /// candidates were cleared.
  Future<int> purgeExpiredText();

  /// The cost ledger, writing rows for [runId].
  SpendLedger ledger(int runId);
}

/// The values a stored draft row holds, shared by both desks.
Map<String, Object?> draftRow(
  AssessedDraft assessed, {
  required String promptVersion,
  required String model,
}) {
  final triage = assessed.triage;
  final draft = assessed.draft;
  return {
    'candidate_id': assessed.record.candidateId,
    'cancer_tag': triage.cancerTag.wire,
    'evidence_stage': triage.evidenceStage.wire,
    'jurisdiction': triage.jurisdiction.wire,
    'approval_pathway': triage.approvalPathway.wire,
    'is_supportive_care': triage.isSupportiveCare,
    'badge': draft.badge,
    'headline': draft.headline,
    'why_it_matters': draft.whyItMatters,
    'layer_two_body': draft.layerTwoBody,
    'study_context': draft.studyContext,
    'glossary': [for (final entry in draft.glossary) entry.toJson()],
    'primary_source': assessed.record.primarySource.toJson(),
    'findings': [
      for (final f in assessed.findings)
        {
          'rule': f.rule.id,
          'field': f.field,
          'message': f.message,
          'excerpt': ?f.excerpt,
        },
    ],
    'code_scores': assessed.codeScores.toJson(),
    'model_scores': assessed.modelScores.toJson(),
    'final_scores': assessed.finalScores.toJson(),
    'composite': assessed.finalScores.composite,
    'gate_passes': assessed.gate.passes,
    'gate_reasons': assessed.gate.reasons,
    'prompt_version': promptVersion,
    'model': model,
  };
}

/// Reads a stored draft's text back.
Draft draftFromRow({
  required String badge,
  required String headline,
  required String whyItMatters,
  required String layerTwoBody,
  required String studyContext,
  required String url,
  required Object? glossary,
}) => Draft(
  badge: badge,
  headline: headline,
  whyItMatters: whyItMatters,
  layerTwoBody: layerTwoBody,
  studyContext: studyContext,
  primarySourceUrl: url,
  glossary: [
    if (glossary is List<Object?>)
      for (final entry in glossary)
        if (entry
            case {
              'term': final String term,
              'definition': final String definition,
            }
            when term.trim().isNotEmpty && definition.trim().isNotEmpty)
          GlossaryEntry(term: term, definition: definition),
  ],
);

/// An identifier the desk's check constraints accept, or null.
String? validIdentifier(String? value, RegExp pattern) =>
    value != null && pattern.hasMatch(value) ? value : null;

/// Shortens text for a status or error column.
String shortText(String text, [int limit = 500]) =>
    text.length <= limit ? text : '${text.substring(0, limit - 3)}...';
