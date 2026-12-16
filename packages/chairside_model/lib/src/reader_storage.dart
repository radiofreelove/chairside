/// Pure-Dart helpers and storage contracts shared between Phase 5 reader code
/// and unit tests: rollback watermark, staleness, saved-story reconciliation,
/// nod cap and trusted source URL validation.
library;

import 'copy.dart';
import 'dates.dart';
import 'edition.dart';
import 'format_exception.dart';
import 'json_reader.dart';

/// Canonical edition endpoint URL. The reader app makes only this request.
const String editionEndpointUrl =
    'https://readchairside.com/edition/v1/latest.json';

/// Cache filename inside the app's Caches directory (excluded from iCloud).
const String editionCacheFileName = 'edition_cache_v1.json';

/// How old a cached edition may be before foreground resume triggers a fetch.
const Duration editionForegroundRefreshAge = Duration(hours: 3);

/// How old an edition may be before the reader app shows [AppCopy.editionStale].
const Duration editionStaleAge = Duration(hours: 36);

/// `shared_preferences` key for local story nod IDs.
const String nodsStorageKey = 'chairside.nods.v1';

/// Maximum number of nodded story IDs kept locally, trimming the oldest.
const int maxStoredNods = 500;

/// `shared_preferences` key for saved story snapshots and questions.
const String savedStoriesStorageKey = 'chairside.saved.v1';

/// `shared_preferences` key for the reader's clinic visit note.
const String visitNoteStorageKey = 'chairside.visit_note.v1';

/// `shared_preferences` key for the persisted anti-rollback watermark.
const String editionWatermarkStorageKey = 'chairside.edition_watermark.v1';

/// Persisted watermark of the newest verified edition this device has seen.
///
/// Storing this outside the OS-evictable Caches directory keeps rollback
/// protection intact even if iOS reclaims cached edition bytes.
final class EditionWatermark {
  EditionWatermark({required this.editionDate, required DateTime publishedAt})
    : publishedAt = publishedAt.toUtc();

  factory EditionWatermark.fromEdition(Edition edition) => EditionWatermark(
    editionDate: edition.editionDate,
    publishedAt: edition.publishedAt,
  );

  factory EditionWatermark.fromJson(Object? json) {
    final reader = JsonObjectReader(json, r'$');
    return EditionWatermark(
      editionDate: reader.date('edition_date'),
      publishedAt: reader.timestamp('published_at'),
    );
  }

  final CalendarDate editionDate;
  final DateTime publishedAt;

  Map<String, Object?> toJson() => {
    'edition_date': editionDate.toString(),
    'published_at': formatUtcTimestamp(publishedAt),
  };

  @override
  bool operator ==(Object other) =>
      other is EditionWatermark &&
      other.editionDate == editionDate &&
      other.publishedAt == publishedAt;

  @override
  int get hashCode => Object.hash(editionDate, publishedAt);
}

/// Whether [incoming] should replace or confirm an edition recorded by
/// [watermark].
///
/// Rejects older edition dates, and on the same edition date rejects earlier
/// `published_at` timestamps so an old pre-correction or pre-retraction copy
/// cannot be replayed. Equal `(editionDate, publishedAt)` returns true so a
/// device reading its already-latest edition from cache or network still
/// accepts it cleanly.
bool shouldAcceptEdition(Edition incoming, {EditionWatermark? watermark}) {
  if (watermark == null) return true;
  final byDate = incoming.editionDate.compareTo(watermark.editionDate);
  if (byDate != 0) return byDate > 0;
  return !incoming.publishedAt.isBefore(watermark.publishedAt);
}

/// Whether [edition] is more than [editionStaleAge] old at [now].
bool isEditionStale(Edition edition, {required DateTime now}) =>
    now.toUtc().difference(edition.publishedAt.toUtc()) > editionStaleAge;

/// Validates a primary source link before opening it externally.
///
/// Returns the parsed [Uri] only for an absolute `https` URL with a non-empty
/// host, no credentials (`userInfo`) and no whitespace; otherwise returns null.
Uri? parseTrustedHttpsUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || RegExp(r'\s').hasMatch(trimmed)) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

/// Toggles [storyId] in the local list of nodded story IDs, keeping at most
/// [cap] most recent entries.
List<String> toggleNod(
  List<String> current,
  String storyId, {
  int cap = maxStoredNods,
}) {
  if (cap < 1) {
    throw ArgumentError.value(cap, 'cap', 'must be at least 1');
  }
  final next = [...current];
  if (next.contains(storyId)) {
    next.removeWhere((id) => id == storyId);
    return next;
  }
  next.add(storyId);
  if (next.length > cap) {
    return next.sublist(next.length - cap);
  }
  return next;
}

/// One saved story snapshot kept on the device, with the reader's private
/// oncology question and local retraction state.
final class SavedStory {
  SavedStory({
    required this.story,
    required DateTime savedAt,
    this.question = '',
    this.isRetracted = false,
  }) : savedAt = savedAt.toUtc() {
    if (question.runes.length > AppCopy.questionMaxCharacters) {
      throw ArgumentError.value(
        question,
        'question',
        'must be at most ${AppCopy.questionMaxCharacters} characters',
      );
    }
  }

  factory SavedStory.fromJson(Object? json) {
    final reader = JsonObjectReader(json, r'$');
    final story = Story.fromJson(reader.object('story').map);
    final savedAt = reader.timestamp('saved_at');
    final rawQuestion = reader.map['question'];
    final String question;
    if (rawQuestion == null) {
      question = '';
    } else if (rawQuestion is! String) {
      throw const EditionFormatException(r'$.question', 'must be a string');
    } else if (rawQuestion.runes.length > AppCopy.questionMaxCharacters) {
      throw const EditionFormatException(
        r'$.question',
        'must be at most ${AppCopy.questionMaxCharacters} characters',
      );
    } else {
      question = rawQuestion;
    }
    final isRetracted = reader.map.containsKey('is_retracted')
        ? reader.boolean('is_retracted')
        : false;
    return SavedStory(
      story: story,
      savedAt: savedAt,
      question: question,
      isRetracted: isRetracted,
    );
  }

  final Story story;
  final DateTime savedAt;
  final String question;
  final bool isRetracted;

  SavedStory copyWith({
    Story? story,
    DateTime? savedAt,
    String? question,
    bool? isRetracted,
  }) => SavedStory(
    story: story ?? this.story,
    savedAt: savedAt ?? this.savedAt,
    question: question ?? this.question,
    isRetracted: isRetracted ?? this.isRetracted,
  );

  Map<String, Object?> toJson() => {
    'story': story.toJson(),
    'saved_at': formatUtcTimestamp(savedAt),
    'question': question,
    'is_retracted': isRetracted,
  };
}

/// Reconciles local [saved] stories against a newly verified [edition].
///
/// Retracted stories stay visible in Saved and Clinic Visit Prep marked with
/// `isRetracted: true` so readers never lose their notes without explanation.
/// Non-retracted stories still appearing in [edition] refresh their snapshot if
/// the edition carries a newer or equal `updatedAt`, preserving [SavedStory.savedAt]
/// and [SavedStory.question].
List<SavedStory> reconcileSavedStories(
  List<SavedStory> saved,
  Edition edition,
) {
  final retracted = edition.retractedIds.toSet();
  final byId = {for (final story in edition.stories) story.id: story};
  return [
    for (final item in saved)
      if (retracted.contains(item.story.id))
        item.isRetracted ? item : item.copyWith(isRetracted: true)
      else if (byId[item.story.id] case final fresh?
          when !item.isRetracted &&
              !fresh.updatedAt.isBefore(item.story.updatedAt))
        item.copyWith(story: fresh)
      else
        item,
  ];
}
