import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../http/safe_http.dart';
import '../sources/source_reader.dart';
import '../sources/source_visit.dart';
import '../storage/run_log.dart';
import '../storage/study.dart';
import '../storage/study_store.dart';
import 'decision.dart';

/// What one round of reading brought.
@immutable
final class IntakeReport {
  /// Creates a report.
  const IntakeReport({
    required this.counts,
    required this.sourceCount,
    required this.troubledSources,
  });

  /// How many items were listed, dropped, and kept.
  final Map<String, int> counts;

  /// How many sources were asked.
  final int sourceCount;

  /// Sources that could not be read in full, by id, with the number of times
  /// in a row.
  final Map<String, int> troubledSources;

  /// Whether not a single source answered.
  bool get isBlind =>
      counts['listed'] == 0 &&
      sourceCount > 0 &&
      troubledSources.length == sourceCount;
}

/// Gate 1: reads the public sources and keeps what could be news.
final class Intake {
  /// Creates an intake.
  Intake({
    required this._registry,
    required this._library,
    required this._studies,
    required this._runs,
    required this._now,
  });

  final SourceRegistry _registry;
  final SourceLibrary _library;
  final StudyStore _studies;
  final RunLog _runs;
  final DateTime Function() _now;

  /// How many item pages may fail in a row before a source is left alone.
  static const _maxFailuresInARow = 2;

  /// Reads every source once and saves the new studies as pending.
  ///
  /// Sources on different hosts are read at the same time. A source that is
  /// down is noted and never stops the others.
  Future<IntakeReport> run() async {
    final today = CalendarDate.fromInstant(_now());
    final enabled = _registry.sources.where((source) => source.enabled);
    final byHost = groupBy(enabled, (source) => source.endpoint.host);
    final listedByHost = await Future.wait([
      for (final sources in byHost.values) _listInTurn(sources, today: today),
    ]);
    final seenBefore = await _studies.seenPages([
      for (final hostVisits in listedByHost)
        for (final visit in hostVisits)
          for (final item in visit.items) item.record.url,
    ]);
    await Future.wait([
      for (final hostVisits in listedByHost)
        _openInTurn(hostVisits, seenBefore: seenBefore, today: today),
    ]);
    final visits = [for (final hostVisits in listedByHost) ...hostVisits];
    final failures = await _runs.recordSources([
      for (final visit in visits)
        SourceHealthUpdate(
          sourceId: visit.source.id,
          items: visit.listed,
          problem: visit.problem,
        ),
    ], now: _now());

    final studies = [
      for (final cluster in clusterStudies([
        for (final visit in visits) ...visit.records,
      ]))
        (cluster: cluster, study: Study.of(cluster, fetchedAt: _now())),
    ];
    final known = await _studies.knownStudyKeys({
      for (final (cluster: _, :study) in studies) ...{
        study.clusterKey,
        ...studyKeys(study.source.identifiers),
      },
    }, now: _now());
    bool isKnown(Study study) => checkDuplicates(
      study.source,
      seenUrlHashes: const {},
      seenStudyKeys: known,
    ).isNotEmpty;

    final fresh = [
      for (final it in studies)
        if (!isKnown(it.study)) it,
    ];
    final primaries = {for (final it in fresh) it.cluster.primary};
    final seen = [
      for (final visit in visits) ...[
        ...visit.dropped,
        for (final record in visit.records)
          SeenPage(
            sourceId: record.sourceId,
            url: record.url,
            status: primaries.contains(record)
                ? SeenStatus.accepted
                : SeenStatus.duplicateStudy,
          ),
      ],
    ];
    if (seen.isNotEmpty) {
      await _studies.saveIntake(
        studies: [for (final it in fresh) it.study],
        seen: seen,
        now: _now(),
      );
    }
    final unreadable = seen
        .where((page) => page.status == SeenStatus.unreadable)
        .length;
    return IntakeReport(
      counts: {
        'listed': visits.map((visit) => visit.listed).sum,
        'new_studies': fresh.length,
        'dropped': seen.length - fresh.length - unreadable,
        if (unreadable > 0) 'unreadable': unreadable,
      },
      sourceCount: visits.length,
      troubledSources: {
        for (final visit in visits)
          if (visit.problem != null)
            visit.source.id: failures[visit.source.id]!,
      },
    );
  }

  Future<List<_Visit>> _listInTurn(
    List<SourceConfig> sources, {
    required CalendarDate today,
  }) async => [
    for (final source in sources) await _listSource(source, today: today),
  ];

  Future<_Visit> _listSource(
    SourceConfig source, {
    required CalendarDate today,
  }) async {
    final visit = _Visit(source);
    try {
      final items = await _library.list(source, today: today);
      visit
        ..listed = items.length
        ..items = items;
    } on SourceFormatException catch (error) {
      visit.problem = error.message;
    } on PageFetchException catch (error) {
      visit.problem = error.message;
    }
    return visit;
  }

  Future<void> _openInTurn(
    List<_Visit> visits, {
    required Map<String, SeenStatus> seenBefore,
    required CalendarDate today,
  }) async {
    for (final visit in visits) {
      if (visit.problem != null || visit.items.isEmpty) continue;
      try {
        await _open(visit, seenBefore: seenBefore, today: today);
      } on SourceFormatException catch (error) {
        visit.problem = error.message;
      } on PageFetchException catch (error) {
        visit.problem = error.message;
      }
    }
  }

  Future<void> _open(
    _Visit visit, {
    required Map<String, SeenStatus> seenBefore,
    required CalendarDate today,
  }) async {
    SeenStatus? before(ListedItem item) =>
        seenBefore[urlFingerprint(item.record.url)];
    var failures = 0;
    for (final item in [
      ...visit.items.where((item) => before(item) == null),
      // Last, so that a page that is broken for good never hides the others.
      ...visit.items.where((item) => before(item) == SeenStatus.unreadable),
    ]) {
      final old = checkFreshness(item.record, today: today);
      if (old.isNotEmpty) {
        visit.drop(item.record, SeenStatus.droppedStale, _rulesIn(old));
        continue;
      }
      try {
        final record = await _library.open(visit.source, item);
        failures = 0;
        _sort(visit, item, record, today);
      } on Exception catch (error) {
        if (error is! SourceFormatException && error is! PageFetchException) {
          rethrow;
        }
        visit.drop(item.record, SeenStatus.unreadable);
        if (++failures == _maxFailuresInARow) rethrow;
      }
    }
  }

  void _sort(
    _Visit visit,
    ListedItem item,
    SourceRecord? record,
    CalendarDate today,
  ) {
    void drop(
      String reason, [
      SeenStatus status = SeenStatus.droppedPrefilter,
    ]) => visit.drop(item.record, status, reason);

    if (record == null) return drop('no_readable_page');
    if (visit.source.requireOncologyTerms && !_isAboutCancer(item, record)) {
      return drop('not_about_cancer');
    }
    final blocked = checkPrefilter(record);
    if (blocked.isNotEmpty) return drop(_rulesIn(blocked));
    final old = checkFreshness(record, today: today);
    if (old.isNotEmpty) return drop(_rulesIn(old), SeenStatus.droppedStale);
    visit.records.add(record);
  }

  /// Whether an item from a source with general news is about cancer.
  ///
  /// A long page can mention cancer in passing, so one mention there is not
  /// enough. One in the title or the summary is.
  bool _isAboutCancer(ListedItem item, SourceRecord record) {
    final terms = _registry.oncologyTerms;
    return terms.hasMatch('${item.record.title}\n${item.record.text}') ||
        terms.allMatches(record.text).length >= 2;
  }

  static String _rulesIn(List<Finding> findings) =>
      namesOf({for (final finding in findings) finding.rule});
}

/// What one visit to a source brought.
final class _Visit {
  _Visit(this.source);

  final SourceConfig source;
  final List<SourceRecord> records = [];
  final List<SeenPage> dropped = [];
  List<ListedItem> items = const [];
  int listed = 0;
  String? problem;

  void drop(SourceRecord record, SeenStatus status, [String? reason]) =>
      dropped.add(
        SeenPage(
          sourceId: record.sourceId,
          url: record.url,
          status: status,
          reason: reason,
        ),
      );
}
