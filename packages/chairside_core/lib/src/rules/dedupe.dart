import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

import '../model/story.dart';
import 'findings.dart';
import 'source_record.dart';

/// One spelling for every address that opens the same page.
///
/// The scheme becomes https, the host becomes lowercase, and the fragment, the
/// default port, a trailing slash, and tracking parameters are dropped.
String canonicalUrl(String url) {
  final uri = Uri.parse(url.trim());
  final query = [
    for (final MapEntry(key: name, value: values)
        in uri.queryParametersAll.entries)
      if (!_tracking.hasMatch(name))
        for (final value in values) (name, value),
  ]..sort((a, b) => '${a.$1}=${a.$2}'.compareTo('${b.$1}=${b.$2}'));
  final path = uri.path.length > 1 && uri.path.endsWith('/')
      ? uri.path.substring(0, uri.path.length - 1)
      : uri.path;
  final port = uri.hasPort && uri.port != 443 && uri.port != 80
      ? ':${uri.port}'
      : '';
  final search = query
      .map(
        (pair) =>
            '${Uri.encodeQueryComponent(pair.$1)}='
            '${Uri.encodeQueryComponent(pair.$2)}',
      )
      .join('&');
  return 'https://${uri.host.toLowerCase()}$port${path.isEmpty ? '/' : path}'
      '${search.isEmpty ? '' : '?$search'}';
}

final _tracking = RegExp(
  r'^(?:utm_\w+|gclid|fbclid|mc_cid|mc_eid|cmpid|ref|source|rss)$',
  caseSensitive: false,
);

/// The SHA-256 of the canonical form of [url], in lowercase hex.
String urlFingerprint(String url) =>
    sha256.convert(utf8.encode(canonicalUrl(url))).toString();

/// Every key that names the study in [identifiers].
Set<String> studyKeys(SourceIdentifiers identifiers) => {
  if (identifiers.doi case final doi?) 'doi:${normalizeDoi(doi)}',
  if (identifiers.nct case final nct?) 'nct:${nct.trim().toUpperCase()}',
  if (identifiers.pmid case final pmid?) 'pmid:${pmid.trim()}',
};

/// A DOI in lowercase, without a link prefix.
String normalizeDoi(String doi) => doi.trim().toLowerCase().replaceFirst(
  RegExp(r'^(?:https?://(?:dx\.)?doi\.org/|doi:\s*)'),
  '',
);

/// The key that a study is stored under.
///
/// A regulator's decision is news of its own, so it is keyed by its page and
/// not by the trial behind it.
String clusterKey(SourceRecord source) => source.isRegulator
    ? 'url:${urlFingerprint(source.url)}'
    : studyKeys(source.identifiers).firstOrNull ??
          'url:${urlFingerprint(source.url)}';

/// Checks whether the page or the study was handled in an earlier run.
List<Finding> checkDuplicates(
  SourceRecord source, {
  required Set<String> seenUrlHashes,
  required Set<String> seenStudyKeys,
}) {
  final keys = source.isRegulator
      ? {clusterKey(source)}
      : {clusterKey(source), ...studyKeys(source.identifiers)};
  final repeated = keys.where(seenStudyKeys.contains).firstOrNull;
  return [
    if (seenUrlHashes.contains(urlFingerprint(source.url)))
      const Finding(
        RuleId.dedupeUrlSeen,
        'This page was handled in an earlier run.',
      ),
    if (repeated != null)
      Finding(
        RuleId.dedupeStudySeen,
        'This study was handled in an earlier run.',
        excerpt: repeated,
      ),
  ];
}

/// Records from one run that describe the same study.
@immutable
final class StudyCluster {
  /// Creates a cluster led by [primary].
  const StudyCluster({
    required this.primary,
    required this.others,
    required this.identifiers,
  });

  /// The record from the strongest authority.
  final SourceRecord primary;

  /// The other records, strongest authority first.
  final List<SourceRecord> others;

  /// Every identifier that any of the records had.
  final SourceIdentifiers identifiers;
}

/// Joins [records] that share a DOI, a trial number, or a PubMed number.
///
/// Clusters keep the order in which their first record arrived. Within a
/// cluster, `us_fda` leads, then journals, then agencies and societies, then
/// registries.
List<StudyCluster> clusterStudies(Iterable<SourceRecord> records) {
  final groups = <({Set<String> keys, List<SourceRecord> members})>[];
  for (final source in records) {
    final keys = {
      ...studyKeys(source.identifiers),
      'url:${urlFingerprint(source.url)}',
    };
    final joined = [
      for (final group in groups)
        if (group.keys.any(keys.contains)) group,
    ];
    groups.removeWhere(joined.contains);
    groups.add((
      keys: {for (final group in joined) ...group.keys, ...keys},
      members: [for (final group in joined) ...group.members, source],
    ));
  }

  final arrival = {
    for (final (index, source) in records.indexed) source: index,
  };
  int first(List<SourceRecord> members) =>
      members.map((source) => arrival[source]!).reduce(math.min);
  groups.sort((a, b) => first(a.members).compareTo(first(b.members)));
  return [for (final group in groups) _cluster(group.members, arrival)];
}

StudyCluster _cluster(
  List<SourceRecord> records,
  Map<SourceRecord, int> arrival,
) {
  final members = [...records]
    ..sort((a, b) {
      final byAuthority = a.authority.index.compareTo(b.authority.index);
      return byAuthority != 0
          ? byAuthority
          : arrival[a]!.compareTo(arrival[b]!);
    });
  String? first(String? Function(SourceIdentifiers ids) read) =>
      members.map((source) => read(source.identifiers)).nonNulls.firstOrNull;
  return StudyCluster(
    primary: members.first,
    others: List.unmodifiable(members.skip(1)),
    identifiers: SourceIdentifiers(
      doi: first((ids) => ids.doi),
      nct: first((ids) => ids.nct),
      pmid: first((ids) => ids.pmid),
    ),
  );
}
