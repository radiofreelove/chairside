import 'package:meta/meta.dart';

import '../model/edition.dart';

/// The app asks for a new edition on resume only after this long.
const refetchAfter = Duration(hours: 3);

/// An edition older than this is shown with a calm notice.
const staleAfter = Duration(hours: 36);

/// The stored marker for the resting card at the end of an edition.
const endOfEditionMarker = 'end';

/// Whether to ask for the edition again when the app comes back.
///
/// A clock that moved backward also asks again.
bool shouldRefetchEdition({
  required DateTime? cachedAt,
  required DateTime now,
}) {
  if (cachedAt == null) return true;
  final age = now.difference(cachedAt);
  return age.isNegative || age > refetchAfter;
}

/// Whether [edition] is late enough to say so.
bool isEditionStale(Edition edition, {required DateTime now}) =>
    now.difference(edition.publishedAt) > staleAfter;

/// The pages of an edition: one per story, then the resting card.
@immutable
final class EditionDeck {
  /// Creates a deck open at the page [index].
  const EditionDeck({required this.storyCount, this.index = 0});

  /// Opens a deck at the page matching [openStoryId], or at the first story.
  ///
  /// Returns the resting card when [openStoryId] is [endOfEditionMarker] and
  /// there is at least one story. Returns the first story when [openStoryId]
  /// is null or is no longer in [storyIds].
  factory EditionDeck.restore(List<String> storyIds, {String? openStoryId}) {
    if (openStoryId == null || storyIds.isEmpty) {
      return EditionDeck(storyCount: storyIds.length);
    }
    if (openStoryId == endOfEditionMarker) {
      return EditionDeck(storyCount: storyIds.length, index: storyIds.length);
    }
    final place = storyIds.indexOf(openStoryId);
    return EditionDeck(
      storyCount: storyIds.length,
      index: place >= 0 ? place : 0,
    );
  }

  /// How many stories there are.
  final int storyCount;

  /// The open page, from 0. The resting card is at [storyCount].
  final int index;

  /// Whether the resting card is open.
  bool get isAtEnd => index >= storyCount;

  /// Whether there is an earlier page.
  bool get canGoBack => index > 0;

  /// The next page. The resting card is the last one.
  EditionDeck next() => isAtEnd ? this : _at(index + 1);

  /// The previous page. The first story has none before it.
  EditionDeck previous() => canGoBack ? _at(index - 1) : this;

  /// The first page.
  EditionDeck toTop() => _at(0);

  /// The deck open at [storyId] inside [storyIds], or unchanged when absent.
  EditionDeck jumpTo(String storyId, List<String> storyIds) {
    final place = storyIds.indexOf(storyId);
    return place >= 0
        ? EditionDeck(storyCount: storyIds.length, index: place)
        : this;
  }

  /// The same place in an edition with a different number of stories.
  EditionDeck withStoryCount(int count) =>
      EditionDeck(storyCount: count, index: index > count ? count : index);

  /// The place to open when the stories change from [before] to [after].
  ///
  /// A reader stays with the open story while it is still there. When a new day
  /// has replaced it, reading starts again from the first story, so nobody
  /// lands in the middle of an edition they have not seen.
  /// When stories were only withdrawn, the page stays where it is.
  EditionDeck follow(List<String> before, List<String> after) {
    final place = index < before.length ? after.indexOf(before[index]) : -1;
    if (place >= 0) return EditionDeck(storyCount: after.length, index: place);
    return after.every(before.contains)
        ? withStoryCount(after.length)
        : EditionDeck(storyCount: after.length);
  }

  /// The stored marker for the open page in [storyIds], or null when empty.
  String? markerFor(List<String> storyIds) {
    if (storyIds.isEmpty) return null;
    if (isAtEnd) return endOfEditionMarker;
    return index < storyIds.length ? storyIds[index] : null;
  }

  EditionDeck _at(int page) => EditionDeck(storyCount: storyCount, index: page);

  @override
  bool operator ==(Object other) =>
      other is EditionDeck &&
      other.storyCount == storyCount &&
      other.index == index;

  @override
  int get hashCode => Object.hash(storyCount, index);
}
