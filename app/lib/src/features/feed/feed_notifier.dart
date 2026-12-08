import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feed_repository.dart';
import 'story.dart';

final feedRepositoryProvider =
    Provider<FeedRepository>((ref) => defaultFeedRepository());

/// Feed state for one session plus locally stored Quiet Nods and clinic saves.
@immutable
class FeedState {
  const FeedState({
    this.stories = const <Story>[],
    this.expandedId,
    this.noddedIds = const <String>{},
    this.savedIds = const <String>{},
    this.loading = true,
    this.isOfflineCache = false,
    this.cachedAt,
    this.isStaleCache = false,
    this.errorMessage,
  });

  final List<Story> stories;
  final String? expandedId;
  final Set<String> noddedIds;
  final Set<String> savedIds;
  final bool loading;
  final bool isOfflineCache;
  final DateTime? cachedAt;
  final bool isStaleCache;
  final String? errorMessage;

  FeedState copyWith({
    List<Story>? stories,
    String? expandedId,
    bool clearExpanded = false,
    Set<String>? noddedIds,
    Set<String>? savedIds,
    bool? loading,
    bool? isOfflineCache,
    DateTime? cachedAt,
    bool clearCachedAt = false,
    bool? isStaleCache,
    String? errorMessage,
    bool clearError = false,
  }) {
    return FeedState(
      stories: stories ?? this.stories,
      expandedId: clearExpanded ? null : (expandedId ?? this.expandedId),
      noddedIds: noddedIds ?? this.noddedIds,
      savedIds: savedIds ?? this.savedIds,
      loading: loading ?? this.loading,
      isOfflineCache: isOfflineCache ?? this.isOfflineCache,
      cachedAt: clearCachedAt ? null : (cachedAt ?? this.cachedAt),
      isStaleCache: isStaleCache ?? this.isStaleCache,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class FeedNotifier extends StateNotifier<FeedState> {
  FeedNotifier(
    this._repository, {
    List<Story>? initialStories,
    String? initialExpandedId,
    Set<String> initialNoddedIds = const <String>{},
    Set<String> initialSavedIds = const <String>{},
    bool restoreLocalMarks = true,
    DateTime Function()? clock,
    this.minRetryFeedbackDuration = const Duration(milliseconds: 350),
  })  : _clock = clock ?? DateTime.now,
        super(
          FeedState(
            stories: initialStories ?? const <Story>[],
            expandedId: initialExpandedId,
            noddedIds: initialNoddedIds,
            savedIds: initialSavedIds,
            loading: initialStories == null,
          ),
        ) {
    if (restoreLocalMarks && initialStories == null) {
      _restoreLocalMarks();
    }
    if (initialStories == null) {
      load();
    }
  }

  static const String noddedIdsKey = 'chairside_nodded_ids_v1';
  static const String savedIdsKey = 'chairside_saved_ids_v1';

  final FeedRepository _repository;
  final DateTime Function() _clock;
  final Duration minRetryFeedbackDuration;
  Future<void>? _inFlightLoad;

  Future<void> _restoreLocalMarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final nodded = prefs.getStringList(noddedIdsKey)?.toSet() ?? <String>{};
      final saved = prefs.getStringList(savedIdsKey)?.toSet() ?? <String>{};
      if (!mounted) return;
      state = state.copyWith(
        noddedIds: <String>{...state.noddedIds, ...nodded},
        savedIds: <String>{...state.savedIds, ...saved},
      );
    } catch (_) {
      // Storage may be unavailable in restricted test/preview contexts.
    }
  }

  Future<void> _persistStringSet(String key, Set<String> values) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sorted = values.toList()..sort();
      await prefs.setStringList(key, sorted);
    } catch (_) {
      // In-memory state stays intact if storage is unavailable.
    }
  }

  Future<void> load({bool isRetry = false}) async {
    final active = _inFlightLoad;
    if (active != null) {
      return active;
    }
    final future = _runLoad(isRetry: isRetry);
    _inFlightLoad = future;
    try {
      await future;
    } finally {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    }
  }

  Future<void> _runLoad({required bool isRetry}) async {
    if (!mounted) return;
    final wasOfflineOrError =
        state.isOfflineCache || state.errorMessage != null;
    final sw = Stopwatch()..start();
    state = state.copyWith(loading: true, clearError: true);
    try {
      final edition = await _repository.loadEdition();
      if (isRetry &&
          wasOfflineOrError &&
          edition.fromCache &&
          minRetryFeedbackDuration > Duration.zero &&
          sw.elapsed < minRetryFeedbackDuration) {
        await Future<void>.delayed(minRetryFeedbackDuration - sw.elapsed);
      }
      if (!mounted) return;
      final cachedAt = edition.fromCache ? edition.cachedAt : null;
      final isStale = edition.fromCache &&
          cachedAt != null &&
          _clock().toUtc().difference(cachedAt.toUtc()) >
              EditionPayload.staleCacheThreshold;
      state = state.copyWith(
        stories: edition.stories,
        loading: false,
        isOfflineCache: edition.fromCache,
        cachedAt: cachedAt,
        clearCachedAt: !edition.fromCache,
        isStaleCache: isStale,
        clearError: true,
      );
    } catch (error) {
      if (isRetry &&
          minRetryFeedbackDuration > Duration.zero &&
          sw.elapsed < minRetryFeedbackDuration) {
        await Future<void>.delayed(minRetryFeedbackDuration - sw.elapsed);
      }
      if (!mounted) return;
      final message = error is FeedUnavailableException
          ? error.message
          : 'Unable to load the latest edition right now. Check your connection and try again.';
      if (state.stories.isNotEmpty) {
        final isStale = state.cachedAt != null &&
            _clock().toUtc().difference(state.cachedAt!.toUtc()) >
                EditionPayload.staleCacheThreshold;
        state = state.copyWith(
          loading: false,
          isOfflineCache: true,
          isStaleCache: isStale,
          clearError: true,
        );
      } else {
        state = state.copyWith(
          loading: false,
          isOfflineCache: false,
          clearCachedAt: true,
          isStaleCache: false,
          errorMessage: message,
        );
      }
    }
  }

  Future<void> refresh() => load(isRetry: true);

  /// A card header has one tap target that expands or collapses study notes.
  void toggleExpanded(String storyId) {
    if (state.expandedId == storyId) {
      state = state.copyWith(clearExpanded: true);
    } else {
      state = state.copyWith(expandedId: storyId);
    }
  }

  /// Collapses any currently expanded Layer 2 card (e.g. on filter change).
  void collapseExpanded() {
    if (state.expandedId != null) {
      state = state.copyWith(clearExpanded: true);
    }
  }

  /// Toggles a private, local-only Quiet Nod persisted in SharedPreferences.
  /// Makes zero network RPC calls and never fabricates nod counts.
  void toggleNod(String storyId) {
    final next = <String>{...state.noddedIds};
    if (next.contains(storyId)) {
      next.remove(storyId);
    } else {
      next.add(storyId);
    }
    state = state.copyWith(noddedIds: next);
    _persistStringSet(noddedIdsKey, next);
  }

  /// Toggles a private, local-only "Save for my oncologist" bookmark.
  void toggleSaved(String storyId) {
    final next = <String>{...state.savedIds};
    if (next.contains(storyId)) {
      next.remove(storyId);
    } else {
      next.add(storyId);
    }
    state = state.copyWith(savedIds: next);
    _persistStringSet(savedIdsKey, next);
  }
}

final feedProvider = StateNotifierProvider<FeedNotifier, FeedState>((ref) {
  return FeedNotifier(ref.watch(feedRepositoryProvider));
});
