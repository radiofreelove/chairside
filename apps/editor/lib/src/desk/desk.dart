/// Everything the Editor asks of the desk. The Supabase implementation is
/// in supabase_desk.dart; tests use a fake.
library;

import 'package:chairside_model/chairside_model.dart';

import 'models.dart';

/// A move `public.transition_draft` makes.
enum DraftAction {
  approve('approve', 'Approve', needsReason: false),
  hold('hold', 'Hold', needsReason: false),
  reject('reject', 'Reject', needsReason: true),
  reopen('reopen', 'Reopen', needsReason: false),
  retract('retract', 'Retract', needsReason: true),
  archive('archive', 'Archive', needsReason: false),
  clearFlag('clear_flag', 'Clear the flag', needsReason: true);

  const DraftAction(this.wire, this.label, {required this.needsReason});

  /// The action name the desk function takes.
  final String wire;
  final String label;

  /// The desk refuses this action without a reason.
  final bool needsReason;

  /// The moves the desk allows from a draft's status, in the order the
  /// review screen offers them. The desk checks again.
  static List<DraftAction> allowedFrom(
    EditorialStatus status,
    RetractionStatus retraction,
  ) {
    final retractable = [
      if (retraction != RetractionStatus.retracted) retract,
      if (retraction == RetractionStatus.flagged) clearFlag,
    ];
    return switch (status) {
      EditorialStatus.needsReview => [approve, hold, reject],
      EditorialStatus.held => [approve, reject, reopen],
      EditorialStatus.approved => [hold, reopen, reject],
      EditorialStatus.published => [...retractable, archive],
      EditorialStatus.rejected => [reopen],
      EditorialStatus.archived => retractable,
    };
  }
}

/// Why the desk refused a request.
enum DeskFailure {
  /// The session is gone or lacks the second factor: sign in again.
  signIn,

  /// The row changed since the Editor read it: reload and look again.
  stale,

  /// No such row, or it is not visible to this editor.
  notFound,

  /// The desk refused the change and said why.
  refused,

  /// The desk could not be reached or answered with something unexpected.
  unavailable,
}

/// A refusal or failure, with a message for the editor.
final class DeskException implements Exception {
  const DeskException(this.failure, this.message);

  /// Maps the desk's error codes. The desk's own functions raise CH401,
  /// CH404, CH409 and CH422 with plain messages; the REST layer adds its
  /// own PGRST codes and Postgres adds 42501 for a refused privilege.
  factory DeskException.fromCode(String? code, String message) =>
      switch (code) {
        'CH401' || '42501' || 'PGRST301' || 'PGRST303' => DeskException(
          DeskFailure.signIn,
          code == 'CH401'
              ? message
              : 'The desk did not accept this session. Sign in again with '
                    'an email sign-in link and your authenticator code.',
        ),
        'CH409' => DeskException(DeskFailure.stale, message),
        'CH404' => DeskException(DeskFailure.notFound, message),
        'PGRST116' => const DeskException(
          DeskFailure.notFound,
          'Nothing was found. It may have been removed, or this session may '
          'not be allowed to see it.',
        ),
        'CH422' ||
        'P0001' ||
        '23514' ||
        '22P02' => DeskException(DeskFailure.refused, message),
        _ => DeskException(DeskFailure.unavailable, message),
      };

  final DeskFailure failure;
  final String message;

  @override
  String toString() => message;
}

/// The desk, as the Editor uses it.
abstract interface class EditorDesk {
  /// Drafts waiting for review or held, newest first.
  Future<List<DraftSummary>> queue();

  /// One draft with its source, decisions, other versions and rating.
  Future<ReviewBundle> review(String draftId);

  Future<void> transition(
    String draftId,
    RowVersion expected,
    DraftAction action, {
    String? reason,
  });

  /// Rates a draft from 1 to 5 during shadow mode.
  Future<void> rate(String draftId, int rating, {String? notes});

  /// Saves edited text with the rule results the Editor computed for it.
  Future<void> edit(
    String draftId,
    RowVersion expected,
    DraftEdit text,
    Map<String, Object?> check,
  );

  /// Sends a draft back for a new one, with what to change.
  Future<void> requestRedraft(String draftId, RowVersion expected, String note);

  /// Adds a correction note to a published story, with changed text and
  /// its rule results when the text changed too.
  Future<void> correct(
    String draftId,
    RowVersion expected,
    String note, {
    DraftEdit? text,
    Map<String, Object?>? check,
  });

  /// Approved stories with a clear retraction status.
  Future<List<DraftSummary>> approved();

  /// Published stories, flagged ones first, then newest.
  Future<List<DraftSummary>> published();

  /// The stories with these ids, in no particular order.
  Future<List<DraftSummary>> storiesById(Iterable<String> ids);

  /// Recent editions, newest date first.
  Future<List<EditionRow>> editions();

  Future<void> queueEdition(CalendarDate date, List<String> storyIds);

  Future<void> cancelEdition(CalendarDate date);

  Future<HealthReport> health();
}
