/// Step 2: filter, freshness, deduplication and the prefilter.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';

import '../desk_enums.dart';
import '../fetched_item.dart';
import '../net/safe_fetch.dart';
import '../text/html_text.dart';
import 'oncology_terms.dart';

/// Reasons the pipeline itself gives, in addition to the prefilter's.
abstract final class ScreenReason {
  static const notOncology = 'not_oncology';
  static const undated = 'undated';
  static const stale = 'stale';
  static const sameStudy = 'same_study';
  static const studySeenBefore = 'study_seen_before';
}

/// A fetched item with its place in the pipeline.
final class ScreenedCandidate {
  ScreenedCandidate(this.item, this.urlKey);

  final FetchedItem item;

  /// `url:<sha256>` of the normalized URL.
  final String urlKey;

  /// The study cluster's key, once deduplication has run.
  String? clusterKey;
  CandidateStatus status = CandidateStatus.awaitingTriage;

  /// Why the candidate was filtered out or quarantined.
  String? reason;

  /// What each integrity check found, stored with the candidate.
  final Map<String, Object?> integrity = {};

  bool get active => status == CandidateStatus.awaitingTriage;

  void drop(String why) {
    status = CandidateStatus.filteredOut;
    reason = why;
  }

  void quarantine(String why) {
    status = CandidateStatus.quarantined;
    reason = why;
  }
}

/// What screening did with a batch.
final class ScreenReport {
  ScreenReport(this.candidates);

  /// Every new item, active or not. Items the desk had already seen and
  /// repeats within the batch are not included.
  final List<ScreenedCandidate> candidates;
  int alreadyKnown = 0;
  int repeated = 0;
  int notHttps = 0;
  int pagesFetched = 0;
  int pageFailures = 0;

  Iterable<ScreenedCandidate> get active => candidates.where((c) => c.active);
}

/// Screens fetched items before anything costs money.
final class Screener {
  Screener({
    required this.fetcher,
    required this.today,
    this.maxPagesPerSource = 8,
  });

  final SafeFetcher fetcher;
  final CalendarDate today;

  /// The most item pages fetched from one source in one run.
  final int maxPagesPerSource;

  Future<ScreenReport> screen(
    List<FetchedItem> items, {
    Set<String> knownUrlKeys = const {},
    Set<String> knownClusterKeys = const {},
  }) async {
    final report = ScreenReport([]);
    final seen = {...knownUrlKeys};
    for (final item in items) {
      final key = canonicalUrlKey(item.url);
      if (key == null || !item.url.startsWith('https://')) {
        report.notHttps++;
      } else if (knownUrlKeys.contains(key)) {
        report.alreadyKnown++;
      } else if (!seen.add(key)) {
        report.repeated++;
      } else {
        report.candidates.add(ScreenedCandidate(item, key));
      }
    }

    for (final candidate in report.candidates) {
      final item = candidate.item;
      if (item.source.requireOncologyTerms &&
          !mentionsOncology('${item.title}\n${item.publicText}')) {
        candidate.drop(ScreenReason.notOncology);
        continue;
      }
      final published = item.publishedOn;
      if (published == null) {
        candidate.drop(ScreenReason.undated);
        continue;
      }
      final window = freshnessWindowDays(
        title: item.title,
        publisher: item.publisher ?? '',
      );
      if (!isFresh(publishedOn: published, today: today, windowDays: window)) {
        candidate.drop(ScreenReason.stale);
      }
    }

    await _fetchPages(report);

    for (final candidate in report.active) {
      final result = prefilter(candidate.item.asCandidate);
      if (!result.kept) candidate.drop(result.reason!.id);
    }

    _cluster(report, knownClusterKeys);
    return report;
  }

  Future<void> _fetchPages(ScreenReport report) async {
    final perSource = <String, int>{};
    for (final candidate in report.active) {
      final item = candidate.item;
      if (!item.source.fetchItemPages ||
          item.licenseTier == LicenseTier.abstractOnly) {
        continue;
      }
      final count = perSource.update(
        item.source.id,
        (n) => n + 1,
        ifAbsent: () => 1,
      );
      if (count > maxPagesPerSource) continue;
      try {
        final page = await fetcher.get(
          Uri.parse(item.url),
          accept: 'text/html',
        );
        if (page.contentType != 'text/html') {
          candidate.integrity['page'] = 'not_html';
          report.pageFailures++;
          continue;
        }
        final text = pageText(page.text);
        if (text.length > item.publicText.length) item.publicText = text;
        candidate.integrity['page'] = 'fetched';
        report.pagesFetched++;
      } on FetchException catch (error) {
        candidate.integrity['page'] = 'failed: ${error.message}';
        report.pageFailures++;
      }
    }
  }

  /// Re-clusters active candidates after integrity checks add or clear
  /// identifiers such as Europe PMC trial links or missing registry numbers.
  void recluster(ScreenReport report, Set<String> knownClusterKeys) =>
      _cluster(report, knownClusterKeys);

  void _cluster(ScreenReport report, Set<String> knownClusterKeys) {
    final active = report.active.toList();
    final bySourceItem = <SourceItem, ScreenedCandidate>{
      for (final candidate in active) candidate.item.asSourceItem: candidate,
    };
    final result = deduplicate(bySourceItem.keys.toList());
    for (final cluster in result.clusters) {
      final seen =
          knownClusterKeys.contains(cluster.key) ||
          cluster.items.any(
            (m) => m.identifiers.any(knownClusterKeys.contains),
          );
      for (final member in cluster.items) {
        final candidate = bySourceItem[member]!;
        candidate.clusterKey = cluster.key;
        if (!identical(member, cluster.primary)) {
          candidate.drop(ScreenReason.sameStudy);
        } else if (seen) {
          candidate.drop(ScreenReason.studySeenBefore);
        }
      }
    }
  }
}
