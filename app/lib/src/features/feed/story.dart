import 'package:flutter/foundation.dart';

import '../filters/comfort_preferences.dart';

/// One vetted story in a daily edition. Immutable, handwritten, no codegen.
@immutable
class Story {
  const Story({
    required this.id,
    required this.badge,
    required this.cancerTag,
    required this.headline,
    required this.whyItMatters,
    required this.layerTwoBody,
    required this.studyContext,
    required this.primarySourceLabel,
    required this.primarySourceUrl,
    this.nodCount = 0,
    this.sourceName,
    this.publishedAt,
    this.sourcePublishedAt,
    this.editionDate,
    this.jurisdiction,
    this.approvalPathway,
    this.evidenceStage,
    this.isSupportiveCare = false,
    this.correctionNote,
  });

  final String id;
  final String badge;
  final String cancerTag;
  final String headline;
  final String whyItMatters;
  final String layerTwoBody;
  final String studyContext;
  final String primarySourceLabel;
  final String primarySourceUrl;
  final int nodCount;
  final String? sourceName;
  final DateTime? publishedAt;
  final DateTime? sourcePublishedAt;
  final String? editionDate;
  final String? jurisdiction;
  final String? approvalPathway;
  final String? evidenceStage;
  final bool isSupportiveCare;
  final String? correctionNote;

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Credibility label formatted with a middle dot (`·`) instead of a hyphen.
  String get formattedBadge => badge.replaceAll(' - ', ' \u00B7 ');

  /// Date shown to readers: primary source publication date when available,
  /// otherwise the Chairside edition publish timestamp.
  DateTime? get displayDate => sourcePublishedAt ?? publishedAt;

  /// Human-readable UTC calendar date (e.g., `Jan 17, 2025`).
  String? get formattedDate {
    final date = displayDate;
    if (date == null) return null;
    final utc = date.toUtc();
    return '${_months[utc.month - 1]} ${utc.day}, ${utc.year}';
  }

  /// Concise jurisdiction badge shown on regulatory approvals.
  String? get jurisdictionBadge {
    switch (jurisdiction?.trim().toUpperCase()) {
      case 'US_FDA':
        return 'U.S. FDA';
      case 'EU_EMA':
        return 'EU EMA';
      case 'UK_MHRA':
        return 'UK MHRA';
      case 'HEALTH_CANADA':
        return 'Health Canada';
      default:
        return null;
    }
  }

  bool get isAcceleratedApproval =>
      approvalPathway?.trim().toLowerCase() == 'accelerated';

  bool get hasCorrectionNote =>
      correctionNote != null && correctionNote!.trim().isNotEmpty;

  /// Whether this story matches the selected in-memory diagnosis filter.
  bool matchesTag(String selectedTag) {
    if (selectedTag == ComfortPreferences.allCancerAdvancesTag) {
      return true;
    }
    if (selectedTag == 'Supportive Care') {
      return cancerTag == 'Supportive Care' || isSupportiveCare;
    }
    return ComfortPreferences.normalizeCancerTag(cancerTag) == selectedTag;
  }

  /// Concise primary source attribution for Layer 1 (Apple 1.4.1 compliance).
  String get resolvedSourceName {
    final explicit = sourceName?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final host = Uri.tryParse(primarySourceUrl)?.host.toLowerCase() ?? '';
    if (host.contains('fda.gov')) return 'U.S. FDA';
    if (host.contains('pubmed.ncbi.nlm.nih.gov')) return 'PubMed';
    if (host.contains('clinicaltrials.gov')) return 'ClinicalTrials.gov';
    if (host.contains('cancer.gov')) return 'NCI';
    if (host.contains('asco.org')) return 'ASCO';
    if (host.contains('nejm.org')) return 'NEJM';
    if (host.contains('thelancet.com')) return 'The Lancet';
    return host.replaceFirst('www.', '');
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  Story copyWith({
    int? nodCount,
    String? correctionNote,
  }) {
    return Story(
      id: id,
      badge: badge,
      cancerTag: cancerTag,
      headline: headline,
      whyItMatters: whyItMatters,
      layerTwoBody: layerTwoBody,
      studyContext: studyContext,
      primarySourceLabel: primarySourceLabel,
      primarySourceUrl: primarySourceUrl,
      nodCount: nodCount ?? this.nodCount,
      sourceName: sourceName,
      publishedAt: publishedAt,
      sourcePublishedAt: sourcePublishedAt,
      editionDate: editionDate,
      jurisdiction: jurisdiction,
      approvalPathway: approvalPathway,
      evidenceStage: evidenceStage,
      isSupportiveCare: isSupportiveCare,
      correctionNote: correctionNote ?? this.correctionNote,
    );
  }

  factory Story.fromJson(Map<String, dynamic> json) {
    final cancerTag = json['cancer_tag'] as String;
    final rawSupportive = json['is_supportive_care'];
    return Story(
      id: json['id'] as String,
      badge: json['badge'] as String,
      cancerTag: cancerTag,
      headline: json['headline'] as String,
      whyItMatters: json['why_it_matters'] as String,
      layerTwoBody: json['layer_two_body'] as String,
      studyContext: json['study_context'] as String,
      primarySourceLabel: json['primary_source_label'] as String,
      primarySourceUrl: json['primary_source_url'] as String,
      nodCount: (json['nod_count'] as num?)?.toInt() ?? 0,
      sourceName: json['source_name'] as String?,
      publishedAt: _parseDate(json['published_at']),
      sourcePublishedAt: _parseDate(json['source_published_at']),
      editionDate: json['edition_date'] as String?,
      jurisdiction: json['jurisdiction'] as String?,
      approvalPathway: json['approval_pathway'] as String?,
      evidenceStage: json['evidence_stage'] as String?,
      isSupportiveCare:
          rawSupportive is bool ? rawSupportive : cancerTag == 'Supportive Care',
      correctionNote: json['correction_note'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'badge': badge,
        'cancer_tag': cancerTag,
        'headline': headline,
        'why_it_matters': whyItMatters,
        'layer_two_body': layerTwoBody,
        'study_context': studyContext,
        'primary_source_label': primarySourceLabel,
        'primary_source_url': primarySourceUrl,
        'nod_count': nodCount,
        if (sourceName != null) 'source_name': sourceName,
        if (publishedAt != null)
          'published_at': publishedAt!.toUtc().toIso8601String(),
        if (sourcePublishedAt != null)
          'source_published_at': sourcePublishedAt!.toUtc().toIso8601String(),
        if (editionDate != null) 'edition_date': editionDate,
        if (jurisdiction != null) 'jurisdiction': jurisdiction,
        if (approvalPathway != null) 'approval_pathway': approvalPathway,
        if (evidenceStage != null) 'evidence_stage': evidenceStage,
        'is_supportive_care': isSupportiveCare,
        if (correctionNote != null) 'correction_note': correctionNote,
      };

  @override
  bool operator ==(Object other) =>
      other is Story &&
      other.id == id &&
      other.nodCount == nodCount &&
      other.sourceName == sourceName &&
      other.publishedAt == publishedAt &&
      other.sourcePublishedAt == sourcePublishedAt &&
      other.jurisdiction == jurisdiction &&
      other.approvalPathway == approvalPathway &&
      other.isSupportiveCare == isSupportiveCare &&
      other.correctionNote == correctionNote;

  @override
  int get hashCode => Object.hash(
        id,
        nodCount,
        sourceName,
        publishedAt,
        sourcePublishedAt,
        jurisdiction,
        approvalPathway,
        isSupportiveCare,
        correctionNote,
      );
}

/// A fetched or cached edition corpus.
///
/// Retains all published stories up to the fetch limit so diagnosis filtering
/// happens strictly in memory without exposing user interests over the network.
@immutable
class EditionPayload {
  const EditionPayload({
    required this.editionDate,
    required this.stories,
    this.fromCache = false,
  });

  final String editionDate;
  final List<Story> stories;
  final bool fromCache;

  EditionPayload copyWith({
    String? editionDate,
    List<Story>? stories,
    bool? fromCache,
  }) {
    return EditionPayload(
      editionDate: editionDate ?? this.editionDate,
      stories: stories ?? this.stories,
      fromCache: fromCache ?? this.fromCache,
    );
  }

  factory EditionPayload.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) {
    final raw = (json['stories'] as List<dynamic>)
        .map((e) => Story.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    return EditionPayload(
      editionDate: json['edition_date'] as String? ?? '',
      stories: raw,
      fromCache: fromCache,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'edition_date': editionDate,
        'stories': stories.map((s) => s.toJson()).toList(),
      };
}
