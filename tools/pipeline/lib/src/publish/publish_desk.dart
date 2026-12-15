/// What the publish job reads from and records in the desk.
///
/// The job signs in as `chairside_publisher`
/// (supabase/migrations/20261215120000_editor_and_publishing.sql). That role
/// reads the desk and can change it only through three functions: claim a
/// queued edition, mark it published, or mark it failed. It cannot approve,
/// edit or retract anything.
library;

import 'dart:convert';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:postgres/postgres.dart';

import '../desk/desk.dart';
import '../desk/postgres_desk.dart';

/// An edition the editor queued, or one a publish job claimed.
final class QueuedEdition {
  const QueuedEdition({
    required this.date,
    required this.storyIds,
    this.publishStartedAt,
  });

  final CalendarDate date;

  /// The stories in reading order, as the editor queued them.
  final List<String> storyIds;

  /// When a publish job claimed it, or null while it waits.
  final DateTime? publishStartedAt;

  bool get claimed => publishStartedAt != null;
}

/// One queued story with the source it was written from.
final class StoryForPublish {
  const StoryForPublish({
    required this.id,
    required this.status,
    required this.retraction,
    required this.gatePasses,
    required this.editionDate,
    required this.approvedAt,
    required this.composite,
    required this.cancerTag,
    required this.evidenceStage,
    required this.jurisdiction,
    required this.approvalPathway,
    required this.isSupportiveCare,
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.layerTwoBody,
    required this.studyContext,
    required this.glossary,
    required this.primarySource,
    required this.correctionNote,
    required this.modelScores,
    required this.textChangedAt,
    required this.candidate,
    required this.fetchedAt,
    this.integrity = const {},
  });

  final String id;
  final EditorialStatus status;
  final RetractionStatus retraction;

  /// Whether the stored check results passed the gate. The publish job
  /// works this out again and uses its own answer.
  final bool gatePasses;

  /// The edition the story was published in, if it was.
  final CalendarDate? editionDate;
  final DateTime? approvedAt;
  final int composite;
  final CancerTag cancerTag;
  final EvidenceStage evidenceStage;
  final Jurisdiction jurisdiction;
  final ApprovalPathway approvalPathway;
  final bool isSupportiveCare;
  final String badge;
  final String headline;
  final String whyItMatters;
  final String layerTwoBody;
  final String studyContext;
  final List<GlossaryEntry> glossary;

  /// The stored `primary_source` object.
  final Map<String, Object?> primarySource;
  final String? correctionNote;

  /// The model's own scores, which can lower the code's but never raise
  /// them. Null if none were stored.
  final Subscores? modelScores;

  /// When the text last changed: the draft's creation, or the editor's
  /// latest edit or correction.
  final DateTime textChangedAt;
  final DeskCandidate candidate;

  /// When the source (and any trial record added to it) was read.
  final DateTime fetchedAt;

  /// What the integrity checks found at intake (`candidates.integrity`).
  final Map<String, Object?> integrity;
}

/// What the publish job records once the edition is live and verified.
final class PublishedEdition {
  const PublishedEdition({
    required this.date,
    required this.storyIds,
    required this.retractedIds,
    required this.keyId,
    required this.payloadSha256,
    required this.publishedAt,
  });

  final CalendarDate date;
  final List<String> storyIds;
  final List<String> retractedIds;
  final String keyId;
  final String payloadSha256;
  final DateTime publishedAt;
}

/// The desk as the publish job uses it.
abstract interface class PublishDesk {
  /// Editions waiting for the job or claimed by one, oldest date first.
  Future<List<QueuedEdition>> queuedEditions();

  /// Claims a queued edition, so the editor cannot change it while the job
  /// checks, signs and deploys it.
  Future<void> startPublishing(CalendarDate date);

  /// The stories with these IDs, in any order. Missing IDs are left out.
  Future<List<StoryForPublish>> stories(List<String> ids);

  /// Approved stories that pass the gate and are clear, other than
  /// [excluding]: the ones the supportive-care reservation counts.
  Future<List<EditionEntry>> otherApprovedStories(Set<String> excluding);

  /// Stories retracted at or after [since], in ID order.
  Future<List<String>> retractedSince(DateTime since);

  Future<void> markPublished(PublishedEdition edition);

  Future<void> markFailed(CalendarDate date, String reason);

  /// Starts a `publish` row in `pipeline_runs` and returns its ID.
  Future<int> startRun({String? githubRunId});

  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  });
}

/// The desk in Supabase Postgres, signed in as `chairside_publisher`.
final class PostgresPublishDesk implements PublishDesk {
  PostgresPublishDesk(this._db);

  /// Opens a connection from a connection string (see [checkedDeskUrl]).
  static Future<PostgresPublishDesk> open(String url) async =>
      PostgresPublishDesk(await Connection.openFromUrl(checkedDeskUrl(url)));

  final Connection _db;

  Future<void> close() => _db.close();

  Future<List<Map<String, dynamic>>> _rows(
    String sql, [
    Map<String, Object?> values = const {},
  ]) async => [
    for (final row in await _db.execute(Sql.named(sql), parameters: values))
      row.toColumnMap(),
  ];

  @override
  Future<List<QueuedEdition>> queuedEditions() async => [
    for (final row in await _rows('''
      select edition_date::text as date,
        requested_story_ids::text[] as ids, publish_started_at,
        status
      from public.editions
      where status in ('queued', 'publishing')
      order by edition_date
    '''))
      QueuedEdition(
        date: CalendarDate.tryParse(row['date']! as String)!,
        storyIds: [for (final id in row['ids']! as List) id as String],
        publishStartedAt: row['status'] == 'publishing'
            ? (row['publish_started_at']! as DateTime).toUtc()
            : null,
      ),
  ];

  @override
  Future<void> startPublishing(CalendarDate date) async {
    await _rows('select public.start_publishing(cast(@date:text as date))', {
      'date': date.toString(),
    });
  }

  @override
  Future<List<StoryForPublish>> stories(List<String> ids) async {
    final rows = await _rows(
      '''
      select d.id::text as draft_id, d.status::text as draft_status,
        d.retraction_status::text as retraction, d.gate_passes,
        d.edition_date::text as edition_date, d.approved_at, d.composite,
        d.cancer_tag::text as cancer_tag,
        d.evidence_stage::text as evidence_stage,
        d.jurisdiction::text as jurisdiction,
        d.approval_pathway::text as approval_pathway,
        d.is_supportive_care, d.badge, d.headline, d.why_it_matters,
        d.layer_two_body, d.study_context, d.glossary::text as glossary,
        d.primary_source::text as primary_source, d.correction_note,
        d.model_scores::text as model_scores,
        greatest(d.created_at, (
          select max(x.created_at) from public.decisions x
          where x.draft_id = d.id and x.action in ('edit', 'correct')
        )) as text_changed_at,
        c.fetched_at, c.integrity::text as integrity,
        $deskCandidateColumns
      from public.drafts d
      join public.candidates c on c.id = d.candidate_id
      where d.id = any (cast(@ids:_text as uuid[]))
      ''',
      {'ids': ids},
    );
    return [for (final row in rows) _story(row)];
  }

  static StoryForPublish _story(Map<String, dynamic> row) {
    final edition = row['edition_date'] as String?;
    final model = row['model_scores'] as String?;
    return StoryForPublish(
      id: row['draft_id']! as String,
      status: EditorialStatus.fromWire(row['draft_status']! as String)!,
      retraction: RetractionStatus.fromWire(row['retraction']! as String)!,
      gatePasses: row['gate_passes']! as bool,
      editionDate: edition == null ? null : CalendarDate.tryParse(edition),
      approvedAt: (row['approved_at'] as DateTime?)?.toUtc(),
      composite: row['composite']! as int,
      cancerTag: CancerTag.fromWire(row['cancer_tag']! as String)!,
      evidenceStage: EvidenceStage.fromWire(row['evidence_stage']! as String)!,
      jurisdiction: Jurisdiction.fromWire(row['jurisdiction']! as String)!,
      approvalPathway: ApprovalPathway.fromWire(
        row['approval_pathway']! as String,
      )!,
      isSupportiveCare: row['is_supportive_care']! as bool,
      badge: row['badge']! as String,
      headline: row['headline']! as String,
      whyItMatters: row['why_it_matters']! as String,
      layerTwoBody: row['layer_two_body']! as String,
      studyContext: row['study_context']! as String,
      glossary: glossaryFromJson(jsonDecode(row['glossary']! as String)),
      primarySource:
          jsonDecode(row['primary_source']! as String) as Map<String, Object?>,
      correctionNote: row['correction_note'] as String?,
      modelScores: model == null ? null : subscoresFromJson(jsonDecode(model)),
      textChangedAt: (row['text_changed_at']! as DateTime).toUtc(),
      candidate: deskCandidateFromColumns(row),
      fetchedAt: (row['fetched_at']! as DateTime).toUtc(),
      integrity:
          jsonDecode(row['integrity']! as String) as Map<String, Object?>,
    );
  }

  @override
  Future<List<EditionEntry>> otherApprovedStories(
    Set<String> excluding,
  ) async => [
    for (final row in await _rows(
      '''
      select d.id::text as id, d.is_supportive_care, d.approved_at,
        d.composite
      from public.drafts d
      where d.status = 'approved' and d.gate_passes
        and d.retraction_status = 'clear'
        and not (d.id = any (cast(@ids:_text as uuid[])))
      ''',
      {'ids': excluding.toList()},
    ))
      EditionEntry(
        id: row['id']! as String,
        isSupportiveCare: row['is_supportive_care']! as bool,
        retraction: RetractionStatus.clear,
        approvedAt: (row['approved_at'] as DateTime?)?.toUtc(),
        composite: row['composite']! as int,
      ),
  ];

  @override
  Future<List<String>> retractedSince(DateTime since) async => [
    for (final row in await _rows(
      '''
      select d.id::text as id
      from public.drafts d
      where d.retraction_status = 'retracted'
        and exists (
          select 1 from public.decisions x
          where x.draft_id = d.id and x.action = 'retract'
            and x.created_at >= @since:timestamptz
        )
      order by d.id
      ''',
      {'since': since.toUtc()},
    ))
      row['id']! as String,
  ];

  @override
  Future<void> markPublished(PublishedEdition edition) async {
    await _rows(
      '''
      select public.mark_edition_published(
        cast(@date:text as date),
        cast(@ids:_text as uuid[]),
        cast(@retracted:_text as uuid[]),
        @key:text, @sha:text, @at:timestamptz)
      ''',
      {
        'date': edition.date.toString(),
        'ids': edition.storyIds,
        'retracted': edition.retractedIds,
        'key': edition.keyId,
        'sha': edition.payloadSha256,
        'at': edition.publishedAt.toUtc(),
      },
    );
  }

  @override
  Future<void> markFailed(CalendarDate date, String reason) async {
    await _rows(
      'select public.mark_edition_failed(cast(@date:text as date), @why:text)',
      {'date': date.toString(), 'why': reason},
    );
  }

  @override
  Future<int> startRun({String? githubRunId}) async {
    final rows = await _rows(
      '''
      insert into public.pipeline_runs (job, github_run_id)
      values ('publish', @github:text)
      returning id
      ''',
      {'github': githubRunId},
    );
    return rows.single['id']! as int;
  }

  @override
  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  }) async {
    await _rows(
      '''
      update public.pipeline_runs
      set status = @status:text, finished_at = now(),
        stop_reason = @reason:text, counts = cast(@counts:text as jsonb)
      where id = @id:int8 and job = 'publish'
      ''',
      {
        'id': runId,
        'status': status.wire,
        'reason': stopReason == null ? null : shortText(stopReason),
        'counts': jsonEncode(counts),
      },
    );
  }
}

/// Reads a stored glossary: a list of `{term, definition}` objects.
///
/// Throws [FormatException] when an entry is not that shape.
List<GlossaryEntry> glossaryFromJson(Object? json) {
  if (json is! List) throw const FormatException('The glossary is not a list');
  return [
    for (final entry in json)
      switch (entry) {
        {'term': final String term, 'definition': final String definition} =>
          GlossaryEntry(term: term, definition: definition),
        _ => throw const FormatException(
          'A glossary entry needs a term and a definition',
        ),
      },
  ];
}

/// Reads stored subscores, as [Subscores.toJson] wrote them.
///
/// Throws [FormatException] when a score is missing or out of range.
Subscores subscoresFromJson(Object? json) {
  int score(String key) {
    final value = json is Map ? json[key] : null;
    if (value is int && value >= 0 && value <= maxSubscore) return value;
    throw FormatException('The stored score $key is missing or invalid');
  }

  return Subscores(
    evidenceStage: score('evidence_stage_score'),
    patientRelevance: score('patient_relevance_score'),
    clarity: score('clarity_score'),
    constructiveHope: score('constructive_hope_score'),
  );
}
