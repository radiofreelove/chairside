import 'package:chairside_core/chairside_core.dart';

import '../alerts/alert.dart';
import '../alerts/alert_desk.dart';
import '../integrity/integrity_checker.dart';
import '../storage/pipeline_stores.dart';
import '../storage/run_log.dart';
import '../storage/story_store.dart';
import 'edition_publisher.dart';

/// Checks the stories of the past year for retractions.
///
/// A confirmed retraction or withdrawal takes a story down at once. Any other
/// notice waits for a person, and an outage changes nothing.
final class RetractionSweep {
  /// Creates a sweep. [newPublisher] is asked for only once there is an
  /// edition, so the sweep also runs before the first one.
  RetractionSweep({
    required this._runId,
    required this._stores,
    required this._integrity,
    required this._newPublisher,
    required this._alerts,
    required this._log,
    required this._now,
  });

  final String _runId;
  final PipelineStores _stores;
  final IntegrityChecker _integrity;
  final Future<EditionPublisher> Function() _newPublisher;
  final AlertDesk _alerts;
  final StringSink _log;
  final DateTime Function() _now;

  /// How far the sweep looks back.
  static const days = 365;

  /// The public note on a story that the sweep takes down.
  static String noteFor(RetractionStatus status) =>
      status == RetractionStatus.withdrawn
      ? 'The study behind this story was withdrawn, so we took the story down.'
      : 'The journal retracted the study behind this story, so we took the '
            'story down.';

  /// Runs the sweep once. An error is written down and then thrown on.
  Future<void> run() =>
      _stores.runs.record(_runId, JobType.sweep, now: _now, work: _sweep);

  Future<Map<String, int>> _sweep() async {
    final since = CalendarDate.fromInstant(_now()).addDays(-days);
    final stories = await _stores.stories.publishedSince(since);
    final answers = await Future.wait([
      for (final it in stories)
        _integrity.signalsFor(it.story.primarySource.identifiers),
    ]);
    final counts = {'checked': stories.length};
    final flags = <StoryFlag>[];
    final retractions = <StoryRetraction>[];
    final alerts = <Alert>[];
    for (final (index, it) in stories.indexed) {
      final signals = answers[index];
      if (signals.contains(IntegritySignal.unreachable)) {
        counts['unchecked'] = (counts['unchecked'] ?? 0) + 1;
      }
      final open = signals.difference(it.dismissed);
      final status = retractionStatusFor(open);
      switch (status) {
        case RetractionStatus.clear:
          break;
        case RetractionStatus.flagged:
          final waiting = {
            ...it.notices,
            ...open.difference(const {IntegritySignal.unreachable}),
          };
          if (waiting.length > it.notices.length) {
            flags.add(StoryFlag(story: it, notices: waiting));
          }
          alerts.add(Alert.needsHumanReview(story: it.story, notices: waiting));
          counts['flagged'] = (counts['flagged'] ?? 0) + 1;
        case RetractionStatus.retracted || RetractionStatus.withdrawn:
          retractions.add(
            StoryRetraction(story: it, status: status, note: noteFor(status)),
          );
          alerts.add(Alert.retractionExecuted(story: it.story, status: status));
          counts['retracted'] = (counts['retracted'] ?? 0) + 1;
      }
    }
    if (flags.isNotEmpty || retractions.isNotEmpty) {
      await _stores.stories.recordSweep(
        flags: flags,
        retractions: retractions,
        now: _now(),
      );
    }
    for (final alert in alerts) {
      await _alerts.raise(alert);
    }
    if (await _refresh()) counts['refreshed'] = 1;
    _report(counts);
    return counts;
  }

  /// Brings the live edition up to date. This also delivers a retraction from
  /// an earlier run that could not publish.
  Future<bool> _refresh() async {
    if (await _stores.stories.latestEdition() == null) return false;
    final publisher = await _newPublisher();
    try {
      return await publisher.refresh();
    } on ReadBackException {
      await _alerts.raise(Alert.pipelineHealth(PipelineProblem.readBackFailed));
      rethrow;
    }
  }

  void _report(Map<String, int> counts) {
    int count(String what) => counts[what] ?? 0;
    _log.writeln(
      'Checked ${count('checked')} published stories. Took down '
      '${count('retracted')} and left ${count('flagged')} for a person.',
    );
    if (count('unchecked') > 0) {
      _log.writeln(
        '::warning::No registry answered about ${count('unchecked')} stories. '
        'They stay as they are.',
      );
    }
    if (count('refreshed') > 0) {
      _log.writeln('The live edition was brought up to date.');
    }
  }
}
