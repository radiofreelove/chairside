import 'package:flutter/foundation.dart';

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
    required this.nodCount,
    this.sourceName,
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

  /// Credibility label formatted with a middle dot (`·`) instead of a hyphen.
  String get formattedBadge => badge.replaceAll(' - ', ' \u00B7 ');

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

  Story copyWith({int? nodCount}) {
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
    );
  }

  factory Story.fromJson(Map<String, dynamic> json) {
    return Story(
      id: json['id'] as String,
      badge: json['badge'] as String,
      cancerTag: json['cancer_tag'] as String,
      headline: json['headline'] as String,
      whyItMatters: json['why_it_matters'] as String,
      layerTwoBody: json['layer_two_body'] as String,
      studyContext: json['study_context'] as String,
      primarySourceLabel: json['primary_source_label'] as String,
      primarySourceUrl: json['primary_source_url'] as String,
      nodCount: (json['nod_count'] as num?)?.toInt() ?? 0,
      sourceName: json['source_name'] as String?,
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
      };

  @override
  bool operator ==(Object other) =>
      other is Story && other.id == id && other.nodCount == nodCount;

  @override
  int get hashCode => Object.hash(id, nodCount);
}

/// A finite daily edition. The payload enforces the session cap on decode.
@immutable
class EditionPayload {
  const EditionPayload({required this.editionDate, required this.stories});

  final String editionDate;
  final List<Story> stories;

  factory EditionPayload.fromJson(Map<String, dynamic> json) {
    final raw = (json['stories'] as List<dynamic>)
        .map((e) => Story.fromJson(e as Map<String, dynamic>))
        .toList();
    return EditionPayload(
      editionDate: json['edition_date'] as String? ?? '',
      stories: raw.take(6).toList(growable: false),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'edition_date': editionDate,
        'stories': stories.map((s) => s.toJson()).toList(),
      };
}
