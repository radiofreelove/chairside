import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../crypto/edition_verifier.dart';
import '../design/design_tokens.dart';
import '../enums/wire_enums.dart';
import '../model/calendar_date.dart';
import '../model/edition.dart';
import '../model/story.dart';
import '../model/wire_patterns.dart';
import '../rules/limits.dart';
import 'edition_deck.dart';
import 'reader_state.dart';

/// The most quiet nods kept on a device. The oldest go first.
const maxNods = 500;

/// The most characters in the visit note, counted as Unicode scalar values.
const maxVisitNoteLength = 4000;

/// The stories that [filter] lets through.
///
/// With no topic chosen, every story in [stories] shows. The topic for
/// supportive care also matches any story marked as supportive care. When the
/// reader asks for saved stories, the copies in [saved] show instead.
List<Story> filterStories(
  List<Story> stories,
  StoryFilter filter, {
  List<SavedStory> saved = const [],
}) {
  if (filter.savedOnly) return [for (final item in saved) item.story];
  if (filter.topics.isEmpty) return stories;
  return [
    for (final story in stories)
      if (filter.topics.contains(story.cancerTag) ||
          (story.isSupportiveCare &&
              filter.topics.contains(CancerTag.supportiveCare)))
        story,
  ];
}

/// Story counts for each choice in the topic filter sheet.
final class FilterCounts {
  /// Creates counts for [all], [saved], and each [CancerTag] in [topics].
  const FilterCounts({
    required this.all,
    required this.saved,
    required this.topics,
  });

  /// The number of stories in the current edition.
  final int all;

  /// The number of saved stories on the device.
  final int saved;

  /// The number of stories matching each cancer topic, including
  /// `isSupportiveCare` overlap for [CancerTag.supportiveCare].
  final Map<CancerTag, int> topics;

  /// The number of stories matching [topic], or zero when absent.
  int forTopic(CancerTag topic) => topics[topic] ?? 0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FilterCounts || all != other.all || saved != other.saved) {
      return false;
    }
    for (final tag in CancerTag.values) {
      if (forTopic(tag) != other.forTopic(tag)) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    all,
    saved,
    Object.hashAll([for (final tag in CancerTag.values) forTopic(tag)]),
  );
}

/// Counts stories for `All Cancer Advances`, `Saved`, and every [CancerTag].
///
/// Each topic count uses the exact matching rule of [filterStories], so
/// [CancerTag.supportiveCare] includes stories tagged as supportive care or
/// marked with `isSupportiveCare`.
FilterCounts countFilterStories(
  List<Story> stories, {
  List<SavedStory> saved = const [],
}) => FilterCounts(
  all: stories.length,
  saved: saved.length,
  topics: Map.unmodifiable({
    for (final tag in CancerTag.values)
      tag: filterStories(
        stories,
        StoryFilter(topics: {tag}),
        saved: saved,
      ).length,
  }),
);

/// Cleans text that a reader typed and keeps its first [limit] characters.
///
/// Line endings become `\n`, and other control characters except tabs are
/// removed. Characters are Unicode scalar values.
String cleanReaderText(String text, {required int limit}) {
  final clean = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll(_controlCharacters, '');
  return String.fromCharCodes(clean.runes.take(limit));
}

final _controlCharacters = RegExp('[\u0000-\u0008\u000b-\u001f\u007f]');

/// Where the reader removed a saved story from.
enum RemovalOrigin {
  /// Removed from a story page in the main deck.
  story('story'),

  /// Removed from the Visit prep sheet.
  visitPrep('visit_prep');

  const RemovalOrigin(this.wire);

  /// The wire name used in shared test vectors.
  final String wire;
}

/// A saved story removed during this session, kept in memory for undo.
@immutable
final class RemovedSavedStory {
  /// Creates a record of [saved] removed from [index] on [origin].
  const RemovedSavedStory({
    required this.saved,
    required this.index,
    this.origin = RemovalOrigin.story,
  });

  /// The saved story snapshot, including its question and retraction flag.
  final SavedStory saved;

  /// The position in [ReaderState.saved] before removal.
  final int index;

  /// The surface where the story was removed.
  final RemovalOrigin origin;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RemovedSavedStory &&
          other.saved == saved &&
          other.index == index &&
          other.origin == origin;

  @override
  int get hashCode => Object.hash(saved, index, origin);
}

/// The whole behavior of the reader app, without a screen or a network.
///
/// Every method replaces [state] with a new value. The Flutter design twin
/// runs this class. The iOS app has the same behavior in Swift, and the shared
/// test vectors hold the two together.
final class ReaderStateMachine {
  /// Creates a machine that trusts [trustedKeys] and starts from [state].
  ReaderStateMachine({
    required this.trustedKeys,
    this.state = const ReaderState(),
  });

  /// The public keys that may sign an edition.
  final Map<String, Uint8List> trustedKeys;

  /// What the app remembers now.
  ReaderState state;

  RemovedSavedStory? _lastRemoved;

  /// The most recently removed saved story in this session, or null.
  RemovedSavedStory? get lastRemoved => _lastRemoved;

  /// The stories to show, after the reader's filter.
  List<Story> get visibleStories => filterStories(
    state.edition?.stories ?? const [],
    state.filter,
    saved: state.saved,
  );

  /// Story counts for `All Cancer Advances`, `Saved`, and each topic.
  FilterCounts get filterCounts => countFilterStories(
    state.edition?.stories ?? const [],
    saved: state.saved,
  );

  /// Checks a signed edition file and takes it in.
  ///
  /// Nothing changes unless the signature, the format, and the watermark are
  /// all good. Saved copies then receive corrections and retractions.
  ///
  /// Throws an [EditionVerificationException] when the file is refused.
  Future<void> verifyAndIngestEdition(
    Uint8List rawJson, {
    DateTime? now,
  }) async {
    final verified = await verifyAndParseEdition(
      rawJson,
      trustedKeys,
      now: now,
    );
    final edition = verified.edition;
    final incoming = EditionWatermark.of(edition);
    if (!WatermarkGuard.accepts(
      persisted: state.watermark,
      incoming: incoming,
    )) {
      throw const EditionVerificationException(EditionRejection.rolledBack);
    }
    state = state.copyWith(
      edition: edition,
      watermark: incoming,
      saved: [for (final item in state.saved) _refresh(item, edition)],
    );
    if (_lastRemoved case final removed?) {
      _lastRemoved = RemovedSavedStory(
        saved: _refresh(removed.saved, edition),
        index: removed.index,
        origin: removed.origin,
      );
    }
  }

  static SavedStory _refresh(SavedStory item, Edition edition) {
    if (edition.retractedIds.contains(item.story.id)) {
      return item.copyWith(isRetracted: true);
    }
    for (final story in edition.stories) {
      if (story.id == item.story.id &&
          story.updatedAt.isAfter(item.story.updatedAt)) {
        return item.copyWith(story: story);
      }
    }
    return item;
  }

  /// Adds or removes [topic] from the filter.
  void toggleTopic(CancerTag topic) {
    final topics = {...state.filter.topics};
    if (!topics.remove(topic)) topics.add(topic);
    state = state.copyWith(
      filter: StoryFilter(topics: topics),
      openStoryId: null,
    );
  }

  /// Shows every story in the edition.
  void showEverything() {
    state = state.copyWith(filter: const StoryFilter(), openStoryId: null);
  }

  /// Shows the reader's saved stories.
  void showSavedOnly() {
    state = state.copyWith(
      filter: const StoryFilter(savedOnly: true),
      openStoryId: null,
    );
  }

  /// Remembers the open story id or [endOfEditionMarker], or clears it.
  void setOpenStoryId(String? id) {
    final valid =
        id != null && (id == endOfEditionMarker || isLowercaseUuid(id))
        ? id
        : null;
    if (state.openStoryId == valid) return;
    state = state.copyWith(openStoryId: valid);
  }

  /// Saves the story with [storyId], or removes it with its question.
  void toggleSave(
    String storyId, {
    required CalendarDate on,
    RemovalOrigin origin = RemovalOrigin.story,
  }) {
    final existingIndex = state.saved.indexWhere(
      (item) => item.story.id == storyId,
    );
    if (existingIndex >= 0) {
      _lastRemoved = RemovedSavedStory(
        saved: state.saved[existingIndex],
        index: existingIndex,
        origin: origin,
      );
      state = state.copyWith(
        saved: [
          for (var i = 0; i < state.saved.length; i++)
            if (i != existingIndex) state.saved[i],
        ],
      );
      return;
    }
    for (final story in state.edition?.stories ?? const <Story>[]) {
      if (story.id == storyId) {
        if (_lastRemoved?.saved.story.id == storyId) {
          _lastRemoved = null;
        }
        state = state.copyWith(
          saved: [
            SavedStory(story: story, savedOn: on),
            ...state.saved,
          ],
        );
      }
    }
  }

  /// Restores the most recently removed saved story to its previous position.
  ///
  /// Does nothing when no removal is held in memory.
  void undoRemove() {
    final removed = _lastRemoved;
    if (removed == null) return;
    _lastRemoved = null;
    if (state.isSaved(removed.saved.story.id)) return;
    final saved = [...state.saved];
    final target = removed.index.clamp(0, saved.length);
    saved.insert(target, removed.saved);
    state = state.copyWith(saved: saved);
  }

  /// Clears the in-memory undo record for the last removed saved story.
  ///
  /// When [origin] is given, clears the record only if it originated there.
  void clearLastRemoved({RemovalOrigin? origin}) {
    if (origin != null && _lastRemoved?.origin != origin) return;
    _lastRemoved = null;
  }

  /// Sets the private question on a saved story.
  ///
  /// Keeps the first [maxQuestionLength] characters. Does nothing when the
  /// story is not saved.
  void updateQuestion(String storyId, String text) {
    final question = cleanReaderText(text, limit: maxQuestionLength);
    state = state.copyWith(
      saved: [
        for (final item in state.saved)
          item.story.id == storyId ? item.copyWith(question: question) : item,
      ],
    );
  }

  /// Leaves a quiet nod on a story, or takes it back.
  void toggleNod(String storyId) {
    final nods = [...state.nods];
    if (!nods.remove(storyId)) nods.add(storyId);
    state = state.copyWith(
      nods: nods.length > maxNods ? nods.sublist(nods.length - maxNods) : nods,
    );
  }

  /// Sets the free text for the next visit.
  void updateVisitNote(String text) {
    state = state.copyWith(
      visitNote: cleanReaderText(text, limit: maxVisitNoteLength),
    );
  }

  /// Changes one or more comfort choices.
  void updateComfort({
    ReaderLook? look,
    ComfortSize? textSize,
    ThumbSide? thumbSide,
  }) {
    state = state.copyWith(
      comfort: state.comfort.copyWith(
        look: look,
        textSize: textSize,
        thumbSide: thumbSide,
      ),
    );
  }
}
