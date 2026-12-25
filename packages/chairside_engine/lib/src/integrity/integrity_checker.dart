import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

import '../http/safe_http.dart';
import '../pipeline/worker_queue.dart';
import 'crossref.dart';
import 'trial_registry.dart';

/// What the public registries say about one record.
@immutable
final class IntegrityReport {
  /// Creates a report.
  const IntegrityReport({
    required this.signals,
    required this.identifiers,
    required this.registry,
  });

  /// Everything that stands against the study.
  final Set<IntegritySignal> signals;

  /// The record's identifiers, with its trial when one was found.
  final SourceIdentifiers identifiers;

  /// The registry entry of the trial, when there is one.
  final TrialRegistryRecord? registry;
}

/// Gate 2: checks a study with Crossref and ClinicalTrials.gov.
final class IntegrityChecker {
  /// Creates a checker that reads through [_pages].
  IntegrityChecker(this._pages);

  final PageFetcher _pages;

  /// Checks the study that [source] describes and reads its registry entry.
  ///
  /// A paper that does not name its trial gets the one that Europe PMC links
  /// to it, if the two are about the same subject.
  Future<IntegrityReport> check(SourceRecord source) async {
    final ids = source.identifiers;
    final (paper, trial) = await (_paperSignals(ids), _trialOf(source)).wait;
    return IntegrityReport(
      signals: {...paper, ...trial.signals},
      identifiers: SourceIdentifiers(
        doi: ids.doi,
        nct: ids.nct ?? trial.record?.nct,
        pmid: ids.pmid,
      ),
      registry: trial.record,
    );
  }

  /// Checks every study in [sources] using deduplicated, batched Crossref and
  /// ClinicalTrials.gov requests, preserving the order of [sources].
  ///
  /// Papers that lack an explicit trial identifier still query Europe PMC
  /// `linkedTrial` and verify `isSameSubject` before attaching a trial.
  Future<List<IntegrityReport>> checkAll(List<SourceRecord> sources) async {
    if (sources.isEmpty) return const [];
    final crossrefFuture = crossrefSignalsBatch(_pages, [
      for (final source in sources) ?source.identifiers.doi,
    ]);
    final linkedByPmid = await _linkedTrials(sources);
    final ncts = <String>[
      for (final source in sources)
        if (source.registry == null)
          if (source.identifiers.nct case final nct?)
            nct
          else if (source.identifiers.pmid case final pmid?)
            ?linkedByPmid[pmid.trim()],
    ];
    final (crossrefByDoi, trialsByNct) = await (
      crossrefFuture,
      readTrialsBatch(_pages, ncts),
    ).wait;
    return [
      for (final source in sources)
        _reportFor(
          source,
          crossrefByDoi: crossrefByDoi,
          trialsByNct: trialsByNct,
          linkedByPmid: linkedByPmid,
        ),
    ];
  }

  /// Checks a study again when only its [identifiers] are left.
  Future<Set<IntegritySignal>> signalsFor(SourceIdentifiers identifiers) async {
    final nct = identifiers.nct;
    final (paper, trial) = await (
      _paperSignals(identifiers),
      nct == null ? Future.value(_noTrial) : readTrial(_pages, nct),
    ).wait;
    return {...paper, ...trial.signals};
  }

  /// Checks every identifier set in [items] using deduplicated, batched
  /// Crossref and ClinicalTrials.gov requests, preserving the order of [items].
  Future<List<Set<IntegritySignal>>> signalsForAll(
    List<SourceIdentifiers> items,
  ) async {
    if (items.isEmpty) return const [];
    final (crossrefByDoi, trialsByNct) = await (
      crossrefSignalsBatch(_pages, [for (final ids in items) ?ids.doi]),
      readTrialsBatch(_pages, [for (final ids in items) ?ids.nct]),
    ).wait;
    return [
      for (final ids in items)
        {
          ..._paperSignalsFrom(ids, crossrefByDoi),
          ..._trialSignalsFrom(ids, trialsByNct),
        },
    ];
  }

  static const TrialAnswer _noTrial = (record: null, signals: {});
  static const TrialAnswer _unreachableTrial = (
    record: null,
    signals: {IntegritySignal.unreachable},
  );

  Future<Map<String, String?>> _linkedTrials(List<SourceRecord> sources) async {
    final pmids = <String>{
      for (final source in sources)
        if (source.registry == null && source.identifiers.nct == null)
          if (source.identifiers.pmid?.trim() case final pmid?
              when pmid.isNotEmpty)
            pmid,
    };
    if (pmids.isEmpty) return const {};
    final pmidList = pmids.toList();
    final linked = await runBounded(
      pmidList,
      (pmid) => linkedTrial(_pages, pmid),
      limit: studiesAtOnce,
    );
    return {for (final (index, pmid) in pmidList.indexed) pmid: linked[index]};
  }

  IntegrityReport _reportFor(
    SourceRecord source, {
    required Map<String, Set<IntegritySignal>> crossrefByDoi,
    required Map<String, TrialAnswer> trialsByNct,
    required Map<String, String?> linkedByPmid,
  }) {
    final ids = source.identifiers;
    final paper = _paperSignalsFrom(ids, crossrefByDoi);
    final trial = _trialFrom(
      source,
      trialsByNct: trialsByNct,
      linkedByPmid: linkedByPmid,
    );
    return IntegrityReport(
      signals: {...paper, ...trial.signals},
      identifiers: SourceIdentifiers(
        doi: ids.doi,
        nct: ids.nct ?? trial.record?.nct,
        pmid: ids.pmid,
      ),
      registry: trial.record,
    );
  }

  Set<IntegritySignal> _paperSignalsFrom(
    SourceIdentifiers ids,
    Map<String, Set<IntegritySignal>> crossrefByDoi,
  ) => switch (ids.doi) {
    final doi? =>
      crossrefByDoi[normalizeDoi(doi)] ?? const {IntegritySignal.unreachable},
    null => const {},
  };

  Set<IntegritySignal> _trialSignalsFrom(
    SourceIdentifiers ids,
    Map<String, TrialAnswer> trialsByNct,
  ) => switch (ids.nct) {
    final nct? => (trialsByNct[normalizeNct(nct)] ?? _unreachableTrial).signals,
    null => const {},
  };

  TrialAnswer _trialFrom(
    SourceRecord source, {
    required Map<String, TrialAnswer> trialsByNct,
    required Map<String, String?> linkedByPmid,
  }) {
    if (source.registry case final registry?) {
      return (record: registry, signals: trialSignals(registry));
    }
    if (source.identifiers.nct case final nct?) {
      return trialsByNct[normalizeNct(nct)] ?? _unreachableTrial;
    }
    final pmid = source.identifiers.pmid?.trim();
    if (pmid == null || pmid.isEmpty) return _noTrial;
    final linked = linkedByPmid[pmid];
    if (linked == null) return _noTrial;
    final candidate = trialsByNct[normalizeNct(linked)] ?? _unreachableTrial;
    final record = candidate.record;
    return record != null && isSameSubject(record, source)
        ? candidate
        : _noTrial;
  }

  Future<Set<IntegritySignal>> _paperSignals(SourceIdentifiers ids) async =>
      switch (ids.doi) {
        final doi? => crossrefSignals(_pages, doi),
        null => const {},
      };

  Future<TrialAnswer> _trialOf(SourceRecord source) async {
    if (source.registry case final registry?) {
      return (record: registry, signals: trialSignals(registry));
    }
    if (source.identifiers.nct case final nct?) return readTrial(_pages, nct);
    final pmid = source.identifiers.pmid;
    if (pmid == null) return _noTrial;
    final linked = await linkedTrial(_pages, pmid);
    if (linked == null) return _noTrial;
    final trial = await readTrial(_pages, linked);
    final record = trial.record;
    return record != null && isSameSubject(record, source) ? trial : _noTrial;
  }
}
