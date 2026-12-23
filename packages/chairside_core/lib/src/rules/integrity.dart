import '../enums/wire_enums.dart';
import 'findings.dart';

/// A warning that Crossref or ClinicalTrials.gov attached to a study.
enum IntegritySignal {
  /// The paper was retracted.
  retraction('the paper was retracted'),

  /// The paper was withdrawn.
  withdrawal('the paper was withdrawn'),

  /// The journal published an expression of concern.
  expressionOfConcern('the journal published an expression of concern'),

  /// Part of the paper was retracted.
  partialRetraction('part of the paper was retracted'),

  /// The journal published a correction.
  correction('the journal published a correction'),

  /// The trial stopped early.
  trialTerminated('the trial is listed as terminated'),

  /// The trial was withdrawn before anyone joined.
  trialWithdrawn('the trial is listed as withdrawn'),

  /// The trial is on hold.
  trialSuspended('the trial is listed as suspended'),

  /// The registry has no such trial.
  trialNotFound('the registry has no trial with this number'),

  /// The service did not answer, so nothing could be checked.
  unreachable('the integrity service could not be reached');

  const IntegritySignal(this.description);

  /// The signal in plain words.
  final String description;
}

/// Checks that nothing stands against a study before it is published.
///
/// Every signal blocks automatic publication, including an outage, because an
/// unchecked study is treated like a doubtful one.
List<Finding> checkIntegrity(Set<IntegritySignal> signals) => [
  for (final signal in signals)
    Finding(
      RuleId.integrityRetractedOrTerminated,
      'Blocked because ${signal.description}.',
      excerpt: signal.name,
    ),
];

/// What the weekly sweep should do with a story that is already published.
///
/// Only a confirmed retraction or withdrawal removes a story by itself. Other
/// notices need a person, and an outage changes nothing.
RetractionStatus retractionStatusFor(Set<IntegritySignal> signals) {
  if (signals.contains(IntegritySignal.retraction)) {
    return RetractionStatus.retracted;
  }
  if (signals.contains(IntegritySignal.withdrawal)) {
    return RetractionStatus.withdrawn;
  }
  final notices = signals.difference(const {IntegritySignal.unreachable});
  return notices.isEmpty ? RetractionStatus.clear : RetractionStatus.flagged;
}
