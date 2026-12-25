import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';

import '../generated/design_tokens.g.dart';
import '../reader_controller.dart';
import '../theme/reader_theme.dart';
import 'edition_screen.dart';

/// A slice of [ReaderController] state that a widget can listen to without
/// rebuilding on unrelated edits such as typing in private note fields.
@immutable
sealed class ReaderAspect {
  const ReaderAspect();

  /// Comfort settings (look, text size, thumb side).
  static const ReaderAspect comfort = _SimpleAspect._('comfort');

  /// Open page deck, visible story list, and empty-page notice.
  static const ReaderAspect navigation = _SimpleAspect._('navigation');

  /// Edition date, edition notice, and empty-page notice.
  static const ReaderAspect edition = _SimpleAspect._('edition');

  /// Active topic and saved-only filter choices.
  static const ReaderAspect filter = _SimpleAspect._('filter');

  /// Ordered list of saved stories and their retraction status, excluding notes.
  static const ReaderAspect savedList = _SimpleAspect._('savedList');

  /// The most recently removed saved story available for in-session undo.
  static const ReaderAspect lastRemoved = _SimpleAspect._('lastRemoved');

  /// Free-text note for the next visit.
  static const ReaderAspect visitNote = _SimpleAspect._('visitNote');

  /// Whether visit prep has any saved stories or note text to share or print.
  static const ReaderAspect visitPrepActions = _SimpleAspect._(
    'visitPrepActions',
  );

  /// Interactive controls (saved, retracted, listening, nod) for one story.
  static ReaderAspect storyControls(String storyId) =>
      _StoryControlsAspect(storyId);

  /// Saved status and private question text for one story.
  static ReaderAspect storyQuestion(String storyId) =>
      _StoryQuestionAspect(storyId);

  /// Disclosure state of study notes for one story.
  static ReaderAspect storyNotes(String storyId) => _StoryNotesAspect(storyId);
}

final class _SimpleAspect extends ReaderAspect {
  const _SimpleAspect._(this.name);

  final String name;

  @override
  bool operator ==(Object other) =>
      other is _SimpleAspect && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

final class _StoryControlsAspect extends ReaderAspect {
  const _StoryControlsAspect(this.storyId);

  final String storyId;

  @override
  bool operator ==(Object other) =>
      other is _StoryControlsAspect && other.storyId == storyId;

  @override
  int get hashCode => Object.hash(_StoryControlsAspect, storyId);
}

final class _StoryQuestionAspect extends ReaderAspect {
  const _StoryQuestionAspect(this.storyId);

  final String storyId;

  @override
  bool operator ==(Object other) =>
      other is _StoryQuestionAspect && other.storyId == storyId;

  @override
  int get hashCode => Object.hash(_StoryQuestionAspect, storyId);
}

final class _StoryNotesAspect extends ReaderAspect {
  const _StoryNotesAspect(this.storyId);

  final String storyId;

  @override
  bool operator ==(Object other) =>
      other is _StoryNotesAspect && other.storyId == storyId;

  @override
  int get hashCode => Object.hash(_StoryNotesAspect, storyId);
}

typedef _SavedEntry = ({Story story, CalendarDate savedOn, bool isRetracted});

typedef _SavedSnapshot = ({
  List<_SavedEntry> entries,
  Set<String> savedIds,
  Set<String> retractedIds,
  Map<String, String> questions,
  int retractedCount,
  bool hasActiveSaved,
});

_SavedSnapshot _collectSaved(List<SavedStory> savedStories) {
  final entries = <_SavedEntry>[];
  final savedIds = <String>{};
  final retractedIds = <String>{};
  final questions = <String, String>{};
  var retractedCount = 0;
  var hasActiveSaved = false;
  for (final saved in savedStories) {
    final id = saved.story.id;
    entries.add((
      story: saved.story,
      savedOn: saved.savedOn,
      isRetracted: saved.isRetracted,
    ));
    savedIds.add(id);
    if (saved.isRetracted) {
      retractedIds.add(id);
      retractedCount++;
    } else {
      hasActiveSaved = true;
    }
    questions[id] = saved.question;
  }
  return (
    entries: entries,
    savedIds: savedIds,
    retractedIds: retractedIds,
    questions: questions,
    retractedCount: retractedCount,
    hasActiveSaved: hasActiveSaved,
  );
}

@immutable
final class _ReaderSnapshot {
  const _ReaderSnapshot._({
    required this.comfort,
    required this.deck,
    required this.stories,
    required this.editionDate,
    required this.editionNote,
    required this.emptyNote,
    required this.retractedSavedNote,
    required this.filter,
    required this.filterCounts,
    required this.savedEntries,
    required this.lastRemoved,
    required this.savedIds,
    required this.retractedIds,
    required this.questions,
    required this.nods,
    required this.visitNote,
    required this.hasActiveSaved,
    required this.hasVisitPrep,
    required this.hasRetractedSaved,
    required this.retractedSavedCount,
    required this.openNotes,
    required this.speakingId,
    required this.isSpeechPaused,
    required this.storiesRevision,
    required this.deckRevision,
    required this.editionRevision,
    required this.filterRevision,
    required this.savedRevision,
    required this.questionsRevision,
    required this.visitNoteRevision,
    required this.nodsRevision,
    required this.comfortRevision,
    required this.openNotesRevision,
    required this.speechRevision,
  });

  factory _ReaderSnapshot.from(
    ReaderController controller, {
    _ReaderSnapshot? previous,
  }) {
    final storiesRevision = controller.storiesRevision;
    final deckRevision = controller.deckRevision;
    final editionRevision = controller.editionRevision;
    final filterRevision = controller.filterRevision;
    final savedRevision = controller.savedRevision;
    final questionsRevision = controller.questionsRevision;
    final visitNoteRevision = controller.visitNoteRevision;
    final nodsRevision = controller.nodsRevision;
    final comfortRevision = controller.comfortRevision;
    final openNotesRevision = controller.openNotesRevision;
    final speechRevision = controller.speechRevision;

    final storiesChanged =
        previous == null || previous.storiesRevision != storiesRevision;
    final deckChanged =
        previous == null || previous.deckRevision != deckRevision;
    final editionChanged =
        previous == null || previous.editionRevision != editionRevision;
    final filterChanged =
        previous == null || previous.filterRevision != filterRevision;
    final savedChanged =
        previous == null || previous.savedRevision != savedRevision;
    final questionsChanged =
        previous == null || previous.questionsRevision != questionsRevision;
    final visitNoteChanged =
        previous == null || previous.visitNoteRevision != visitNoteRevision;
    final nodsChanged =
        previous == null || previous.nodsRevision != nodsRevision;
    final comfortChanged =
        previous == null || previous.comfortRevision != comfortRevision;
    final openNotesChanged =
        previous == null || previous.openNotesRevision != openNotesRevision;
    final speechChanged =
        previous == null || previous.speechRevision != speechRevision;

    final savedData = savedChanged
        ? _collectSaved(controller.state.saved)
        : null;
    final savedEntries = savedData?.entries ?? previous!.savedEntries;
    final savedIds = savedData?.savedIds ?? previous!.savedIds;
    final retractedIds = savedData?.retractedIds ?? previous!.retractedIds;
    final retractedSavedCount =
        savedData?.retractedCount ?? previous!.retractedSavedCount;
    final hasRetractedSaved = retractedSavedCount > 0;
    final retractedSavedNote = savedData != null
        ? (hasRetractedSaved ? ReaderNotice.retractedSaved : null)
        : previous!.retractedSavedNote;
    final hasActiveSaved =
        savedData?.hasActiveSaved ?? previous!.hasActiveSaved;
    final questions = savedData != null
        ? savedData.questions
        : (questionsChanged
              ? {
                  for (final saved in controller.state.saved)
                    saved.story.id: saved.question,
                }
              : previous.questions);
    final visitNote = visitNoteChanged
        ? controller.state.visitNote
        : previous.visitNote;

    return _ReaderSnapshot._(
      comfort: comfortChanged ? controller.state.comfort : previous.comfort,
      deck: deckChanged ? controller.deck : previous.deck,
      stories: storiesChanged
          ? List<Story>.of(controller.stories)
          : previous.stories,
      editionDate: editionChanged
          ? controller.state.edition?.editionDate
          : previous.editionDate,
      editionNote: editionChanged
          ? controller.editionNote
          : previous.editionNote,
      emptyNote: (editionChanged || filterChanged || savedChanged)
          ? controller.emptyNote
          : previous.emptyNote,
      retractedSavedNote: retractedSavedNote,
      filter: filterChanged ? controller.state.filter : previous.filter,
      filterCounts: savedChanged
          ? controller.filterCounts
          : previous.filterCounts,
      savedEntries: savedEntries,
      lastRemoved: controller.lastRemoved,
      savedIds: savedIds,
      retractedIds: retractedIds,
      questions: questions,
      nods: nodsChanged ? Set<String>.of(controller.state.nods) : previous.nods,
      visitNote: visitNote,
      hasActiveSaved: hasActiveSaved,
      hasVisitPrep: hasActiveSaved || visitNote.isNotEmpty,
      hasRetractedSaved: hasRetractedSaved,
      retractedSavedCount: retractedSavedCount,
      openNotes: openNotesChanged
          ? Set<String>.of(controller.openNoteIds)
          : previous.openNotes,
      speakingId: speechChanged
          ? controller.speakingStoryId
          : previous.speakingId,
      isSpeechPaused: speechChanged
          ? controller.isSpeechPaused
          : previous.isSpeechPaused,
      storiesRevision: storiesRevision,
      deckRevision: deckRevision,
      editionRevision: editionRevision,
      filterRevision: filterRevision,
      savedRevision: savedRevision,
      questionsRevision: questionsRevision,
      visitNoteRevision: visitNoteRevision,
      nodsRevision: nodsRevision,
      comfortRevision: comfortRevision,
      openNotesRevision: openNotesRevision,
      speechRevision: speechRevision,
    );
  }

  final ComfortPreferences comfort;
  final EditionDeck deck;
  final List<Story> stories;
  final CalendarDate? editionDate;
  final ReaderNotice? editionNote;
  final ReaderNotice? emptyNote;
  final ReaderNotice? retractedSavedNote;
  final StoryFilter filter;
  final FilterCounts filterCounts;
  final List<_SavedEntry> savedEntries;
  final RemovedSavedStory? lastRemoved;
  final Set<String> savedIds;
  final Set<String> retractedIds;
  final Map<String, String> questions;
  final Set<String> nods;
  final String visitNote;
  final bool hasActiveSaved;
  final bool hasVisitPrep;
  final bool hasRetractedSaved;
  final int retractedSavedCount;
  final Set<String> openNotes;
  final String? speakingId;
  final bool isSpeechPaused;
  final int storiesRevision;
  final int deckRevision;
  final int editionRevision;
  final int filterRevision;
  final int savedRevision;
  final int questionsRevision;
  final int visitNoteRevision;
  final int nodsRevision;
  final int comfortRevision;
  final int openNotesRevision;
  final int speechRevision;

  bool changedFor(ReaderAspect aspect, _ReaderSnapshot old) => switch (aspect) {
    _SimpleAspect(name: 'comfort') => comfort != old.comfort,
    _SimpleAspect(name: 'navigation') =>
      deck != old.deck ||
          emptyNote != old.emptyNote ||
          hasRetractedSaved != old.hasRetractedSaved ||
          retractedSavedCount != old.retractedSavedCount ||
          !listEquals(stories, old.stories),
    _SimpleAspect(name: 'edition') =>
      editionDate != old.editionDate ||
          editionNote != old.editionNote ||
          emptyNote != old.emptyNote ||
          retractedSavedNote != old.retractedSavedNote,
    _SimpleAspect(name: 'filter') =>
      filter != old.filter || filterCounts != old.filterCounts,
    _SimpleAspect(name: 'savedList') =>
      !listEquals(savedEntries, old.savedEntries) ||
          lastRemoved != old.lastRemoved,
    _SimpleAspect(name: 'lastRemoved') => lastRemoved != old.lastRemoved,
    _SimpleAspect(name: 'visitNote') => visitNote != old.visitNote,
    _SimpleAspect(name: 'visitPrepActions') =>
      hasVisitPrep != old.hasVisitPrep ||
          hasRetractedSaved != old.hasRetractedSaved,
    _SimpleAspect() => true,
    _StoryControlsAspect(:final storyId) =>
      savedIds.contains(storyId) != old.savedIds.contains(storyId) ||
          retractedIds.contains(storyId) !=
              old.retractedIds.contains(storyId) ||
          nods.contains(storyId) != old.nods.contains(storyId) ||
          (speakingId == storyId) != (old.speakingId == storyId) ||
          (speakingId == storyId && isSpeechPaused != old.isSpeechPaused),
    _StoryQuestionAspect(:final storyId) =>
      savedIds.contains(storyId) != old.savedIds.contains(storyId) ||
          retractedIds.contains(storyId) !=
              old.retractedIds.contains(storyId) ||
          questions[storyId] != old.questions[storyId],
    _StoryNotesAspect(:final storyId) =>
      openNotes.contains(storyId) != old.openNotes.contains(storyId),
  };
}

class _ReaderModel extends InheritedModel<ReaderAspect> {
  const _ReaderModel({
    required this.controller,
    required this.snapshot,
    required this.version,
    required super.child,
  });

  final ReaderController controller;
  final _ReaderSnapshot snapshot;
  final int version;

  @override
  bool updateShouldNotify(_ReaderModel oldWidget) =>
      oldWidget.controller != controller || oldWidget.version != version;

  @override
  bool updateShouldNotifyDependent(
    _ReaderModel oldWidget,
    Set<ReaderAspect> dependencies,
  ) {
    if (oldWidget.controller != controller) return true;
    for (final aspect in dependencies) {
      if (snapshot.changedFor(aspect, oldWidget.snapshot)) return true;
    }
    return false;
  }
}

/// Gives the [ReaderController] to everything below it with aspect-scoped
/// rebuilds.
class ReaderScope extends StatefulWidget {
  /// Creates a scope for [child].
  const ReaderScope({required this.controller, required this.child, super.key});

  /// The controller shared with descendants.
  final ReaderController controller;

  /// The subtree below this scope.
  final Widget child;

  /// The controller around [context], rebuilding only when [aspect] changes.
  ///
  /// Passing no [aspect] listens to every notification from the controller.
  static ReaderController of(BuildContext context, {ReaderAspect? aspect}) =>
      InheritedModel.inheritFrom<_ReaderModel>(
        context,
        aspect: aspect,
      )!.controller;

  /// The controller around [context] without subscribing to rebuilds.
  static ReaderController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_ReaderModel>()!.controller;

  @override
  State<ReaderScope> createState() => _ReaderScopeState();
}

class _ReaderScopeState extends State<ReaderScope> {
  late _ReaderSnapshot _snapshot = _ReaderSnapshot.from(widget.controller);
  var _version = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(ReaderScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _snapshot = _ReaderSnapshot.from(widget.controller);
      _version++;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    setState(() {
      _snapshot = _ReaderSnapshot.from(widget.controller, previous: _snapshot);
      _version++;
    });
  }

  @override
  Widget build(BuildContext context) => _ReaderModel(
    controller: widget.controller,
    snapshot: _snapshot,
    version: _version,
    child: widget.child,
  );
}

/// The whole app.
class ChairsideTwin extends StatelessWidget {
  /// Creates the app around a [controller].
  const ChairsideTwin({
    required this.controller,
    this.reduceTransparency = false,
    super.key,
  });

  /// What the app knows and does.
  final ReaderController controller;

  /// Whether the device asks for solid surfaces.
  final bool reduceTransparency;

  @override
  Widget build(BuildContext context) => ReaderScope(
    controller: controller,
    child: CupertinoApp(
      title: AppCopy.homeScreenName,
      debugShowCheckedModeBanner: false,
      home: const EditionScreen(),
      builder: (context, child) {
        final device = MediaQuery.of(context);
        final comfort = ReaderScope.of(
          context,
          aspect: ReaderAspect.comfort,
        ).state.comfort;
        final theme = ReaderThemeData.from(
          device,
          comfort: comfort,
          reduceTransparency: reduceTransparency,
        );
        return ReaderTheme(
          data: theme,
          child: CupertinoTheme(
            data: CupertinoThemeData(
              brightness: theme.palette.canvas.computeLuminance() > 0.5
                  ? Brightness.light
                  : Brightness.dark,
              primaryColor: theme.palette.primaryText,
            ),
            // The theme has already sized and weighted every style.
            child: MediaQuery(
              data: device.copyWith(
                textScaler: TextScaler.noScaling,
                boldText: false,
              ),
              child: DefaultTextStyle(
                style: theme.text(ChairsideType.body),
                child: child!,
              ),
            ),
          ),
        );
      },
    ),
  );
}
