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
  static String formatCalendarDate(DateTime date) {
    final utc = date.toUtc();
    return '${_months[utc.month - 1]} ${utc.day}, ${utc.year}';
  }

  /// Parses an ISO-8601 date or timestamp into a readable UTC calendar date.
  static String? formatIsoDate(String? raw) {
    final parsed = _parseDate(raw);
    if (parsed == null) return null;
    return formatCalendarDate(parsed);
  }

  /// Human-readable UTC calendar date (e.g., `Jan 17, 2025`).
  String? get formattedDate {
    final date = displayDate;
    if (date == null) return null;
    return formatCalendarDate(date);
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

  static bool _matchesHost(String host, String domain) =>
      host == domain || host.endsWith('.$domain');

  /// Concise primary source attribution for Layer 1 (Apple 1.4.1 compliance).
  String get resolvedSourceName {
    final explicit = sourceName?.trim();
    if (explicit != null &&
        explicit.isNotEmpty &&
        explicit.toLowerCase() != 'primary source') {
      return explicit;
    }
    final host = Uri.tryParse(primarySourceUrl.trim())?.host.toLowerCase() ?? '';
    if (_matchesHost(host, 'fda.gov')) return 'U.S. FDA';
    if (_matchesHost(host, 'pubmed.ncbi.nlm.nih.gov') ||
        _matchesHost(host, 'ncbi.nlm.nih.gov')) {
      return 'PubMed';
    }
    if (_matchesHost(host, 'europepmc.org')) return 'Europe PMC';
    if (_matchesHost(host, 'clinicaltrials.gov')) return 'ClinicalTrials.gov';
    if (_matchesHost(host, 'cancer.gov')) return 'NCI';
    if (_matchesHost(host, 'asco.org')) return 'ASCO';
    if (_matchesHost(host, 'esmo.org')) return 'ESMO';
    if (_matchesHost(host, 'nejm.org')) return 'NEJM';
    if (_matchesHost(host, 'thelancet.com')) return 'The Lancet';
    if (_matchesHost(host, 'jamanetwork.com')) return 'JAMA Oncology';
    if (_matchesHost(host, 'ema.europa.eu')) return 'European Medicines Agency';
    if (_matchesHost(host, 'gov.uk')) return 'UK MHRA';
    if (_matchesHost(host, 'canada.ca')) return 'Health Canada';
    if (_matchesHost(host, 'bmj.com')) return 'BMJ';
    if (_matchesHost(host, 'nature.com')) return 'Nature Medicine';
    if (_matchesHost(host, 'cochranelibrary.com')) return 'Cochrane Library';
    final cleaned = host.replaceFirst(RegExp(r'^www\.'), '');
    return cleaned.isNotEmpty ? cleaned : 'Primary Source';
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  static String _requireString(
    Map<String, dynamic> json,
    String key, {
    bool nonEmpty = false,
  }) {
    final raw = json[key];
    if (raw is! String) {
      throw FormatException('Missing or invalid string field "$key"');
    }
    if (nonEmpty && raw.trim().isEmpty) {
      throw FormatException('Required string field "$key" cannot be blank');
    }
    return raw;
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
    final id = _requireString(json, 'id', nonEmpty: true);
    final badge = _requireString(json, 'badge');
    final cancerTag = _requireString(json, 'cancer_tag');
    final headline = _requireString(json, 'headline', nonEmpty: true);
    final whyItMatters = _requireString(json, 'why_it_matters');
    final layerTwoBody = _requireString(json, 'layer_two_body');
    final studyContext = _requireString(json, 'study_context');
    final primarySourceLabel = _requireString(json, 'primary_source_label');
    final primarySourceUrl =
        _requireString(json, 'primary_source_url', nonEmpty: true);
    final rawSupportive = json['is_supportive_care'];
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
      other.badge == badge &&
      other.cancerTag == cancerTag &&
      other.headline == headline &&
      other.whyItMatters == whyItMatters &&
      other.layerTwoBody == layerTwoBody &&
      other.studyContext == studyContext &&
      other.primarySourceLabel == primarySourceLabel &&
      other.primarySourceUrl == primarySourceUrl &&
      other.nodCount == nodCount &&
      other.sourceName == sourceName &&
      other.publishedAt == publishedAt &&
      other.sourcePublishedAt == sourcePublishedAt &&
      other.editionDate == editionDate &&
      other.jurisdiction == jurisdiction &&
      other.approvalPathway == approvalPathway &&
      other.evidenceStage == evidenceStage &&
      other.isSupportiveCare == isSupportiveCare &&
      other.correctionNote == correctionNote;

  @override
  int get hashCode => Object.hash(
        id,
        badge,
        cancerTag,
        headline,
        whyItMatters,
        layerTwoBody,
        studyContext,
        primarySourceLabel,
        primarySourceUrl,
        nodCount,
        sourceName,
        publishedAt,
        sourcePublishedAt,
        editionDate,
        jurisdiction,
        approvalPathway,
        evidenceStage,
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
    this.cachedAt,
  });

  static const Duration staleCacheThreshold = Duration(days: 7);

  final String editionDate;
  final List<Story> stories;
  final bool fromCache;
  final DateTime? cachedAt;

  bool isStaleAt(DateTime now) {
    if (!fromCache || cachedAt == null) return false;
    return now.toUtc().difference(cachedAt!.toUtc()) > staleCacheThreshold;
  }

  bool get isStaleCache => isStaleAt(DateTime.now());

  EditionPayload copyWith({
    String? editionDate,
    List<Story>? stories,
    bool? fromCache,
    DateTime? cachedAt,
  }) {
    return EditionPayload(
      editionDate: editionDate ?? this.editionDate,
      stories: stories ?? this.stories,
      fromCache: fromCache ?? this.fromCache,
      cachedAt: cachedAt ?? this.cachedAt,
    );
  }

  factory EditionPayload.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
    DateTime? cachedAt,
  }) {
    final rawList = json['stories'];
    if (rawList is! List<dynamic>) {
      throw const FormatException('Expected "stories" list in EditionPayload');
    }
    final parsed = <Story>[];
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) continue;
      try {
        parsed.add(Story.fromJson(item));
      } catch (_) {
        // Skip only malformed individual rows rather than dropping the edition.
      }
    }
    return EditionPayload(
      editionDate: json['edition_date'] as String? ?? '',
      stories: List<Story>.unmodifiable(parsed),
      fromCache: fromCache,
      cachedAt: cachedAt ?? Story._parseDate(json['cached_at']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'edition_date': editionDate,
        if (cachedAt != null) 'cached_at': cachedAt!.toUtc().toIso8601String(),
        'stories': stories.map((s) => s.toJson()).toList(),
      };
}
