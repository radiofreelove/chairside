import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../clinic_prep/clinic_visit_prep.dart';
import 'feed_repository.dart';
import 'story.dart';

final feedRepositoryProvider =
    Provider<FeedRepository>((ref) => defaultFeedRepository());

/// Feed state for one session plus locally stored Quiet Nods, Clinic Visit
/// Prep snapshots, private oncologist questions, and inactive-story flags.
@immutable
class FeedState {
  const FeedState({
    this.stories = const <Story>[],
    this.expandedId,
    this.noddedIds = const <String>{},
    this.savedIds = const <String>{},
    this.savedSnapshots = const <String, SavedStoryEntry>{},
    this.inactiveSavedIds = const <String>{},
    this.generalVisitQuestion = '',
    this.editionDate = '',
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
  final Map<String, SavedStoryEntry> savedSnapshots;
  final Set<String> inactiveSavedIds;
  final String generalVisitQuestion;
  final String editionDate;
  final bool loading;
  final bool isOfflineCache;
  final DateTime? cachedAt;
  final bool isStaleCache;
  final String? errorMessage;

  /// Saved stories ordered with active live stories first, followed by locally
  /// retained snapshots that aged past the rolling window or became inactive.
  List<Story> get resolvedSavedStories {
    if (savedIds.isEmpty && savedSnapshots.isEmpty) {
      return const <Story>[];
    }
    final liveSaved = <Story>[];
    final seen = <String>{};
    for (final story in stories) {
      if (savedIds.contains(story.id) || savedSnapshots.containsKey(story.id)) {
        liveSaved.add(story);
        seen.add(story.id);
      }
    }

    final retainedEntries = savedSnapshots.entries
        .where(
          (entry) =>
              !seen.contains(entry.key) &&
              (savedIds.isEmpty || savedIds.contains(entry.key)),
        )
        .toList()
      ..sort((a, b) {
        final aDate = a.value.savedAt ?? a.value.story.displayDate;
        final bDate = b.value.savedAt ?? b.value.story.displayDate;
        if (aDate == null && bDate == null) return a.key.compareTo(b.key);
        if (aDate == null) return 1;
        if (bDate == null) return -1;
        return bDate.compareTo(aDate);
      });

    return List<Story>.unmodifiable(<Story>[
      ...liveSaved,
      for (final entry in retainedEntries) entry.value.story,
    ]);
  }

  int get resolvedSavedCount {
    final resolved = resolvedSavedStories.length;
    return resolved > 0 ? resolved : savedIds.length;
  }

  String? questionFor(String storyId) {
    final q = savedSnapshots[storyId]?.question.trim();
    return (q == null || q.isEmpty) ? null : q;
  }

  bool isInactiveSaved(String storyId) => inactiveSavedIds.contains(storyId);

  String? get formattedEditionDate {
    final direct = Story.formatIsoDate(editionDate);
    if (direct != null) return direct;
    if (stories.isNotEmpty) {
      final first = stories.first;
      final fromStoryEdition = Story.formatIsoDate(first.editionDate);
      if (fromStoryEdition != null) return fromStoryEdition;
      if (first.publishedAt != null) {
        return Story.formatCalendarDate(first.publishedAt!);
      }
      if (first.sourcePublishedAt != null) {
        return Story.formatCalendarDate(first.sourcePublishedAt!);
      }
    }
    return null;
  }

  FeedState copyWith({
    List<Story>? stories,
    String? expandedId,
    bool clearExpanded = false,
    Set<String>? noddedIds,
    Set<String>? savedIds,
    Map<String, SavedStoryEntry>? savedSnapshots,
    Set<String>? inactiveSavedIds,
    String? generalVisitQuestion,
    String? editionDate,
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
      savedSnapshots: savedSnapshots ?? this.savedSnapshots,
      inactiveSavedIds: inactiveSavedIds ?? this.inactiveSavedIds,
      generalVisitQuestion: generalVisitQuestion ?? this.generalVisitQuestion,
      editionDate: editionDate ?? this.editionDate,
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
    String? initialEditionDate,
    String? initialExpandedId,
    Set<String> initialNoddedIds = const <String>{},
    Set<String> initialSavedIds = const <String>{},
    Map<String, SavedStoryEntry> initialSavedSnapshots =
        const <String, SavedStoryEntry>{},
    String initialGeneralVisitQuestion = '',
    bool restoreLocalMarks = true,
    DateTime Function()? clock,
    this.minRetryFeedbackDuration = const Duration(milliseconds: 350),
  })  : _clock = clock ?? DateTime.now,
        super(
          _buildInitialState(
            initialStories: initialStories,
            initialEditionDate: initialEditionDate,
            initialExpandedId: initialExpandedId,
            initialNoddedIds: initialNoddedIds,
            initialSavedIds: initialSavedIds,
            initialSavedSnapshots: initialSavedSnapshots,
            initialGeneralVisitQuestion: initialGeneralVisitQuestion,
          ),
        ) {
    if (initialStories != null && initialStories.isNotEmpty) {
      _hasLiveFeedCheck = true;
    }
    if (restoreLocalMarks && initialStories == null) {
      _restoreLocalMarks();
    }
    if (initialStories == null) {
      load();
    }
  }

  static const String noddedIdsKey = 'chairside_nodded_ids_v1';
  static const String savedIdsKey = 'chairside_saved_ids_v1';
  static const String savedSnapshotsKey = 'chairside_saved_snapshots_v1';
  static const String generalVisitNoteKey = 'chairside_visit_note_v1';

  final FeedRepository _repository;
  final DateTime Function() _clock;
  final Duration minRetryFeedbackDuration;
  Future<void>? _inFlightLoad;
  bool _hasLiveFeedCheck = false;

  static FeedState _buildInitialState({
    required List<Story>? initialStories,
    required String? initialEditionDate,
    required String? initialExpandedId,
    required Set<String> initialNoddedIds,
    required Set<String> initialSavedIds,
    required Map<String, SavedStoryEntry> initialSavedSnapshots,
    required String initialGeneralVisitQuestion,
  }) {
    final stories = initialStories ?? const <Story>[];
    final combinedSavedIds = <String>{
      ...initialSavedIds,
      ...initialSavedSnapshots.keys,
    };
    final reconciled = _reconcileMaps(
      liveStories: stories,
      canFlagInactive: stories.isNotEmpty,
      savedIds: combinedSavedIds,
      currentSnapshots: initialSavedSnapshots,
    );
    final inferredEditionDate = initialEditionDate ??
        (stories.isNotEmpty
            ? (stories.first.editionDate ??
                stories.first.publishedAt?.toUtc().toIso8601String() ??
                '')
            : '');

    return FeedState(
      stories: stories,
      expandedId: initialExpandedId,
      noddedIds: Set<String>.unmodifiable(initialNoddedIds),
      savedIds: Set<String>.unmodifiable(combinedSavedIds),
      savedSnapshots: reconciled.snapshots,
      inactiveSavedIds: reconciled.inactiveIds,
      generalVisitQuestion:
          SavedStoryEntry.clampQuestion(initialGeneralVisitQuestion),
      editionDate: inferredEditionDate,
      loading: initialStories == null,
    );
  }

  static ({
    Map<String, SavedStoryEntry> snapshots,
    Set<String> inactiveIds,
    bool changedSnapshots,
  }) _reconcileMaps({
    required List<Story> liveStories,
    required bool canFlagInactive,
    required Set<String> savedIds,
    required Map<String, SavedStoryEntry> currentSnapshots,
  }) {
    final liveById = <String, Story>{
      for (final story in liveStories) story.id: story,
    };
    final nextSnapshots = <String, SavedStoryEntry>{...currentSnapshots};
    final nextInactive = <String>{};
    var changedSnapshots = false;

    for (final id in <String>{...savedIds, ...currentSnapshots.keys}) {
      final live = liveById[id];
      final existing = nextSnapshots[id];
      if (live != null) {
        if (existing == null) {
          nextSnapshots[id] = SavedStoryEntry(story: live);
          changedSnapshots = true;
        } else if (existing.story != live) {
          nextSnapshots[id] = existing.copyWith(story: live);
          changedSnapshots = true;
        }
      } else if (canFlagInactive && savedIds.contains(id)) {
        nextInactive.add(id);
      }
    }

    return (
      snapshots: Map<String, SavedStoryEntry>.unmodifiable(nextSnapshots),
      inactiveIds: Set<String>.unmodifiable(nextInactive),
      changedSnapshots: changedSnapshots,
    );
  }

  Future<void> _restoreLocalMarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final nodded = prefs.getStringList(noddedIdsKey)?.toSet() ?? <String>{};
      final saved = prefs.getStringList(savedIdsKey)?.toSet() ?? <String>{};
      final restoredSnapshots = _decodeSnapshots(
        prefs.getString(savedSnapshotsKey),
      );
      final restoredGeneralNote = SavedStoryEntry.clampQuestion(
        prefs.getString(generalVisitNoteKey) ?? '',
      );
      if (!mounted) return;

      final mergedSavedIds = <String>{
        ...state.savedIds,
        ...saved,
        ...restoredSnapshots.keys,
      };
      final mergedSnapshots = <String, SavedStoryEntry>{
        ...restoredSnapshots,
        ...state.savedSnapshots,
      };

      final reconciled = _reconcileMaps(
        liveStories: state.stories,
        canFlagInactive: _hasLiveFeedCheck && !state.isOfflineCache,
        savedIds: mergedSavedIds,
        currentSnapshots: mergedSnapshots,
      );

      final effectiveGeneralNote = state.generalVisitQuestion.isNotEmpty
          ? state.generalVisitQuestion
          : restoredGeneralNote;

      state = state.copyWith(
        noddedIds: Set<String>.unmodifiable(<String>{
          ...state.noddedIds,
          ...nodded,
        }),
        savedIds: Set<String>.unmodifiable(mergedSavedIds),
        savedSnapshots: reconciled.snapshots,
        inactiveSavedIds: reconciled.inactiveIds,
        generalVisitQuestion: effectiveGeneralNote,
      );

      if (reconciled.changedSnapshots) {
        _persistSnapshots(reconciled.snapshots);
      }
    } catch (_) {
      // Storage may be unavailable in restricted test/preview contexts.
    }
  }

  static Map<String, SavedStoryEntry> _decodeSnapshots(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const <String, SavedStoryEntry>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const <String, SavedStoryEntry>{};
      }
      final parsed = <String, SavedStoryEntry>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map<String, dynamic>) continue;
        try {
          parsed[entry.key] = SavedStoryEntry.fromJson(value);
        } catch (_) {
          // Skip malformed individual snapshot rows safely.
        }
      }
      return parsed;
    } catch (_) {
      return const <String, SavedStoryEntry>{};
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

  Future<void> _persistSnapshots(
    Map<String, SavedStoryEntry> snapshots,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = <String, dynamic>{
        for (final entry in snapshots.entries) entry.key: entry.value.toJson(),
      };
      await prefs.setString(savedSnapshotsKey, jsonEncode(encoded));
    } catch (_) {
      // In-memory state stays intact if storage is unavailable.
    }
  }

  Future<void> _persistGeneralNote(String note) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (note.isEmpty) {
        await prefs.remove(generalVisitNoteKey);
      } else {
        await prefs.setString(generalVisitNoteKey, note);
      }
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

      if (!edition.fromCache) {
        _hasLiveFeedCheck = true;
      }

      final reconciled = _reconcileMaps(
        liveStories: edition.stories,
        canFlagInactive: !edition.fromCache,
        savedIds: state.savedIds,
        currentSnapshots: state.savedSnapshots,
      );

      state = state.copyWith(
        stories: edition.stories,
        editionDate: edition.editionDate,
        savedSnapshots: reconciled.snapshots,
        inactiveSavedIds: reconciled.inactiveIds,
        loading: false,
        isOfflineCache: edition.fromCache,
        cachedAt: cachedAt,
        clearCachedAt: !edition.fromCache,
        isStaleCache: isStale,
        clearError: true,
      );

      if (reconciled.changedSnapshots) {
        _persistSnapshots(reconciled.snapshots);
      }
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
    state = state.copyWith(noddedIds: Set<String>.unmodifiable(next));
    _persistStringSet(noddedIdsKey, next);
  }

  /// Toggles a private, local-only "Save for my oncologist" bookmark and retains
  /// a full local JSON snapshot of the [Story] so saved cards never disappear
  /// past the 360-story rolling feed window.
  void toggleSaved(String storyId) {
    final nextSavedIds = <String>{...state.savedIds};
    final nextSnapshots = <String, SavedStoryEntry>{...state.savedSnapshots};
    final nextInactive = <String>{...state.inactiveSavedIds};

    if (nextSavedIds.contains(storyId)) {
      nextSavedIds.remove(storyId);
      nextSnapshots.remove(storyId);
      nextInactive.remove(storyId);
    } else {
      nextSavedIds.add(storyId);
      final liveStory = _findStoryById(storyId);
      if (liveStory != null) {
        final existing = nextSnapshots[storyId];
        nextSnapshots[storyId] = SavedStoryEntry(
          story: liveStory,
          question: existing?.question ?? '',
          savedAt: existing?.savedAt ?? _clock().toUtc(),
        );
      }
    }

    state = state.copyWith(
      savedIds: Set<String>.unmodifiable(nextSavedIds),
      savedSnapshots: Map<String, SavedStoryEntry>.unmodifiable(nextSnapshots),
      inactiveSavedIds: Set<String>.unmodifiable(nextInactive),
    );
    _persistStringSet(savedIdsKey, nextSavedIds);
    _persistSnapshots(nextSnapshots);
  }

  /// Saves or clears a local private "Question for my oncologist" (max 280 chars)
  /// attached to [story]. Adding a non-empty question also saves the story.
  void setStoryQuestion(Story story, String rawQuestion) {
    final clamped = SavedStoryEntry.clampQuestion(rawQuestion);
    final nextSavedIds = <String>{...state.savedIds};
    final nextSnapshots = <String, SavedStoryEntry>{...state.savedSnapshots};
    final nextInactive = <String>{...state.inactiveSavedIds};

    final existing = nextSnapshots[story.id];
    if (clamped.isNotEmpty) {
      nextSavedIds.add(story.id);
      nextSnapshots[story.id] = SavedStoryEntry(
        story: existing?.story ?? story,
        question: clamped,
        savedAt: existing?.savedAt ?? _clock().toUtc(),
      );
      if (_hasLiveFeedCheck &&
          !state.isOfflineCache &&
          !state.stories.any((s) => s.id == story.id)) {
        nextInactive.add(story.id);
      }
    } else if (existing != null) {
      nextSnapshots[story.id] = existing.copyWith(question: '');
    } else if (nextSavedIds.contains(story.id)) {
      nextSnapshots[story.id] = SavedStoryEntry(
        story: story,
        question: '',
        savedAt: _clock().toUtc(),
      );
    }

    state = state.copyWith(
      savedIds: Set<String>.unmodifiable(nextSavedIds),
      savedSnapshots: Map<String, SavedStoryEntry>.unmodifiable(nextSnapshots),
      inactiveSavedIds: Set<String>.unmodifiable(nextInactive),
    );
    _persistStringSet(savedIdsKey, nextSavedIds);
    _persistSnapshots(nextSnapshots);
  }

  /// Updates the general local-only "Question for my oncologist" note at the
  /// top of the Saved Clinic Visit Prep view (max 280 chars).
  void setGeneralVisitQuestion(String rawQuestion) {
    final clamped = SavedStoryEntry.clampQuestion(rawQuestion);
    state = state.copyWith(generalVisitQuestion: clamped);
    _persistGeneralNote(clamped);
  }

  Story? _findStoryById(String storyId) {
    for (final story in state.stories) {
      if (story.id == storyId) return story;
    }
    return state.savedSnapshots[storyId]?.story;
  }
}

final feedProvider = StateNotifierProvider<FeedNotifier, FeedState>((ref) {
  return FeedNotifier(ref.watch(feedRepositoryProvider));
});
