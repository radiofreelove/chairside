import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

import '../http/safe_http.dart';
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

  /// Checks a study again when only its [identifiers] are left.
  Future<Set<IntegritySignal>> signalsFor(SourceIdentifiers identifiers) async {
    final nct = identifiers.nct;
    final (paper, trial) = await (
      _paperSignals(identifiers),
      nct == null ? Future.value(_noTrial) : readTrial(_pages, nct),
    ).wait;
    return {...paper, ...trial.signals};
  }

  static const TrialAnswer _noTrial = (record: null, signals: {});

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
