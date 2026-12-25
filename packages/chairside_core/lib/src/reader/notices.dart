import '../design/app_copy.dart';
import '../model/edition.dart';
import 'edition_deck.dart';
import 'reader_state.dart';
import 'reader_state_machine.dart';

/// How the latest request for the edition went.
enum EditionRequest {
  /// It has not ended yet.
  running,

  /// An edition arrived and passed every check.
  accepted,

  /// There was no connection.
  offline,

  /// Something arrived, and it was not an edition that passes every check.
  refused,
}

/// Something calm to say when the day's stories are not simply there.
enum ReaderNotice {
  /// The first edition is on its way.
  loading(AppCopy.loading),

  /// A manual check for today's edition is running.
  checking(AppCopy.checking),

  /// The saved edition shows, because there is no connection.
  offlineCached(AppCopy.offlineCached),

  /// There is no connection and no saved edition.
  offlineEmpty(AppCopy.offlineEmpty),

  /// What arrived did not pass the checks.
  verifyFailed(AppCopy.verifyFailed),

  /// The newest edition is a late one.
  stale(AppCopy.staleOver36h),

  /// Today's edition has no stories.
  noStories(AppCopy.noStories),

  /// The newest edition on the device has no stories, and it may not be from
  /// today.
  latestIsEmpty(AppCopy.latestIsEmpty),

  /// No story matches the chosen topics.
  filterEmpty(AppCopy.filterEmpty),

  /// The reader asked for saved stories and has none.
  nothingSaved(AppCopy.visitEmpty),

  /// At least one saved story was retracted by a later edition.
  retractedSaved(AppCopy.retractedSavedNotice);

  const ReaderNotice(this.text);

  /// What the reader sees and hears.
  final String text;

  /// Whether asking for the edition again can help.
  bool get canRetry =>
      this == offlineCached ||
      this == offlineEmpty ||
      this == verifyFailed ||
      this == stale;
}

/// What to say about the edition itself, above its stories.
///
/// Null means that nothing needs to be said. A refresh in the background stays
/// quiet, so words never appear and vanish while somebody reads. A manual
/// refresh keeps a calm checking notice on screen until the request finishes.
ReaderNotice? editionNotice({
  required EditionRequest request,
  required Edition? edition,
  required DateTime now,
  bool isManualRefresh = false,
}) => switch (request) {
  EditionRequest.running when isManualRefresh => ReaderNotice.checking,
  EditionRequest.running when edition == null => ReaderNotice.loading,
  EditionRequest.running => null,
  EditionRequest.offline when edition == null => ReaderNotice.offlineEmpty,
  EditionRequest.offline => ReaderNotice.offlineCached,
  EditionRequest.refused => ReaderNotice.verifyFailed,
  EditionRequest.accepted when edition == null => null,
  EditionRequest.accepted =>
    isEditionStale(edition!, now: now) ? ReaderNotice.stale : null,
};

/// Why there is no story to show, or null when there is one.
///
/// Before the first edition arrives, [editionNotice] says all there is to say.
ReaderNotice? emptyNotice(
  ReaderState state, {
  required EditionRequest request,
  required DateTime now,
}) {
  if (state.filter.savedOnly) {
    return state.saved.isEmpty ? ReaderNotice.nothingSaved : null;
  }
  final stories = state.edition?.stories;
  if (stories == null) return null;
  if (stories.isEmpty) {
    final isToday =
        (request == EditionRequest.accepted ||
            request == EditionRequest.running) &&
        !isEditionStale(state.edition!, now: now);
    return isToday ? ReaderNotice.noStories : ReaderNotice.latestIsEmpty;
  }
  return filterStories(stories, state.filter).isEmpty
      ? ReaderNotice.filterEmpty
      : null;
}

/// How many saved stories have been retracted by a later edition.
int retractedSavedCount(ReaderState state) =>
    state.saved.where((item) => item.isRetracted).length;

/// What to say when at least one saved story has been retracted, or null.
ReaderNotice? retractedSavedNotice(ReaderState state) =>
    retractedSavedCount(state) > 0 ? ReaderNotice.retractedSaved : null;
