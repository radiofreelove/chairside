/// What the Editor reads from the desk, parsed from the JSON the desk's REST
/// interface returns. Every parser throws [FormatException] on a shape it
/// does not expect, so a schema change shows up as an error, never as a
/// silently wrong screen.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';

/// A row's `updated_at` exactly as the desk sent it.
///
/// The desk's functions compare it to the microsecond to refuse a change
/// made on a stale copy. A browser's clock types keep only milliseconds, so
/// the Editor never parses it: it sends back the same text it read.
extension type const RowVersion(String value) {}

typedef Json = Map<String, Object?>;

String _text(Json json, String key) => switch (json[key]) {
  final String value => value,
  _ => throw FormatException('The desk sent no text for $key'),
};

String? _optionalText(Json json, String key) => switch (json[key]) {
  null => null,
  final String value => value,
  _ => throw FormatException('The desk sent a non-text $key'),
};

int _int(Json json, String key) => switch (json[key]) {
  final int value => value,
  final num value when value == value.roundToDouble() => value.toInt(),
  _ => throw FormatException('The desk sent no number for $key'),
};

int? _optionalInt(Json json, String key) =>
    json[key] == null ? null : _int(json, key);

bool _bool(Json json, String key) => switch (json[key]) {
  final bool value => value,
  _ => throw FormatException('The desk sent no true or false for $key'),
};

DateTime? _optionalTime(Json json, String key) => switch (json[key]) {
  null => null,
  final String value => DateTime.parse(value).toUtc(),
  _ => throw FormatException('The desk sent a bad time for $key'),
};

DateTime _time(Json json, String key) =>
    _optionalTime(json, key) ??
    (throw FormatException('The desk sent no time for $key'));

CalendarDate? _optionalDate(Json json, String key) => switch (json[key]) {
  null => null,
  final String value =>
    CalendarDate.tryParse(value) ??
        (throw FormatException('The desk sent a bad date for $key')),
  _ => throw FormatException('The desk sent a bad date for $key'),
};

Json _object(Json json, String key) => switch (json[key]) {
  final Map<String, Object?> value => value,
  _ => throw FormatException('The desk sent no object for $key'),
};

List<Object?> _list(Json json, String key) => switch (json[key]) {
  final List<Object?> value => value,
  _ => throw FormatException('The desk sent no list for $key'),
};

T _wire<T>(T? Function(String) parse, Json json, String key) =>
    parse(_text(json, key)) ??
    (throw FormatException('The desk sent an unknown ${json[key]} for $key'));

/// A rule finding as the desk stores it.
final class StoredFinding {
  const StoredFinding({
    required this.rule,
    required this.field,
    required this.message,
    this.excerpt,
  });

  factory StoredFinding.fromJson(Object? json) => switch (json) {
    {
      'rule': final String rule,
      'field': final String field,
      'message': final String message,
    } =>
      StoredFinding(
        rule: rule,
        field: field,
        message: message,
        excerpt: json['excerpt'] as String?,
      ),
    _ => throw const FormatException('A stored finding is not readable'),
  };

  factory StoredFinding.of(Finding finding) => StoredFinding(
    rule: finding.rule.id,
    field: finding.field,
    message: finding.message,
    excerpt: finding.excerpt,
  );

  final String rule;
  final String field;
  final String message;
  final String? excerpt;
}

/// One claim from the fact check, as the pipeline stored it.
final class CheckedClaimView {
  const CheckedClaimView({
    required this.field,
    required this.claim,
    required this.sourceQuote,
    required this.modelSupported,
    required this.quoteFound,
  });

  factory CheckedClaimView.fromJson(Object? json) => switch (json) {
    {
      'field': final String field,
      'claim': final String claim,
      'source_quote': final String sourceQuote,
      'model_supported': final bool modelSupported,
      'quote_found': final bool quoteFound,
    } =>
      CheckedClaimView(
        field: field,
        claim: claim,
        sourceQuote: sourceQuote,
        modelSupported: modelSupported,
        quoteFound: quoteFound,
      ),
    _ => throw const FormatException('A fact-check claim is not readable'),
  };

  final String field;
  final String claim;
  final String sourceQuote;
  final bool modelSupported;
  final bool quoteFound;

  /// The model doubts the claim, or the quote it gave is not in the source.
  bool get flagged => !modelSupported || !quoteFound;
}

/// The columns a list of drafts needs, with the source title.
const draftSummaryColumns =
    'id, candidate_id, version, status, retraction_status, cancer_tag, '
    'evidence_stage, is_supportive_care, badge, headline, composite, '
    'gate_passes, findings, fact_check_flags, created_at, updated_at, '
    'approved_at, published_at, edition_date, flagged_at, retraction_note, '
    'correction_note, candidate:candidates(title, source_id, published_on)';

/// A draft as a list shows it.
final class DraftSummary {
  const DraftSummary({
    required this.id,
    required this.candidateId,
    required this.version,
    required this.status,
    required this.retraction,
    required this.cancerTag,
    required this.evidenceStage,
    required this.isSupportiveCare,
    required this.badge,
    required this.headline,
    required this.composite,
    required this.gatePasses,
    required this.findingCount,
    required this.createdAt,
    required this.updatedAt,
    required this.sourceId,
    required this.sourceTitle,
    this.factCheckFlags,
    this.approvedAt,
    this.publishedAt,
    this.editionDate,
    this.flaggedAt,
    this.retractionNote,
    this.correctionNote,
    this.sourcePublishedOn,
  });

  factory DraftSummary.fromJson(Json json) {
    final candidate = _object(json, 'candidate');
    return DraftSummary(
      id: _text(json, 'id'),
      candidateId: _text(json, 'candidate_id'),
      version: _int(json, 'version'),
      status: _wire(EditorialStatus.fromWire, json, 'status'),
      retraction: _wire(RetractionStatus.fromWire, json, 'retraction_status'),
      cancerTag: _wire(CancerTag.fromWire, json, 'cancer_tag'),
      evidenceStage: _wire(EvidenceStage.fromWire, json, 'evidence_stage'),
      isSupportiveCare: _bool(json, 'is_supportive_care'),
      badge: _text(json, 'badge'),
      headline: _text(json, 'headline'),
      composite: _int(json, 'composite'),
      gatePasses: _bool(json, 'gate_passes'),
      findingCount: _list(json, 'findings').length,
      factCheckFlags: _optionalInt(json, 'fact_check_flags'),
      createdAt: _time(json, 'created_at'),
      updatedAt: RowVersion(_text(json, 'updated_at')),
      approvedAt: _optionalTime(json, 'approved_at'),
      publishedAt: _optionalTime(json, 'published_at'),
      editionDate: _optionalDate(json, 'edition_date'),
      flaggedAt: _optionalTime(json, 'flagged_at'),
      retractionNote: _optionalText(json, 'retraction_note'),
      correctionNote: _optionalText(json, 'correction_note'),
      sourceId: _text(candidate, 'source_id'),
      sourceTitle: _text(candidate, 'title'),
      sourcePublishedOn: _optionalDate(candidate, 'published_on'),
    );
  }

  final String id;
  final String candidateId;
  final int version;
  final EditorialStatus status;
  final RetractionStatus retraction;
  final CancerTag cancerTag;
  final EvidenceStage evidenceStage;
  final bool isSupportiveCare;
  final String badge;
  final String headline;
  final int composite;
  final bool gatePasses;
  final int findingCount;

  /// Claims the fact check flagged. Null until the fact check returns.
  final int? factCheckFlags;
  final DateTime createdAt;
  final RowVersion updatedAt;
  final DateTime? approvedAt;
  final DateTime? publishedAt;
  final CalendarDate? editionDate;
  final DateTime? flaggedAt;
  final String? retractionNote;
  final String? correctionNote;
  final String sourceId;
  final String sourceTitle;
  final CalendarDate? sourcePublishedOn;

  /// For edition assembly.
  EditionEntry get editionEntry => EditionEntry(
    id: id,
    isSupportiveCare: isSupportiveCare,
    retraction: retraction,
    approvedAt: approvedAt,
    composite: composite,
    alreadyPublished: status == EditorialStatus.published,
  );
}

/// The columns the review screen needs: the whole draft, its source and
/// the source's definition.
const draftDetailColumns =
    '*, candidate:candidates(id, source_id, url, title, publisher, '
    'published_on, doi, nct, pmid, license_tier, public_text, '
    'registry_metadata, integrity, editor_note, text_purge_after, '
    'source:sources(name, lane, authority))';

/// The source a draft was written from.
final class CandidateDetail {
  const CandidateDetail({
    required this.id,
    required this.sourceId,
    required this.sourceName,
    required this.url,
    required this.title,
    required this.licenseTier,
    required this.integrity,
    this.publisher,
    this.publishedOn,
    this.doi,
    this.nct,
    this.pmid,
    this.publicText,
    this.registryMetadata,
    this.editorNote,
    this.textPurgeAfter,
  });

  factory CandidateDetail.fromJson(Json json) => CandidateDetail(
    id: _text(json, 'id'),
    sourceId: _text(json, 'source_id'),
    sourceName: switch (json['source']) {
      {'name': final String name} => name,
      _ => _text(json, 'source_id'),
    },
    url: _text(json, 'url'),
    title: _text(json, 'title'),
    publisher: _optionalText(json, 'publisher'),
    publishedOn: _optionalDate(json, 'published_on'),
    doi: _optionalText(json, 'doi'),
    nct: _optionalText(json, 'nct'),
    pmid: _optionalText(json, 'pmid'),
    licenseTier: _text(json, 'license_tier'),
    publicText: _optionalText(json, 'public_text'),
    registryMetadata: _optionalText(json, 'registry_metadata'),
    integrity: _object(json, 'integrity'),
    editorNote: _optionalText(json, 'editor_note'),
    textPurgeAfter: _optionalTime(json, 'text_purge_after'),
  );

  final String id;
  final String sourceId;
  final String sourceName;
  final String url;
  final String title;
  final String? publisher;
  final CalendarDate? publishedOn;
  final String? doi;
  final String? nct;
  final String? pmid;
  final String licenseTier;

  /// Null once the text has been purged.
  final String? publicText;
  final String? registryMetadata;
  final Json integrity;
  final String? editorNote;
  final DateTime? textPurgeAfter;

  /// The record the rules check a draft against, as the pipeline and the
  /// publish job build it. Null once the text has been purged.
  SourceRecord? get sourceRecord => switch (publicText) {
    final String text => sourceRecordFor(
      url: url,
      title: title,
      publicText: text,
      registryMetadata: registryMetadata,
    ),
    null => null,
  };
}

/// A whole draft with its source.
final class DraftDetail {
  const DraftDetail({
    required this.summary,
    required this.jurisdiction,
    required this.approvalPathway,
    required this.whyItMatters,
    required this.layerTwoBody,
    required this.studyContext,
    required this.glossary,
    required this.primarySourceUrl,
    required this.findings,
    required this.codeScores,
    required this.finalScores,
    required this.gateReasons,
    required this.promptVersion,
    required this.model,
    required this.candidate,
    this.modelScores,
    this.factCheck,
  });

  factory DraftDetail.fromJson(Json json) {
    final candidate = _object(json, 'candidate');
    final modelScores = json['model_scores'];
    final factCheck = json['fact_check'];
    return DraftDetail(
      summary: DraftSummary.fromJson({
        ...json,
        'candidate': {
          'title': candidate['title'],
          'source_id': candidate['source_id'],
          'published_on': candidate['published_on'],
        },
      }),
      jurisdiction: _wire(Jurisdiction.fromWire, json, 'jurisdiction'),
      approvalPathway: _wire(
        ApprovalPathway.fromWire,
        json,
        'approval_pathway',
      ),
      whyItMatters: _text(json, 'why_it_matters'),
      layerTwoBody: _text(json, 'layer_two_body'),
      studyContext: _text(json, 'study_context'),
      glossary: glossaryFromJson(json['glossary']),
      primarySourceUrl: _text(_object(json, 'primary_source'), 'url'),
      findings: [
        for (final f in _list(json, 'findings')) StoredFinding.fromJson(f),
      ],
      codeScores: subscoresFromJson(json['code_scores']),
      modelScores: modelScores == null ? null : subscoresFromJson(modelScores),
      finalScores: subscoresFromJson(json['final_scores']),
      gateReasons: [
        for (final reason in _list(json, 'gate_reasons'))
          if (reason is String) reason,
      ],
      factCheck: factCheck is List<Object?>
          ? [for (final claim in factCheck) CheckedClaimView.fromJson(claim)]
          : null,
      promptVersion: _text(json, 'prompt_version'),
      model: _text(json, 'model'),
      candidate: CandidateDetail.fromJson(candidate),
    );
  }

  final DraftSummary summary;
  final Jurisdiction jurisdiction;
  final ApprovalPathway approvalPathway;
  final String whyItMatters;
  final String layerTwoBody;
  final String studyContext;
  final List<GlossaryEntry> glossary;
  final String primarySourceUrl;
  final List<StoredFinding> findings;
  final Subscores codeScores;
  final Subscores? modelScores;
  final Subscores finalScores;
  final List<String> gateReasons;
  final List<CheckedClaimView>? factCheck;
  final String promptVersion;
  final String model;
  final CandidateDetail candidate;

  String get id => summary.id;
  RowVersion get updatedAt => summary.updatedAt;
  EditorialStatus get status => summary.status;

  /// The text and classification as stored, for the editing form.
  DraftEdit get stored => DraftEdit(
    cancerTag: summary.cancerTag,
    evidenceStage: summary.evidenceStage,
    jurisdiction: jurisdiction,
    approvalPathway: approvalPathway,
    isSupportiveCare: summary.isSupportiveCare,
    badge: summary.badge,
    headline: summary.headline,
    whyItMatters: whyItMatters,
    layerTwoBody: layerTwoBody,
    studyContext: studyContext,
    glossary: glossary,
    correctionNote: summary.correctionNote,
  );
}

/// The fields an editor may change, with their current values.
final class DraftEdit {
  const DraftEdit({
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
    this.correctionNote,
  });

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
  final String? correctionNote;

  DraftEdit copyWith({
    CancerTag? cancerTag,
    EvidenceStage? evidenceStage,
    Jurisdiction? jurisdiction,
    ApprovalPathway? approvalPathway,
    bool? isSupportiveCare,
    String? badge,
    String? headline,
    String? whyItMatters,
    String? layerTwoBody,
    String? studyContext,
    List<GlossaryEntry>? glossary,
    String? correctionNote,
  }) => DraftEdit(
    cancerTag: cancerTag ?? this.cancerTag,
    evidenceStage: evidenceStage ?? this.evidenceStage,
    jurisdiction: jurisdiction ?? this.jurisdiction,
    approvalPathway: approvalPathway ?? this.approvalPathway,
    isSupportiveCare: isSupportiveCare ?? this.isSupportiveCare,
    badge: badge ?? this.badge,
    headline: headline ?? this.headline,
    whyItMatters: whyItMatters ?? this.whyItMatters,
    layerTwoBody: layerTwoBody ?? this.layerTwoBody,
    studyContext: studyContext ?? this.studyContext,
    glossary: glossary ?? this.glossary,
    correctionNote: correctionNote ?? this.correctionNote,
  );

  /// The draft as the rules see it.
  Draft toDraft(String primarySourceUrl) => Draft(
    badge: badge,
    headline: headline,
    whyItMatters: whyItMatters,
    layerTwoBody: layerTwoBody,
    studyContext: studyContext,
    primarySourceUrl: primarySourceUrl,
    glossary: glossary,
    correctionNote: correctionNote,
  );

  /// The text in the shape `public.edit_draft` and `public.correct_story`
  /// read. The correction note travels separately.
  Json toTextJson() => {
    'cancer_tag': cancerTag.wire,
    'evidence_stage': evidenceStage.wire,
    'jurisdiction': jurisdiction.wire,
    'approval_pathway': approvalPathway.wire,
    'is_supportive_care': isSupportiveCare,
    'badge': badge,
    'headline': headline,
    'why_it_matters': whyItMatters,
    'layer_two_body': layerTwoBody,
    'study_context': studyContext,
    'glossary': [for (final entry in glossary) entry.toJson()],
  };

  /// Whether the reader-facing text or classification differs from [other].
  bool sameTextAs(DraftEdit other) =>
      cancerTag == other.cancerTag &&
      evidenceStage == other.evidenceStage &&
      jurisdiction == other.jurisdiction &&
      approvalPathway == other.approvalPathway &&
      isSupportiveCare == other.isSupportiveCare &&
      badge == other.badge &&
      headline == other.headline &&
      whyItMatters == other.whyItMatters &&
      layerTwoBody == other.layerTwoBody &&
      studyContext == other.studyContext &&
      glossary.length == other.glossary.length &&
      [
        for (var i = 0; i < glossary.length; i++)
          glossary[i].term == other.glossary[i].term &&
              glossary[i].definition == other.glossary[i].definition,
      ].every((same) => same);
}

/// One editorial decision on a draft.
final class DecisionRow {
  const DecisionRow({
    required this.action,
    required this.fromStatus,
    required this.toStatus,
    required this.createdAt,
    this.reason,
  });

  factory DecisionRow.fromJson(Json json) => DecisionRow(
    action: _text(json, 'action'),
    fromStatus: _text(json, 'from_status'),
    toStatus: _text(json, 'to_status'),
    reason: _optionalText(json, 'reason'),
    createdAt: _time(json, 'created_at'),
  );

  final String action;
  final String fromStatus;
  final String toStatus;
  final String? reason;
  final DateTime createdAt;
}

/// Another version of the same study's draft.
final class DraftVersion {
  const DraftVersion({
    required this.id,
    required this.version,
    required this.status,
  });

  factory DraftVersion.fromJson(Json json) => DraftVersion(
    id: _text(json, 'id'),
    version: _int(json, 'version'),
    status: _wire(EditorialStatus.fromWire, json, 'status'),
  );

  final String id;
  final int version;
  final EditorialStatus status;
}

/// The owner's rating of a draft during shadow mode.
final class DraftRating {
  const DraftRating({required this.rating, this.notes});

  factory DraftRating.fromJson(Json json) => DraftRating(
    rating: _int(json, 'rating'),
    notes: _optionalText(json, 'notes'),
  );

  final int rating;
  final String? notes;
}

/// Everything the review screen shows.
final class ReviewBundle {
  const ReviewBundle({
    required this.draft,
    required this.decisions,
    required this.versions,
    this.rating,
  });

  final DraftDetail draft;
  final List<DecisionRow> decisions;
  final List<DraftVersion> versions;
  final DraftRating? rating;
}

/// An edition row.
final class EditionRow {
  const EditionRow({
    required this.date,
    required this.status,
    required this.storyIds,
    required this.requestedStoryIds,
    required this.retractedIds,
    this.keyId,
    this.publishedAt,
    this.requestedAt,
    this.publishStartedAt,
    this.lastError,
  });

  factory EditionRow.fromJson(Json json) {
    List<String> ids(String key) => [
      for (final id in (json[key] as List<Object?>?) ?? const <Object?>[])
        if (id is String) id,
    ];
    return EditionRow(
      date:
          _optionalDate(json, 'edition_date') ??
          (throw const FormatException('An edition has no date')),
      status: _text(json, 'status'),
      storyIds: ids('story_ids'),
      requestedStoryIds: ids('requested_story_ids'),
      retractedIds: ids('retracted_ids'),
      keyId: _optionalText(json, 'key_id'),
      publishedAt: _optionalTime(json, 'published_at'),
      requestedAt: _optionalTime(json, 'requested_at'),
      publishStartedAt: _optionalTime(json, 'publish_started_at'),
      lastError: _optionalText(json, 'last_error'),
    );
  }

  final CalendarDate date;

  /// queued, publishing, published, failed or cancelled.
  final String status;

  /// The stories as last published.
  final List<String> storyIds;

  /// The stories the editor queued.
  final List<String> requestedStoryIds;
  final List<String> retractedIds;
  final String? keyId;
  final DateTime? publishedAt;
  final DateTime? requestedAt;
  final DateTime? publishStartedAt;
  final String? lastError;
}

/// One pipeline, sweep or publish run.
final class RunRow {
  const RunRow({
    required this.id,
    required this.job,
    required this.status,
    required this.startedAt,
    required this.counts,
    required this.spendMicros,
    this.finishedAt,
    this.stopReason,
    this.githubRunId,
  });

  factory RunRow.fromJson(Json json) => RunRow(
    id: _int(json, 'id'),
    job: _text(json, 'job'),
    status: _text(json, 'status'),
    startedAt: _time(json, 'started_at'),
    finishedAt: _optionalTime(json, 'finished_at'),
    stopReason: _optionalText(json, 'stop_reason'),
    counts: _object(json, 'counts'),
    spendMicros: _int(json, 'spend_micros'),
    githubRunId: _optionalText(json, 'github_run_id'),
  );

  final int id;
  final String job;
  final String status;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String? stopReason;
  final Json counts;
  final int spendMicros;
  final String? githubRunId;
}

/// A source and its fetch health.
final class SourceRow {
  const SourceRow({
    required this.id,
    required this.name,
    required this.lane,
    required this.enabled,
    required this.consecutiveFailures,
    this.lastAttemptAt,
    this.lastSuccessAt,
    this.lastError,
    this.lastItemCount,
  });

  factory SourceRow.fromJson(Json json) => SourceRow(
    id: _text(json, 'id'),
    name: _text(json, 'name'),
    lane: _text(json, 'lane'),
    enabled: _bool(json, 'enabled'),
    consecutiveFailures: _int(json, 'consecutive_failures'),
    lastAttemptAt: _optionalTime(json, 'last_attempt_at'),
    lastSuccessAt: _optionalTime(json, 'last_success_at'),
    lastError: _optionalText(json, 'last_error'),
    lastItemCount: _optionalInt(json, 'last_item_count'),
  );

  final String id;
  final String name;
  final String lane;
  final bool enabled;
  final int consecutiveFailures;
  final DateTime? lastAttemptAt;
  final DateTime? lastSuccessAt;
  final String? lastError;
  final int? lastItemCount;
}

/// What the Health screen shows.
final class HealthReport {
  const HealthReport({
    required this.runs,
    required this.sources,
    required this.spendMicros,
  });

  final List<RunRow> runs;
  final List<SourceRow> sources;

  /// Gemini spend so far this month, in millionths of a US dollar.
  final int spendMicros;
}
