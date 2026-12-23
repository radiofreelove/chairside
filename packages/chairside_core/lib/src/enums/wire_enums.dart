/// The cancer topics a story can carry, in their fixed display order.
enum CancerTag {
  /// Breast cancer.
  breast('Breast'),

  /// Lung cancer.
  lung('Lung'),

  /// Colorectal and other gastrointestinal cancers.
  colorectalGi('Colorectal & GI'),

  /// Leukemia, lymphoma, myeloma, and transplant.
  bloodMarrow('Blood & Marrow'),

  /// Prostate cancer.
  prostate('Prostate'),

  /// Ovarian, uterine, cervical, and related cancers.
  gynecologic('Gynecologic'),

  /// Melanoma and other skin cancers.
  melanoma('Melanoma'),

  /// Kidney, bladder, and urinary tract cancers.
  kidneyBladder('Kidney & Bladder'),

  /// Brain and central nervous system tumors.
  brainCns('Brain & CNS'),

  /// Head and neck cancers, including thyroid.
  headNeck('Head & Neck'),

  /// Sarcoma of bone and soft tissue.
  sarcoma('Sarcoma'),

  /// A less common cancer, or a finding that spans several.
  otherMultiCancer('Other & Multi-Cancer'),

  /// Symptoms, side effects, comfort, and daily life.
  supportiveCare('Supportive Care');

  const CancerTag(this.wire);

  /// The frozen value used in editions and shown to readers.
  final String wire;

  /// Finds the tag for [wire], or null when there is none.
  static CancerTag? tryParse(String wire) =>
      _byWire(values, (tag) => tag.wire, wire);
}

/// The kind of evidence behind a story.
enum EvidenceStage {
  /// A medicines regulator made a decision.
  regulatoryDecision('regulatory_decision'),

  /// A professional body published practice recommendations.
  clinicalGuideline('clinical_guideline'),

  /// A large randomized trial.
  phase3Trial('phase3_trial'),

  /// A smaller or earlier study.
  phase2Trial('phase2_trial'),

  /// A systematic review or meta-analysis.
  systematicReview('systematic_review'),

  /// A regulator published a safety warning.
  safetyNotice('safety_notice');

  const EvidenceStage(this.wire);

  /// The frozen value used in editions.
  final String wire;

  /// Finds the stage for [wire], or null when there is none.
  static EvidenceStage? tryParse(String wire) =>
      _byWire(values, (stage) => stage.wire, wire);
}

/// Where a decision or finding applies.
enum Jurisdiction {
  /// The United States.
  us('us'),

  /// The European Union.
  eu('eu'),

  /// The United Kingdom.
  uk('uk'),

  /// Canada.
  canada('canada'),

  /// Research that is not tied to one regulator.
  international('international');

  const Jurisdiction(this.wire);

  /// The frozen value used in editions.
  final String wire;

  /// Finds the jurisdiction for [wire], or null when there is none.
  static Jurisdiction? tryParse(String wire) =>
      _byWire(values, (place) => place.wire, wire);
}

/// The approval route a regulator stated.
enum ApprovalPathway {
  /// A regular, also called traditional or full, approval.
  regular('regular'),

  /// An accelerated or conditional approval that needs more proof.
  accelerated('accelerated'),

  /// Not an approval, or the route was not stated.
  none('none');

  const ApprovalPathway(this.wire);

  /// The frozen value used in editions.
  final String wire;

  /// Finds the pathway for [wire], or null when there is none.
  static ApprovalPathway? tryParse(String wire) =>
      _byWire(values, (pathway) => pathway.wire, wire);
}

/// Who published a source record, from the strongest authority to the weakest.
///
/// When two records describe the same study, the pipeline keeps the one whose
/// authority comes first here.
enum SourceAuthority {
  /// The US Food and Drug Administration.
  usFda('us_fda'),

  /// A peer-reviewed journal.
  peerReviewedJournal('peer_reviewed_journal'),

  /// The National Cancer Institute, another regulator, or a medical society.
  nciSociety('nci_society'),

  /// A registry or another secondary record.
  secondary('secondary');

  const SourceAuthority(this.wire);

  /// The value used in configuration and private pipeline state.
  final String wire;

  /// Whether this authority takes precedence over [other].
  bool outranks(SourceAuthority other) => index < other.index;

  /// Finds the authority for [wire], or null when there is none.
  static SourceAuthority? tryParse(String wire) =>
      _byWire(values, (authority) => authority.wire, wire);
}

/// The private retraction state of a published story.
enum RetractionStatus {
  /// No notice is known.
  clear('clear'),

  /// A notice needs a person to read it.
  flagged('flagged'),

  /// The source was retracted.
  retracted('retracted'),

  /// The source was withdrawn.
  withdrawn('withdrawn');

  const RetractionStatus(this.wire);

  /// The value used in private pipeline state.
  final String wire;

  /// Finds the status for [wire], or null when there is none.
  static RetractionStatus? tryParse(String wire) =>
      _byWire(values, (status) => status.wire, wire);
}

T? _byWire<T>(List<T> values, String Function(T) wireOf, String wire) {
  for (final value in values) {
    if (wireOf(value) == wire) return value;
  }
  return null;
}
