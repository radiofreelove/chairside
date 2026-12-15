import 'dart:convert';

import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

import 'support/fake_net.dart';

Map<String, Object?> _study() =>
    json.decode(fixture('ct_study_terminated.json')) as Map<String, Object?>;

void main() {
  test('reads a terminated study and quarantines it', () {
    final study = CtStudy.fromJson(_study())!;
    expect(study.nct, 'NCT01234567');
    expect(study.url, 'https://clinicaltrials.gov/study/NCT01234567');
    expect(study.status, 'TERMINATED');
    expect(study.quarantined, isTrue);
    expect(study.resultsFirstPosted.toString(), '2026-12-11');
  });

  test('writes registry metadata without adding anything', () {
    final study = CtStudy.fromJson(_study())!;
    expect(
      study.toRegistryMetadata(),
      [
        'nct: NCT01234567',
        'overall_status: TERMINATED',
        'why_stopped: Slow accrual',
        'phase: PHASE3',
        'enrollment: 594 actual',
        'primary_outcome: Overall survival (time frame: Up to 5 years)',
        'results_first_posted: 2026-12-11',
        'last_update_posted: 2026-12',
      ].join('\n'),
    );
  });

  test('writes public text from the record', () {
    final text = CtStudy.fromJson(_study())!.toPublicText();
    expect(text, startsWith('ClinicalTrials.gov record NCT01234567.'));
    expect(text, contains('Overall status: TERMINATED.'));
    expect(text, contains('Enrollment: 594 (actual).'));
    expect(text, contains('Conditions: Non-small Cell Lung Cancer.'));
    expect(text, isNot(contains('Posted results')));
  });

  test('does not guess a day for a month-only results date', () {
    final json = _study();
    final status =
        (json['protocolSection']! as Map<String, Object?>)['statusModule']!
            as Map<String, Object?>;
    status['resultsFirstPostDateStruct'] = {'date': '2026-12'};
    expect(CtStudy.fromJson(json)!.resultsFirstPosted, isNull);
  });

  test('refuses a record without a valid number or title', () {
    final json = _study();
    final identification =
        (json['protocolSection']!
                as Map<String, Object?>)['identificationModule']!
            as Map<String, Object?>;
    identification['nctId'] = 'NCT123';
    expect(CtStudy.fromJson(json), isNull);
    expect(CtStudy.fromJson(const {}), isNull);
  });

  test('only terminated, withdrawn and suspended trials are quarantined', () {
    expect(quarantinedTrialStatuses, {'TERMINATED', 'WITHDRAWN', 'SUSPENDED'});
  });
}
