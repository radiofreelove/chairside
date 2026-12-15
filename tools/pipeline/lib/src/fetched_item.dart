/// One item read from a source, before any check.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';

import 'desk_enums.dart';
import 'sources/source_config.dart';

/// An item as an adapter returns it.
final class FetchedItem {
  FetchedItem({
    required this.source,
    required this.url,
    required this.title,
    required this.publicText,
    this.publisher,
    this.publishedOn,
    this.doi,
    this.nct,
    this.pmid,
    this.publicationTypes = const [],
    this.registryMetadata,
  });

  final SourceConfig source;

  /// The item's own page, https, exactly as it will be cited.
  final String url;
  final String title;

  /// Text a model may read under the source's license tier: for
  /// abstract-only sources, the abstract alone.
  String publicText;
  final String? publisher;
  final CalendarDate? publishedOn;
  final String? doi;
  String? nct;
  final String? pmid;
  final List<String> publicationTypes;

  /// A labeled summary of the trial registration, added by the integrity
  /// step.
  String? registryMetadata;

  LicenseTier get licenseTier => source.licenseTier;

  /// The item as the prefilter sees it.
  Candidate get asCandidate => Candidate(
    url: url,
    title: title,
    publicText: publicText,
    publicationTypes: publicationTypes,
  );

  /// The item as deduplication sees it.
  SourceItem get asSourceItem => SourceItem(
    url: url,
    authority: source.authority,
    doi: doi,
    nct: nct,
    pmid: pmid,
  );

  @override
  String toString() => 'FetchedItem(${source.id}, $url)';
}
