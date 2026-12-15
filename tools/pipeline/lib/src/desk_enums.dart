/// Enums that exist only in the desk and the pipeline. Their wire values
/// match the PostgreSQL enum types in supabase/migrations; a test checks
/// that they stay in step.
library;

/// What text from a source may be sent to a model (decision 0008).
enum LicenseTier {
  /// Government works and other public-domain text: the full public text.
  publicDomain('public_domain'),

  /// Text under a license that allows reuse, such as the UK Open Government
  /// Licence or EMA's reproduction notice: the full public text.
  openAccess('open_access'),

  /// Copyrighted articles: the title and abstract only.
  abstractOnly('abstract_only');

  const LicenseTier(this.wire);

  final String wire;

  static LicenseTier? fromWire(String wire) {
    for (final value in values) {
      if (value.wire == wire) return value;
    }
    return null;
  }
}

/// The four kinds of source.
enum SourceLane {
  regulators('regulators'),
  literature('literature'),
  trialRegistry('trial_registry'),
  institutes('institutes');

  const SourceLane(this.wire);

  final String wire;

  static SourceLane? fromWire(String wire) {
    for (final value in values) {
      if (value.wire == wire) return value;
    }
    return null;
  }
}

/// Where a candidate is in the pipeline.
enum CandidateStatus {
  /// Dropped by a code check before any model saw it.
  filteredOut('filtered_out'),

  /// Held back by an integrity check, for example a terminated trial.
  quarantined('quarantined'),
  awaitingTriage('awaiting_triage'),

  /// Triage decided it is not useful news for patients.
  notNews('not_news'),
  awaitingDraft('awaiting_draft'),
  drafted('drafted'),

  /// Failed three times; needs a person.
  failed('failed');

  const CandidateStatus(this.wire);

  final String wire;

  static CandidateStatus? fromWire(String wire) {
    for (final value in values) {
      if (value.wire == wire) return value;
    }
    return null;
  }
}
