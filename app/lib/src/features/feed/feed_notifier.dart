import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'feed_repository.dart';
import 'story.dart';

final feedRepositoryProvider =
    Provider<FeedRepository>((ref) => defaultFeedRepository());

/// Feed state for one finite session.
class FeedState {
  const FeedState({
    this.stories = const <Story>[],
    this.expandedId,
    this.noddedIds = const <String>{},
    this.loading = true,
  });

  final List<Story> stories;
  final String? expandedId;
  final Set<String> noddedIds;
  final bool loading;

  FeedState copyWith({
    List<Story>? stories,
    String? expandedId,
    bool clearExpanded = false,
    Set<String>? noddedIds,
    bool? loading,
  }) {
    return FeedState(
      stories: stories ?? this.stories,
      expandedId: clearExpanded ? null : (expandedId ?? this.expandedId),
      noddedIds: noddedIds ?? this.noddedIds,
      loading: loading ?? this.loading,
    );
  }
}

class FeedNotifier extends StateNotifier<FeedState> {
  FeedNotifier(this._repository, {List<Story>? initialStories})
      : super(FeedState(
          stories: initialStories ?? const <Story>[],
          loading: initialStories == null,
        )) {
    if (initialStories == null) {
      load();
    }
  }

  final FeedRepository _repository;

  Future<void> load() async {
    final edition = await _repository.loadEdition();
    if (!mounted) return;
    state = state.copyWith(stories: edition.stories, loading: false);
  }

  /// A card has one full-surface tap target that expands or collapses it.
  void toggleExpanded(String storyId) {
    if (state.expandedId == storyId) {
      state = state.copyWith(clearExpanded: true);
    } else {
      state = state.copyWith(expandedId: storyId);
    }
  }

  /// One quiet nod per story per session on this device.
  void sendNod(String storyId) {
    if (state.noddedIds.contains(storyId)) return;
    final updated = state.stories
        .map((s) => s.id == storyId ? s.copyWith(nodCount: s.nodCount + 1) : s)
        .toList();
    state = state.copyWith(
      stories: updated,
      noddedIds: <String>{...state.noddedIds, storyId},
    );
  }
}

final feedProvider = StateNotifierProvider<FeedNotifier, FeedState>((ref) {
  return FeedNotifier(ref.watch(feedRepositoryProvider));
});
