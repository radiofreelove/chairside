import 'money.dart';

/// Why a Gemini call is being made. The guard treats them differently.
enum CallKind {
  /// Nightly triage, drafting and fact-check batches.
  scheduled,

  /// A redraft the editor asked for from the desk.
  editorRequest,

  /// The one-call check that the key, billing and model work.
  smokeTest,
}

/// The guard's answer for one proposed call.
final class SpendDecision {
  const SpendDecision._({required this.allowed, required this.reason});

  /// Whether the call may go ahead.
  final bool allowed;

  /// A plain-language explanation, safe to print in logs.
  final String reason;
}

/// Monthly spend limits enforced in code before any Gemini call.
///
/// The project sets three numbers:
///
/// * [pauseScheduledAtMicros]: scheduled batches stop once the month's
///   spend plus the call's estimate would pass this ($25 by default).
/// * [stopAllAtMicros]: nothing is called once spend plus estimate would
///   pass this ($30 by default).
/// * [monthlyCapMicros]: the Google-side project spend cap ($40 by
///   default). The guard never lets spend approach it; it is recorded
///   here so logs can show the remaining headroom.
final class SpendGuard {
  SpendGuard({
    int? pauseScheduledAtMicros,
    int? stopAllAtMicros,
    int? monthlyCapMicros,
  }) : pauseScheduledAtMicros = pauseScheduledAtMicros ?? dollarsToMicros(25),
       stopAllAtMicros = stopAllAtMicros ?? dollarsToMicros(30),
       monthlyCapMicros = monthlyCapMicros ?? dollarsToMicros(40) {
    if (this.pauseScheduledAtMicros < 0 ||
        this.pauseScheduledAtMicros > this.stopAllAtMicros ||
        this.stopAllAtMicros >= this.monthlyCapMicros) {
      throw ArgumentError(
        'Limits must satisfy 0 <= pause <= stop < cap; got '
        '${formatUsd(this.pauseScheduledAtMicros)}, '
        '${formatUsd(this.stopAllAtMicros)}, '
        '${formatUsd(this.monthlyCapMicros)}',
      );
    }
  }

  final int pauseScheduledAtMicros;
  final int stopAllAtMicros;
  final int monthlyCapMicros;

  /// Decides whether a call estimated at [estimatedMicros] may run when the
  /// month has already spent [monthToDateMicros].
  SpendDecision check({
    required int monthToDateMicros,
    required int estimatedMicros,
    required CallKind kind,
  }) {
    if (monthToDateMicros < 0 || estimatedMicros < 0) {
      throw ArgumentError('Spend and estimate must be non-negative');
    }
    final projected = monthToDateMicros + estimatedMicros;
    if (projected > stopAllAtMicros) {
      return SpendDecision._(
        allowed: false,
        reason:
            'Hard stop: ${formatUsd(projected)} would pass the '
            '${formatUsd(stopAllAtMicros)} monthly limit. No calls until the 1st.',
      );
    }
    if (kind == CallKind.scheduled && projected > pauseScheduledAtMicros) {
      return SpendDecision._(
        allowed: false,
        reason:
            'Scheduled work paused: ${formatUsd(projected)} would pass the '
            '${formatUsd(pauseScheduledAtMicros)} level. Editor requests still run.',
      );
    }
    return SpendDecision._(
      allowed: true,
      reason:
          'Allowed: ${formatUsd(projected)} projected this month, '
          '${formatUsd(monthlyCapMicros - projected)} below the Google-side cap.',
    );
  }
}
