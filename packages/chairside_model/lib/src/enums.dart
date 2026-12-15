/// The fixed vocabularies of the edition format and the desk.
///
/// Wire values are frozen as part of edition format version 1. Changing or
/// removing one is an incompatible change that needs a new edition path.
library;

/// A value with a fixed spelling on the wire.
abstract interface class WireValue {
  /// The exact string used in JSON.
  String get wire;
}

T? _fromWire<T extends WireValue>(List<T> values, String wire) {
  for (final value in values) {
    if (value.wire == wire) return value;
  }
  return null;
}

/// The 13 cancer tags, in the order the Diagnosis filter shows them.
///
/// The wire value is the label readers see.
enum CancerTag implements WireValue {
  breast('Breast'),
  lung('Lung'),
  colorectalAndGi('Colorectal & GI'),
  bloodAndMarrow('Blood & Marrow'),
  prostate('Prostate'),
  gynecologic('Gynecologic'),
  melanoma('Melanoma'),
  kidneyAndBladder('Kidney & Bladder'),
  brainAndCns('Brain & CNS'),
  headAndNeck('Head & Neck'),
  sarcoma('Sarcoma'),
  otherAndMultiCancer('Other & Multi-Cancer'),
  supportiveCare('Supportive Care');

  const CancerTag(this.wire);

  @override
  final String wire;

  /// The label shown to readers.
  String get label => wire;

  /// The tag with this wire value, or null.
  static CancerTag? fromWire(String wire) => _fromWire(values, wire);
}

/// How strong the evidence behind a story is.
enum EvidenceStage implements WireValue {
  regulatoryDecision('regulatory_decision'),
  clinicalGuideline('clinical_guideline'),
  phase3Trial('phase3_trial'),
  phase2Trial('phase2_trial'),
  systematicReview('systematic_review'),
  safetyNotice('safety_notice');

  const EvidenceStage(this.wire);

  @override
  final String wire;

  static EvidenceStage? fromWire(String wire) => _fromWire(values, wire);
}

/// Where a regulatory decision or guideline applies.
enum Jurisdiction implements WireValue {
  us('us'),
  eu('eu'),
  uk('uk'),
  canada('canada'),
  international('international');

  const Jurisdiction(this.wire);

  @override
  final String wire;

  static Jurisdiction? fromWire(String wire) => _fromWire(values, wire);
}

/// The regulatory approval route, when there is one.
enum ApprovalPathway implements WireValue {
  regular('regular'),
  accelerated('accelerated'),
  none('none');

  const ApprovalPathway(this.wire);

  @override
  final String wire;

  static ApprovalPathway? fromWire(String wire) => _fromWire(values, wire);
}

/// Where a draft is in the desk. Desk only; never in the edition.
enum EditorialStatus implements WireValue {
  needsReview('needs_review'),
  held('held'),
  approved('approved'),
  published('published'),
  rejected('rejected'),
  archived('archived');

  const EditorialStatus(this.wire);

  @override
  final String wire;

  static EditorialStatus? fromWire(String wire) => _fromWire(values, wire);
}

/// Whether a published story's source has been retracted or withdrawn.
enum RetractionStatus implements WireValue {
  clear('clear'),
  flagged('flagged'),
  retracted('retracted'),
  withdrawn('withdrawn');

  const RetractionStatus(this.wire);

  @override
  final String wire;

  static RetractionStatus? fromWire(String wire) => _fromWire(values, wire);
}

/// How authoritative a source is. Desk only.
///
/// When several candidates report the same study, the most authoritative
/// becomes the primary source. Lower [rank] wins.
enum SourceAuthority implements WireValue {
  usFda('us_fda', 0),
  peerReviewedJournal('peer_reviewed_journal', 1),
  nciSociety('nci_society', 2),
  secondary('secondary', 3);

  const SourceAuthority(this.wire, this.rank);

  @override
  final String wire;

  /// Position in the authority order: 0 is the most authoritative.
  final int rank;

  static SourceAuthority? fromWire(String wire) => _fromWire(values, wire);
}
