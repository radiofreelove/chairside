import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';

import '../logging/public_exception.dart';
import '../storage/pipeline_stores.dart';
import '../storage/run_log.dart';
import 'edition_publisher.dart';

/// What the owner can decide about a published story.
enum OverrideAction {
  /// Take the story down everywhere.
  retract('retract'),

  /// Put a public note on the story.
  correct('correct'),

  /// Let the story stand after reading a notice about its study.
  dismissFlag('dismiss-flag');

  const OverrideAction(this.wire);

  /// The name on the command line.
  final String wire;

  /// The action named [wire], or null when there is none.
  static OverrideAction? tryParse(String wire) =>
      values.firstWhereOrNull((action) => action.wire == wire);
}

/// A decision that cannot be carried out as it was asked for.
final class OverrideException implements PublicException {
  /// Creates an exception with a [message] that says what to change.
  const OverrideException(this.message);

  /// What is wrong with the decision.
  final String message;

  @override
  String toString() => message;
}

/// Carries out a decision by the owner about one published story.
///
/// The same decision can be sent twice. If the first try did not reach
/// readers, the second one finishes it, and otherwise nothing changes.
final class EditorialOverride {
  /// Creates an override. [newPublisher] is asked for only when the live
  /// edition may have to change.
  EditorialOverride({
    required this._runId,
    required this._stores,
    required this._newPublisher,
    required this._log,
    required this._now,
  });

  final String _runId;
  final PipelineStores _stores;
  final Future<EditionPublisher> Function() _newPublisher;
  final StringSink _log;
  final DateTime Function() _now;

  /// Carries out [action] on the story [storyId].
  ///
  /// Readers see the [note]. A dismissed notice is not public, so
  /// [OverrideAction.dismissFlag] does not use one. Throws an
  /// [OverrideException] when the decision does not fit the story.
  Future<void> run(
    OverrideAction action, {
    required String storyId,
    String note = '',
  }) async {
    if (!isLowercaseUuid(storyId)) {
      throw const OverrideException(
        'This is not a story id. Copy the id from the issue or the edition.',
      );
    }
    final publicNote = note.trim();
    if (action != OverrideAction.dismissFlag) {
      final problems = checkCorrectionNote(publicNote);
      if (problems.isNotEmpty) {
        throw OverrideException(
          'The note cannot be published. '
          '${problems.map((problem) => problem.message).toSet().join(' ')}',
        );
      }
    }
    await _stores.runs.record(
      _runId,
      JobType.override,
      now: _now,
      work: () => _decide(action, storyId, publicNote),
    );
  }

  Future<Map<String, int>> _decide(
    OverrideAction action,
    String storyId,
    String note,
  ) async {
    final stories = _stores.stories;
    final it = await stories.byId(storyId);
    if (it == null) {
      throw const OverrideException('No published story has this id.');
    }
    final isRetracted = const {
      RetractionStatus.retracted,
      RetractionStatus.withdrawn,
    }.contains(it.status);
    switch (action) {
      case OverrideAction.retract:
        if (!isRetracted) {
          await stories.retract(
            it,
            RetractionStatus.retracted,
            note: note,
            now: _now(),
          );
        }
        _log.writeln('The story is retracted.');
      case OverrideAction.correct:
        if (isRetracted) {
          throw const OverrideException(
            'This story was retracted, so it cannot be corrected.',
          );
        }
        if (it.story.correctionNote != note) {
          await stories.correct(it, note: note, now: _now());
        }
        _log.writeln('The story carries the correction.');
      case OverrideAction.dismissFlag:
        if (it.status != RetractionStatus.flagged) {
          throw const OverrideException(
            'No notice about this story waits for a decision.',
          );
        }
        await stories.dismissFlag(it, now: _now());
        _log.writeln('The notice is dismissed. The story stands as it is.');
        return {action.wire: 1};
    }
    final isRefreshed = await (await _newPublisher()).refresh();
    _log.writeln(
      isRefreshed
          ? 'The live edition was brought up to date.'
          : 'The live edition did not have to change.',
    );
    return {action.wire: 1, if (isRefreshed) 'refreshed': 1};
  }
}
