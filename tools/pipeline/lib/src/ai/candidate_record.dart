/// What the model steps know about a candidate.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart' show SourceRecord;

import '../desk_enums.dart';
import '../screen/screener.dart';
import '../text/html_text.dart';

/// A candidate as the triage, draft and fact-check steps see it: the
/// desk's row, or a screened item before it is stored.
final class CandidateRecord {
  const CandidateRecord({
    required this.key,
    required this.url,
    required this.title,
    required this.publicText,
    required this.sourceName,
    required this.lane,
    required this.authority,
    required this.licenseTier,
    this.candidateId,
    this.publisher,
    this.publishedOn,
    this.registryMetadata,
    this.sourceJurisdiction,
    this.identifiers = const StudyIdentifiers(),
    this.editorNote,
  });

  /// Builds a record from a screened item. [key] names it in batches.
  factory CandidateRecord.fromScreened(
    ScreenedCandidate candidate, {
    String? candidateId,
  }) {
    final item = candidate.item;
    return CandidateRecord(
      key: candidate.urlKey,
      candidateId: candidateId,
      url: item.url,
      title: item.title,
      publicText: item.publicText,
      sourceName: item.source.name,
      lane: item.source.lane,
      authority: item.source.authority,
      licenseTier: item.licenseTier,
      publisher: item.publisher,
      publishedOn: item.publishedOn,
      registryMetadata: item.registryMetadata,
      sourceJurisdiction: item.source.jurisdiction,
      identifiers: StudyIdentifiers(
        doi: item.doi,
        nct: item.nct,
        pmid: item.pmid,
      ),
    );
  }

  /// A unique key for batch requests, such as the URL key or the row id.
  final String key;

  /// The desk's `candidates.id`, once stored.
  final String? candidateId;
  final String url;
  final String title;

  /// Text a model may read under the source's license tier.
  final String publicText;
  final String sourceName;
  final SourceLane lane;
  final SourceAuthority authority;
  final LicenseTier licenseTier;
  final String? publisher;
  final CalendarDate? publishedOn;
  final String? registryMetadata;

  /// The jurisdiction fixed by the source, for regulators.
  final Jurisdiction? sourceJurisdiction;

  /// The study's DOI, NCT number and PubMed ID, where known.
  final StudyIdentifiers identifiers;

  /// What the editor asked a new draft to change, when they sent an earlier
  /// draft back with public.request_redraft. Null for a first draft.
  final String? editorNote;

  /// The source as a story cites it. Throws [StateError] when the record
  /// has no publication date (screening drops undated items, so a stored
  /// candidate always has one).
  PrimarySource get primarySource {
    final date = publishedOn;
    if (date == null) throw StateError('$url has no publication date');
    return PrimarySource(
      title: title,
      publisher: switch (publisher?.trim()) {
        final String name when name.isNotEmpty => name,
        _ => sourceName,
      },
      url: url,
      publishedOn: date,
      identifiers: identifiers,
    );
  }

  /// The public text as sent to a model: capped, as everywhere else.
  String get modelText => capText(publicText);

  /// What grounding and the fact check compare a draft against: the title,
  /// the public text and any registry metadata.
  SourceRecord get sourceRecord => SourceRecord(
    url: url,
    title: title,
    text: [
      modelText,
      if (registryMetadata case final metadata?)
        'ClinicalTrials.gov registry record:\n$metadata',
    ].join('\n\n'),
  );
}
