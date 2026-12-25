import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/chairside_core.dart' as core show clusterKey;
import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../integrity/integrity_checker.dart';

/// What became of a page that a source listed.
enum SeenStatus {
  /// A filter turned the page away.
  droppedPrefilter('dropped_prefilter'),

  /// The page was too old, or dated in the future.
  droppedStale('dropped_stale'),

  /// The page became a study.
  accepted('accepted'),

  /// Another page describes the same study.
  duplicateStudy('duplicate_study'),

  /// The page could not be read. It is tried again after all the others.
  unreadable('unreadable');

  const SeenStatus(this.wire);

  /// The name in the database.
  final String wire;

  /// The status named [wire], or null when there is none.
  static SeenStatus? tryParse(String wire) =>
      values.firstWhereOrNull((status) => status.wire == wire);
}

/// Where a study stands in the pipeline.
enum StudyStatus {
  /// It waits for the next gate.
  pending('pending'),

  /// It has no news for patients.
  notNews('not_news'),

  /// A rule or the score turned it down.
  rejected('rejected'),

  /// Something stands against it, or an auditor did not agree.
  quarantined('quarantined'),

  /// Its story passed every gate and waits for an edition.
  approved('approved'),

  /// Its story is in an edition.
  published('published');

  const StudyStatus(this.wire);

  /// The name in the database.
  final String wire;
}

/// What the integrity services said about a study.
enum IntegrityStatus {
  /// Nothing stands against it.
  clear,

  /// The paper was retracted or withdrawn.
  retracted,

  /// The trial ended early, never started, is on hold, or does not exist.
  terminated,

  /// The journal published a correction or a concern.
  quarantined,

  /// Nobody has been able to check it yet.
  unavailable;

  /// Sorts [signals] into one status, worst first.
  factory IntegrityStatus.of(Set<IntegritySignal> signals) {
    bool any(Set<IntegritySignal> of) => signals.any(of.contains);
    if (any(const {IntegritySignal.retraction, IntegritySignal.withdrawal})) {
      return retracted;
    }
    if (any(const {
      IntegritySignal.trialTerminated,
      IntegritySignal.trialWithdrawn,
      IntegritySignal.trialSuspended,
      IntegritySignal.trialNotFound,
    })) {
      return terminated;
    }
    if (any(const {
      IntegritySignal.correction,
      IntegritySignal.expressionOfConcern,
      IntegritySignal.partialRetraction,
    })) {
      return quarantined;
    }
    return signals.isEmpty ? clear : unavailable;
  }
}

/// A page that a source listed, and what became of it.
@immutable
final class SeenPage {
  /// Creates an entry.
  const SeenPage({
    required this.sourceId,
    required this.url,
    required this.status,
    this.reason,
  });

  /// The source that listed the page.
  final String sourceId;

  /// The address of the page.
  final String url;

  /// What became of it.
  final SeenStatus status;

  /// The rules that turned it away.
  final String? reason;
}

/// One study in private pipeline state.
@immutable
final class Study {
  /// Creates a study.
  const Study({
    required this.clusterKey,
    required this.source,
    required this.fetchedAt,
    this.tries = 0,
  });

  /// Makes one study of the records that describe it.
  ///
  /// The strongest record gives the text. The identifiers come from all.
  factory Study.of(StudyCluster cluster, {required DateTime fetchedAt}) {
    final primary = cluster.primary;
    final source = primary.withPage(
      text: primary.text,
      identifiers: cluster.identifiers,
    );
    return Study(
      clusterKey: core.clusterKey(source),
      source: source,
      fetchedAt: fetchedAt,
    );
  }

  /// The key that the study is stored under. It never changes.
  final String clusterKey;

  /// The record that a story would be written from.
  final SourceRecord source;

  /// When the record was read.
  final DateTime fetchedAt;

  /// On how many days a model gave no usable answer about it.
  final int tries;

  /// Returns a copy with [text] as the source text.
  Study withText(String text) => Study(
    clusterKey: clusterKey,
    source: source.withPage(text: text),
    fetchedAt: fetchedAt,
    tries: tries,
  );

  /// Returns a copy with the trial that the integrity [report] found.
  Study withCheck(IntegrityReport report) => Study(
    clusterKey: clusterKey,
    source: source
        .withPage(text: source.text, identifiers: report.identifiers)
        .withRegistry(report.registry),
    fetchedAt: fetchedAt,
    tries: tries,
  );
}
