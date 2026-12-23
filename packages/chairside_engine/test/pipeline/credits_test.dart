import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

import '../support/sources.dart';
import '../support/study_records.dart';

void main() {
  const trial = TrialRegistryRecord(nct: 'NCT05550001', status: 'COMPLETED');
  const trialCredit =
      'Trial details from ClinicalTrials.gov record NCT05550001, read on '
      '2027-01-15, summarized by Chairside.';

  String? creditOf(SourceRecord source) =>
      creditFor(source, sources: registry, readOn: day('2027-01-15'));

  test('a source that asks for no credit gets none', () {
    expect(creditOf(studyRecord()), isNull);
  });

  test('a source gets the credit that its terms ask for', () {
    expect(
      creditOf(studyRecord(sourceId: 'ema_news')),
      'Source: European Medicines Agency.',
    );
  });

  test('facts from the trial registry are credited as well', () {
    expect(creditOf(studyRecord().withRegistry(trial)), trialCredit);
    expect(
      creditOf(studyRecord(sourceId: 'ema_news').withRegistry(trial)),
      'Source: European Medicines Agency. $trialCredit',
    );
  });

  test('a study from the registry itself is credited once', () {
    final source = studyRecord(
      sourceId: 'clinicaltrials_phase3_results',
      identifiers: const SourceIdentifiers(nct: 'NCT05550001'),
    );
    expect(creditOf(source), trialCredit);
    expect(creditOf(source.withRegistry(trial)), trialCredit);
  });
}
