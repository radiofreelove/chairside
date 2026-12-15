/// The weekly retraction sweep: looks at every recently published story's
/// source again and flags any that was retracted, withdrawn, or whose trial
/// stopped, for the editor to confirm.
///
/// The sweep only raises a flag (public.flag_story). It never retracts or
/// unpublishes anything: the editor reads the reason in the Editor and
/// either retracts the story, which the next edition carries to readers,
/// or clears the flag. See docs/editor-desk.md and docs/operations.md.
library;

import 'desk/desk.dart';
import 'integrity/recheck.dart';

/// How far back the sweep looks by default.
const Duration defaultSweepWindow = Duration(days: 365);

/// A published story the sweep looks at again.
final class SweepStory {
  const SweepStory({
    required this.id,
    required this.headline,
    required this.publishedAt,
    this.doi,
    this.nct,
  });

  final String id;
  final String headline;
  final DateTime publishedAt;
  final String? doi;
  final String? nct;
}

/// The desk as the sweep uses it, signed in as `chairside_pipeline`.
abstract interface class SweepDesk {
  /// Starts a `sweep` row in `pipeline_runs` and returns its ID.
  Future<int> startSweepRun({String? githubRunId});

  /// Published or archived stories, with a clear retraction status,
  /// published at or after [since], oldest first.
  Future<List<SweepStory>> storiesToSweep(DateTime since);

  /// Flags a story. Returns false when it was already flagged or retracted.
  Future<bool> flagStory(String draftId, String reason);

  Future<void> finishRun(
    int runId, {
    required RunStatus status,
    required Map<String, Object?> counts,
    String? stopReason,
  });
}

/// What one sweep did.
final class SweepReport {
  const SweepReport({
    required this.runId,
    required this.checked,
    required this.flagged,
    required this.unavailable,
    required this.withoutIdentifiers,
  });

  final int runId;

  /// Stories whose source was looked at.
  final int checked;

  /// IDs of stories flagged by this sweep.
  final List<String> flagged;

  /// Stories at least one service could not be checked for.
  final int unavailable;

  /// Stories with no DOI or trial number, which have nothing to check.
  final int withoutIdentifiers;
}

final class RetractionSweep {
  RetractionSweep({
    required this.desk,
    required this.rechecker,
    DateTime Function()? now,
    this.window = defaultSweepWindow,
    this.githubRunId,
    void Function(String)? log,
  }) : _now = now ?? DateTime.now,
       _log = log ?? ((_) {});

  final SweepDesk desk;
  final SourceRechecker rechecker;
  final Duration window;
  final String? githubRunId;
  final DateTime Function() _now;
  final void Function(String) _log;

  Future<SweepReport> run() async {
    final runId = await desk.startSweepRun(githubRunId: githubRunId);
    var checked = 0;
    var unavailable = 0;
    var bare = 0;
    final flagged = <String>[];
    Map<String, Object?> counts() => {
      'checked': checked,
      'flagged': flagged.length,
      'unavailable': unavailable,
      'without_identifiers': bare,
    };
    try {
      final stories = await desk.storiesToSweep(
        _now().toUtc().subtract(window),
      );
      for (final story in stories) {
        if (story.doi == null && story.nct == null) {
          bare++;
          continue;
        }
        checked++;
        final result = await rechecker.check(doi: story.doi, nct: story.nct);
        if (result.unavailable.isNotEmpty) {
          unavailable++;
          _log(
            'Could not fully check ${story.id}: '
            '${result.unavailable.join('; ')}',
          );
        }
        if (!result.clear) {
          final reason = 'Weekly sweep: ${result.reasons.join('; ')}.';
          if (await desk.flagStory(story.id, reason)) {
            flagged.add(story.id);
            _log('Flagged ${story.id}: $reason');
          }
        }
      }
      await desk.finishRun(
        runId,
        status: RunStatus.succeeded,
        counts: counts(),
      );
    } on Object catch (error) {
      await desk.finishRun(
        runId,
        status: RunStatus.failed,
        counts: counts(),
        stopReason: 'The sweep stopped: $error',
      );
      rethrow;
    }
    _log(
      'Checked $checked stories; flagged ${flagged.length}; '
      '$unavailable not fully checked; $bare with nothing to check.',
    );
    return SweepReport(
      runId: runId,
      checked: checked,
      flagged: flagged,
      unavailable: unavailable,
      withoutIdentifiers: bare,
    );
  }
}
