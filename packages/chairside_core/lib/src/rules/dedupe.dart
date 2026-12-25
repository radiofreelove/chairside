import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';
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

final _doiPrefix = RegExp(r'^(?:https?://(?:dx\.)?doi\.org/|doi:\s*)');

/// The SHA-256 of the canonical form of [url], in lowercase hex.
String urlFingerprint(String url) =>
    sha256.convert(utf8.encode(canonicalUrl(url))).toString();

/// Every key that names the study in [identifiers].
Set<String> studyKeys(SourceIdentifiers identifiers) => {
  ..._paperKeys(identifiers),
  if (identifiers.nct case final nct?) trialKey(nct),
};

/// The key of the trial with the number [nct].
String trialKey(String nct) => 'nct:${nct.trim().toUpperCase()}';

Set<String> _paperKeys(SourceIdentifiers identifiers) => {
  if (identifiers.doi case final doi?) 'doi:${normalizeDoi(doi)}',
  if (identifiers.pmid case final pmid?) 'pmid:${pmid.trim()}',
};

/// A DOI in lowercase, without a link prefix.
String normalizeDoi(String doi) =>
    doi.trim().toLowerCase().replaceFirst(_doiPrefix, '');

/// The key that a study is stored under: its paper, or else its page.
///
/// A trial number is never the key, because one trial can make news more than
/// once. A regulator's decision is news of its own, so its page is the key.
String clusterKey(SourceRecord source) {
  final page = 'url:${urlFingerprint(source.url)}';
  if (source.isRegulator) return page;
  return _paperKeys(source.identifiers).firstOrNull ?? page;
}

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
/// Two papers about one trial stay apart, because one of them can be news when
/// the other is not. A record that only names the trial joins the first paper.
///
/// Clusters keep the order in which their first record arrived. Within a
/// cluster, `us_fda` leads, then journals, then agencies and societies, then
/// registries.
List<StudyCluster> clusterStudies(Iterable<SourceRecord> records) {
  final groups = <_Group>{};
  final byPage = <String, _Group>{};
  final byPaper = <String, _Group>{};
  final byTrial = <String, Set<_Group>>{};
  final paperlessByTrial = <String, Set<_Group>>{};
  final arrival = <SourceRecord, int>{};
  var nextUpdate = 0;

  void removeFromMultiMap(
    Map<String, Set<_Group>> index,
    String key,
    _Group group,
  ) {
    final bucket = index[key];
    if (bucket == null) return;
    bucket.remove(group);
    if (bucket.isEmpty) index.remove(key);
  }

  void removeGroup(_Group group) {
    groups.remove(group);
    for (final page in group.pages) {
      byPage.remove(page);
    }
    for (final paper in group.papers) {
      byPaper.remove(paper);
    }
    for (final trial in group.trials) {
      removeFromMultiMap(byTrial, trial, group);
      if (group.papers.isEmpty) {
        removeFromMultiMap(paperlessByTrial, trial, group);
      }
    }
  }

  void addGroup(_Group group) {
    groups.add(group);
    for (final page in group.pages) {
      byPage[page] = group;
    }
    for (final paper in group.papers) {
      byPaper[paper] = group;
    }
    for (final trial in group.trials) {
      (byTrial[trial] ??= <_Group>{}).add(group);
      if (group.papers.isEmpty) {
        (paperlessByTrial[trial] ??= <_Group>{}).add(group);
      }
    }
  }

  for (final (index, source) in records.indexed) {
    arrival[source] = index;
    final page = 'url:${urlFingerprint(source.url)}';
    final papers = _paperKeys(source.identifiers);
    final trial = switch (source.identifiers.nct) {
      final nct? => trialKey(nct),
      null => null,
    };

    final samePaper = <_Group>{
      ?byPage[page],
      for (final paper in papers) ?byPaper[paper],
    };
    final hasPapers =
        papers.isNotEmpty || samePaper.any((group) => group.papers.isNotEmpty);
    final allTrials = <String>{
      ?trial,
      for (final group in samePaper) ...group.trials,
    };

    final joined = {...samePaper};
    if (allTrials.isNotEmpty) {
      if (!hasPapers) {
        _Group? earliest;
        for (final key in allTrials) {
          final candidates = byTrial[key];
          if (candidates == null) continue;
          for (final group in candidates) {
            if (samePaper.contains(group)) continue;
            if (earliest == null || group.updatedAt < earliest.updatedAt) {
              earliest = group;
            }
          }
        }
        if (earliest != null) joined.add(earliest);
      } else {
        for (final key in allTrials) {
          final candidates = paperlessByTrial[key];
          if (candidates != null) joined.addAll(candidates);
        }
      }
    }

    for (final group in joined) {
      removeGroup(group);
    }
    addGroup(
      _Group(
        members: [for (final group in joined) ...group.members, source],
        pages: {for (final group in joined) ...group.pages, page},
        papers: {for (final group in joined) ...group.papers, ...papers},
        trials: {for (final group in joined) ...group.trials, ?trial},
        updatedAt: nextUpdate++,
      ),
    );
  }

  int first(List<SourceRecord> members) =>
      members.map((source) => arrival[source]!).reduce(math.min);
  final firstArrival = {
    for (final group in groups) group: first(group.members),
  };
  final ordered = groups.toList()
    ..sort((a, b) => firstArrival[a]!.compareTo(firstArrival[b]!));
  return [for (final group in ordered) _cluster(group.members, arrival)];
}

/// Records that are known to describe the same study.
final class _Group {
  const _Group({
    required this.members,
    required this.pages,
    required this.papers,
    required this.trials,
    required this.updatedAt,
  });

  final List<SourceRecord> members;
  final Set<String> pages;
  final Set<String> papers;
  final Set<String> trials;
  final int updatedAt;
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
