import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

void _roundTrip<T extends WireValue>(
  List<T> values,
  T? Function(String) fromWire,
) {
  for (final value in values) {
    expect(fromWire(value.wire), value);
  }
  expect(fromWire(''), isNull);
  expect(fromWire('unknown'), isNull);
  expect(fromWire(values.first.wire.toUpperCase()), isNull);
}

List<String> _wires(List<WireValue> values) => [
  for (final value in values) value.wire,
];

void main() {
  // These lists are frozen in edition format version 1.
  test('cancer tags', () {
    expect(_wires(CancerTag.values), [
      'Breast',
      'Lung',
      'Colorectal & GI',
      'Blood & Marrow',
      'Prostate',
      'Gynecologic',
      'Melanoma',
      'Kidney & Bladder',
      'Brain & CNS',
      'Head & Neck',
      'Sarcoma',
      'Other & Multi-Cancer',
      'Supportive Care',
    ]);
    expect(CancerTag.supportiveCare.label, 'Supportive Care');
    _roundTrip(CancerTag.values, CancerTag.fromWire);
  });

  test('evidence stages', () {
    expect(_wires(EvidenceStage.values), [
      'regulatory_decision',
      'clinical_guideline',
      'phase3_trial',
      'phase2_trial',
      'systematic_review',
      'safety_notice',
    ]);
    _roundTrip(EvidenceStage.values, EvidenceStage.fromWire);
  });

  test('jurisdictions', () {
    expect(_wires(Jurisdiction.values), [
      'us',
      'eu',
      'uk',
      'canada',
      'international',
    ]);
    _roundTrip(Jurisdiction.values, Jurisdiction.fromWire);
  });

  test('approval pathways', () {
    expect(_wires(ApprovalPathway.values), ['regular', 'accelerated', 'none']);
    _roundTrip(ApprovalPathway.values, ApprovalPathway.fromWire);
  });

  test('editorial statuses', () {
    expect(_wires(EditorialStatus.values), [
      'needs_review',
      'held',
      'approved',
      'published',
      'rejected',
      'archived',
    ]);
    _roundTrip(EditorialStatus.values, EditorialStatus.fromWire);
  });

  test('retraction statuses', () {
    expect(_wires(RetractionStatus.values), [
      'clear',
      'flagged',
      'retracted',
      'withdrawn',
    ]);
    _roundTrip(RetractionStatus.values, RetractionStatus.fromWire);
  });

  test('source authorities, most authoritative first', () {
    expect(_wires(SourceAuthority.values), [
      'us_fda',
      'peer_reviewed_journal',
      'nci_society',
      'secondary',
    ]);
    expect([for (final a in SourceAuthority.values) a.rank], [0, 1, 2, 3]);
    _roundTrip(SourceAuthority.values, SourceAuthority.fromWire);
  });
}
