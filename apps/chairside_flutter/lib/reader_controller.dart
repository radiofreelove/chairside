import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/foundation.dart';

import 'reader_device.dart';

/// Brings the signed file of the newest edition.
///
/// Throws a [NoConnectionException] when there is no way to ask for it.
typedef FetchEdition = Future<Uint8List> Function();

/// The device has no connection.
final class NoConnectionException implements Exception {
  /// Creates the exception.
  const NoConnectionException();
}

/// Joins the shared reader logic to the screen.
///
/// All behavior lives in [ReaderStateMachine] and [EditionDeck]. This class
/// only adds what belongs to one visit: the open page, the open study notes,
/// and whether a story is being read aloud.
final class ReaderController extends ChangeNotifier {
  /// Creates a controller that starts from [state].
  ReaderController({
    required Map<String, Uint8List> trustedKeys,
    required this.device,
    required this._fetch,
    ReaderState state = const ReaderState(),
    this._now = DateTime.now,
  }) : _machine = ReaderStateMachine(trustedKeys: trustedKeys, state: state) {
    _deck = EditionDeck.restore(_storyIds, openStoryId: state.openStoryId);
  }

  final ReaderStateMachine _machine;
  final FetchEdition _fetch;
  final DateTime Function() _now;
  final _openNotes = <String>{};
  var _request = EditionRequest.running;
  var _isManualRefresh = false;
  var _isAsking = false;
  late EditionDeck _deck;
  String? _speakingId;
  var _isSpeechPaused = false;
  var _storiesRevision = 0;
  var _deckRevision = 0;
  var _editionRevision = 0;
  var _filterRevision = 0;
  var _savedRevision = 0;
  var _questionsRevision = 0;
  var _visitNoteRevision = 0;
  var _nodsRevision = 0;
  var _comfortRevision = 0;
  var _openNotesRevision = 0;
  var _speechRevision = 0;

  /// What the app can ask of the device.
  final ReaderDevice device;

  /// Increments whenever the visible story list may have changed.
  int get storiesRevision => _storiesRevision;

  /// Increments whenever the open deck position or story count changes.
  int get deckRevision => _deckRevision;

  /// Increments whenever the edition or its fetch status changes.
  int get editionRevision => _editionRevision;

  /// Increments whenever the active topic or saved-only filter changes.
  int get filterRevision => _filterRevision;

  /// Increments whenever saved stories, their retractions, or edition counts
  /// change.
  int get savedRevision => _savedRevision;

  /// Increments whenever a saved story's private question may have changed.
  int get questionsRevision => _questionsRevision;

  /// Increments whenever the visit note text changes.
  int get visitNoteRevision => _visitNoteRevision;

  /// Increments whenever quiet nods change.
  int get nodsRevision => _nodsRevision;

  /// Increments whenever comfort preferences change.
  int get comfortRevision => _comfortRevision;

  /// Increments whenever open study-note disclosures change.
  int get openNotesRevision => _openNotesRevision;

  /// Increments whenever read-aloud playback state changes.
  int get speechRevision => _speechRevision;

  /// What the app remembers.
  ReaderState get state => _machine.state;

  /// The most recently removed saved story in this session, or null.
  RemovedSavedStory? get lastRemoved => _machine.lastRemoved;

  /// The stories to show, after the reader's filter.
  List<Story> get stories => _machine.visibleStories;

  /// Story counts for `All Cancer Advances`, `Saved`, and each topic.
  FilterCounts get filterCounts => _machine.filterCounts;

  /// The open page.
  EditionDeck get deck => _deck;

  /// The reader's own calendar day.
  CalendarDate get today {
    final here = _now().toLocal();
    return CalendarDate.fromInstant(
      DateTime.utc(here.year, here.month, here.day),
    );
  }

  /// What to say about the edition, or null when all is well.
  ReaderNotice? get editionNote => editionNotice(
    request: _request,
    edition: state.edition,
    now: _now(),
    isManualRefresh: _isManualRefresh,
  );

  /// Why there is no story to show, or null when there is one.
  ReaderNotice? get emptyNote =>
      emptyNotice(state, request: _request, now: _now());

  /// What to say when at least one saved story has been retracted, or null.
  ReaderNotice? get retractedSavedNote => retractedSavedNotice(state);

  /// How many saved stories have been retracted.
  int get retractedSavedCount => _retractedSavedCount(state);

  /// Whether any saved story has been retracted.
  bool get hasRetractedSaved => retractedSavedCount > 0;

  /// Whether visit prep has active saved stories or note text to export.
  bool get hasVisitPrepExport => hasExportableVisitPrep(state);

  List<String> get _storyIds => [for (final story in stories) story.id];

  Story? get _openStory =>
      _deck.index < stories.length ? stories[_deck.index] : null;

  /// Asks for the newest edition and checks it.
  ///
  /// When [manual] is true, the notice banner stays visible with checking copy
  /// until the request finishes.
  Future<void> refresh({bool manual = false}) async {
    if (_isAsking) return;
    _isAsking = true;
    _isManualRefresh = manual;
    _request = EditionRequest.running;
    _editionRevision++;
    notifyListeners();
    try {
      final file = await _fetch();
      final previousWatermark = state.watermark;
      final before = _storyIds;
      final open = _openStory;
      await _machine.verifyAndIngestEdition(file, now: _now());
      final after = _storyIds;
      final isNewDay =
          previousWatermark != null &&
          state.watermark?.editionDate != previousWatermark.editionDate;
      if (before.isEmpty) {
        final savedMarker = isNewDay && state.openStoryId == endOfEditionMarker
            ? null
            : state.openStoryId;
        _deck = EditionDeck.restore(after, openStoryId: savedMarker);
      } else if (isNewDay && _deck.isAtEnd) {
        _deck = EditionDeck(storyCount: after.length);
      } else {
        _deck = _deck.follow(before, after);
      }
      _machine.setOpenStoryId(_deck.markerFor(after));
      if (_openStory != open) _stopSpeaking();
      _request = EditionRequest.accepted;
      _storiesRevision++;
      _deckRevision++;
      _savedRevision++;
      _questionsRevision++;
    } on NoConnectionException {
      _request = EditionRequest.offline;
    } on Exception {
      _request = EditionRequest.refused;
    } finally {
      _isManualRefresh = false;
      _isAsking = false;
      _editionRevision++;
      notifyListeners();
    }
  }

  /// Opens the next page.
  void next() => _turnTo(_deck.next());

  /// Opens the previous page.
  void previous() => _turnTo(_deck.previous());

  /// Opens the first page.
  void toTop() => _turnTo(_deck.toTop());

  /// Opens [storyId] in the main deck, switching to Saved only when absent
  /// from the current visible stories.
  void jumpToStory(String storyId) {
    if (!_storyIds.contains(storyId)) {
      if (!state.isSaved(storyId)) return;
      _machine.showSavedOnly();
      _filterRevision++;
      _storiesRevision++;
    }
    _turnTo(_deck.jumpTo(storyId, _storyIds));
  }

  void _turnTo(EditionDeck deck) {
    _stopSpeaking();
    _machine.clearLastRemoved();
    _deck = deck;
    _machine.setOpenStoryId(_deck.markerFor(_storyIds));
    _deckRevision++;
    notifyListeners();
  }

  /// Adds or removes a topic, and starts at the first story that is left.
  void toggleTopic(CancerTag topic) =>
      _changeFilter(() => _machine.toggleTopic(topic));

  /// Shows the whole edition from its first story.
  void showEverything() => _changeFilter(_machine.showEverything);

  /// Shows saved stories only.
  void showSavedOnly() => _changeFilter(_machine.showSavedOnly);

  void _changeFilter(void Function() change) {
    _stopSpeaking();
    _machine.clearLastRemoved();
    change();
    final after = _storyIds;
    _deck = EditionDeck(storyCount: after.length);
    _machine.setOpenStoryId(_deck.markerFor(after));
    _filterRevision++;
    _storiesRevision++;
    _deckRevision++;
    notifyListeners();
  }

  /// Saves a story, or removes it with its question.
  void toggleSave(
    String storyId, {
    RemovalOrigin origin = RemovalOrigin.story,
  }) => _change(() => _machine.toggleSave(storyId, on: today, origin: origin));

  /// Restores the most recently removed saved story to its previous position.
  void undoRemove() {
    final restoredId = _machine.lastRemoved?.saved.story.id;
    _change(_machine.undoRemove, preferredStoryId: restoredId);
  }

  /// Clears the in-memory undo record for the last removed saved story.
  ///
  /// When [origin] is given, clears the record only if it originated there.
  void clearLastRemoved({RemovalOrigin? origin}) {
    final before = _machine.lastRemoved;
    if (before == null) return;
    _machine.clearLastRemoved(origin: origin);
    if (_machine.lastRemoved != before) notifyListeners();
  }

  /// Sets the private question on a saved story.
  void updateQuestion(String storyId, String text) {
    final existing = state.savedStory(storyId);
    if (existing == null) return;
    _machine.updateQuestion(storyId, text);
    if (state.savedStory(storyId)?.question == existing.question) return;
    _questionsRevision++;
    notifyListeners();
  }

  /// Leaves a quiet nod, or takes it back.
  void toggleNod(String storyId) {
    _machine.toggleNod(storyId);
    _nodsRevision++;
    notifyListeners();
  }

  /// Sets the note for the next visit.
  void updateVisitNote(String text) {
    final previous = state.visitNote;
    _machine.updateVisitNote(text);
    if (state.visitNote == previous) return;
    _visitNoteRevision++;
    notifyListeners();
  }

  /// Changes how the reader likes to read.
  void updateComfort({
    ReaderLook? look,
    ComfortSize? textSize,
    ThumbSide? thumbSide,
  }) {
    final previous = state.comfort;
    _machine.updateComfort(
      look: look,
      textSize: textSize,
      thumbSide: thumbSide,
    );
    if (state.comfort == previous) return;
    _comfortRevision++;
    notifyListeners();
  }

  void _change(void Function() change, {String? preferredStoryId}) {
    final before = _storyIds;
    final open = _openStory?.id;
    change();
    final after = _storyIds;
    _deck = preferredStoryId != null && after.contains(preferredStoryId)
        ? _deck.jumpTo(preferredStoryId, after)
        : _deck.follow(before, after);
    _machine.setOpenStoryId(_deck.markerFor(after));
    if (_openStory?.id != open) _stopSpeaking();
    _savedRevision++;
    _questionsRevision++;
    if (!listEquals(before, after)) _storiesRevision++;
    _deckRevision++;
    notifyListeners();
  }

  /// Whether the study notes of a story are open.
  bool hasOpenNotes(String storyId) => _openNotes.contains(storyId);

  /// The ids of stories whose study notes are currently open.
  Set<String> get openNoteIds => Set.unmodifiable(_openNotes);

  /// Opens the study notes of a story, or folds them away.
  void toggleNotes(String storyId) {
    if (!_openNotes.remove(storyId)) _openNotes.add(storyId);
    _openNotesRevision++;
    if (_speakingId == storyId) _stopSpeaking();
    notifyListeners();
  }

  /// Whether a story is actively being read aloud.
  bool isSpeaking(String storyId) => _speakingId == storyId && !_isSpeechPaused;

  /// Whether reading aloud is paused on [storyId].
  bool isPaused(String storyId) => _speakingId == storyId && _isSpeechPaused;

  /// The id of the story currently being read aloud or paused, or null.
  String? get speakingStoryId => _speakingId;

  /// Whether the active read-aloud session is paused.
  bool get isSpeechPaused => _isSpeechPaused;

  /// Reads [story] aloud with whatever is open, or stops an active reading.
  void toggleListening(Story story) {
    if (_speakingId != null) {
      _stopSpeaking();
    } else {
      _speakingId = story.id;
      _isSpeechPaused = false;
      _speechRevision++;
      device.speak(
        listenScript(
          story,
          withNotes: hasOpenNotes(story.id),
          isRetracted: state.savedStory(story.id)?.isRetracted ?? false,
        ),
        whenDone: () {
          _speakingId = null;
          _isSpeechPaused = false;
          _speechRevision++;
          notifyListeners();
        },
      );
    }
    notifyListeners();
  }

  /// Pauses active speech at the current word.
  void pauseListening() {
    if (_speakingId == null || _isSpeechPaused) return;
    _isSpeechPaused = true;
    _speechRevision++;
    device.pauseSpeaking();
    notifyListeners();
  }

  /// Resumes paused speech from where it stopped.
  void resumeListening() {
    if (_speakingId == null || !_isSpeechPaused) return;
    _isSpeechPaused = false;
    _speechRevision++;
    device.resumeSpeaking();
    notifyListeners();
  }

  /// Stops reading aloud and discards the current position.
  void stopListening() {
    if (_speakingId == null) return;
    _stopSpeaking();
    notifyListeners();
  }

  /// Pauses active speech when the app leaves the screen.
  void leave() => pauseListening();

  void _stopSpeaking() {
    if (_speakingId == null) return;
    _speakingId = null;
    _isSpeechPaused = false;
    _speechRevision++;
    device.stopSpeaking();
  }

  /// Offers visit prep to other apps as plain text.
  void shareVisitPrep() =>
      device.share(formatVisitPrepPlainText(state, today: today));

  /// Prints visit prep in large type.
  void printVisitPrep() =>
      device.printPage(formatVisitPrepPrintHtml(state, today: today));
}

int _retractedSavedCount(ReaderState state) => retractedSavedCount(state);
