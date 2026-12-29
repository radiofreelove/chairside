import '../models/content_models.dart';

/// Active reading view inside the canonical Chairside state machine.
enum ChairsideView {
  /// Active signed edition view (`Today`).
  activeEdition,

  /// Locally saved stories view (`Saved` / `Prep`).
  saved,
}

/// Dock handedness preference in the `Comfort` utility sheet.
enum DockHandedness {
  /// Bottom/side dock aligned to the right thumb zone.
  right,

  /// Bottom/side dock aligned to the left thumb zone.
  left,
}

/// Local comfort and display preferences stored strictly on device.
final class ComfortSettings {
  /// Creates comfort settings.
  const ComfortSettings({
    this.paletteId = 'daylight',
    this.comfortScale = 1.0,
    this.dockHandedness = DockHandedness.right,
  });

  /// Selected palette ID (`daylight`, `evening`, `daylight_high_contrast`, `evening_high_contrast`).
  final String paletteId;

  /// Comfort text scale multiplier (`1.0`, `1.2`, or `1.4`).
  final double comfortScale;

  /// Left or right thumb alignment preference.
  final DockHandedness dockHandedness;

  /// Returns a modified copy.
  ComfortSettings copyWith({
    String? paletteId,
    double? comfortScale,
    DockHandedness? dockHandedness,
  }) => ComfortSettings(
    paletteId: paletteId ?? this.paletteId,
    comfortScale: comfortScale ?? this.comfortScale,
    dockHandedness: dockHandedness ?? this.dockHandedness,
  );
}

/// Private daily bandwidth cap (`max 2` urgent, `1` delegate, `1` leave undone).
final class TwoThingsTriage {
  /// Creates a triage plan.
  const TwoThingsTriage({
    this.urgentItems = const [],
    this.delegateItem = '',
    this.leaveUndoneItem = '',
  });

  /// Maximum two urgent tasks.
  final List<String> urgentItems;

  /// Single delegated task.
  final String delegateItem;

  /// Single task given permission to leave undone today.
  final String leaveUndoneItem;
}

/// Immutable on-device state managed solely by [ChairsideStateMachine].
final class ChairsideState {
  /// Creates a canonical client state snapshot.
  const ChairsideState({
    this.lens = PerspectiveLens.bothChairs,
    this.activeTopicFilter,
    this.includeKidsPrograms = false,
    this.activeView = ChairsideView.activeEdition,
    this.focusedStoryId,
    this.activeEditionStoryIds = const [],
    this.savedStoryIds = const {},
    this.savedLifelineIds = const {},
    this.retractedStoryIds = const {},
    this.quietNods = const [],
    this.questions = const [],
    this.visitNotes = '',
    this.triage = const TwoThingsTriage(),
    this.tokenValues = const {
      'Name': '',
      'Partner': '',
      'Helper': '',
      'Day': 'Tuesday',
    },
    this.comfort = const ComfortSettings(),
  });

  /// Maximum Unicode scalar values allowed in one private oncologist question.
  static const int maxQuestionRunes = 280;

  /// Maximum stored quiet nod IDs (FIFO eviction past this count).
  static const int maxQuietNods = 500;

  /// Maximum urgent items allowed in Two Things Today.
  static const int maxUrgentItems = 2;

  /// Active local perspective lens (`both_chairs` by default).
  final PerspectiveLens lens;

  /// Optional topic tag filter inside the active edition.
  final String? activeTopicFilter;

  /// Whether `kids_only` lifelines are visible (`false` by default).
  final bool includeKidsPrograms;

  /// Whether the reader is currently viewing the active edition or saved archive.
  final ChairsideView activeView;

  /// Currently focused story ID, if any.
  final String? focusedStoryId;

  /// Story IDs present in the active edition.
  final List<String> activeEditionStoryIds;

  /// Saved story IDs (may include IDs from older editions).
  final Set<String> savedStoryIds;

  /// Saved lifeline IDs.
  final Set<String> savedLifelineIds;

  /// Retracted story IDs whose audio playback must stay blocked.
  final Set<String> retractedStoryIds;

  /// Ordered quiet nod IDs capped at [maxQuietNods].
  final List<String> quietNods;

  /// Private oncologist questions (`<= 280` Unicode scalar values each).
  final List<String> questions;

  /// Private local visit notes.
  final String visitNotes;

  /// Private Two Things Today bandwidth triage.
  final TwoThingsTriage triage;

  /// Local `[Name]`, `[Partner]`, `[Helper]`, `[Day]` substitutions for boundary scripts.
  final Map<String, String> tokenValues;

  /// Local comfort settings.
  final ComfortSettings comfort;

  /// Returns a modified copy of this state.
  ChairsideState copyWith({
    PerspectiveLens? lens,
    String? activeTopicFilter,
    bool clearTopicFilter = false,
    bool? includeKidsPrograms,
    ChairsideView? activeView,
    String? focusedStoryId,
    bool clearFocusedStory = false,
    List<String>? activeEditionStoryIds,
    Set<String>? savedStoryIds,
    Set<String>? savedLifelineIds,
    Set<String>? retractedStoryIds,
    List<String>? quietNods,
    List<String>? questions,
    String? visitNotes,
    TwoThingsTriage? triage,
    Map<String, String>? tokenValues,
    ComfortSettings? comfort,
  }) => ChairsideState(
    lens: lens ?? this.lens,
    activeTopicFilter: clearTopicFilter
        ? null
        : (activeTopicFilter ?? this.activeTopicFilter),
    includeKidsPrograms: includeKidsPrograms ?? this.includeKidsPrograms,
    activeView: activeView ?? this.activeView,
    focusedStoryId: clearFocusedStory
        ? null
        : (focusedStoryId ?? this.focusedStoryId),
    activeEditionStoryIds: activeEditionStoryIds ?? this.activeEditionStoryIds,
    savedStoryIds: savedStoryIds ?? this.savedStoryIds,
    savedLifelineIds: savedLifelineIds ?? this.savedLifelineIds,
    retractedStoryIds: retractedStoryIds ?? this.retractedStoryIds,
    quietNods: quietNods ?? this.quietNods,
    questions: questions ?? this.questions,
    visitNotes: visitNotes ?? this.visitNotes,
    triage: triage ?? this.triage,
    tokenValues: tokenValues ?? this.tokenValues,
    comfort: comfort ?? this.comfort,
  );
}

/// Single canonical state machine governing navigation, filters, caps, and safety.
final class ChairsideStateMachine {
  /// Creates a canonical Chairside state machine.
  const ChairsideStateMachine();

  /// Updates the local perspective lens without hiding any story.
  ChairsideState selectLens(ChairsideState state, PerspectiveLens lens) {
    return state.copyWith(lens: lens);
  }

  /// Sets or clears the active topic tag filter.
  ChairsideState setTopicFilter(ChairsideState state, String? tag) {
    if (tag == null || tag.trim().isEmpty) {
      return state.copyWith(clearTopicFilter: true);
    }
    return state.copyWith(activeTopicFilter: tag.trim());
  }

  /// Updates the opt-in `Include programs for kids in the house` switch.
  ChairsideState setIncludeKidsPrograms(ChairsideState state, bool enabled) {
    return state.copyWith(includeKidsPrograms: enabled);
  }

  /// Canonical jump-to-story transition.
  ///
  /// Jumping to a story in the active edition clears any active topic filter
  /// while staying in the active edition. Jumping to a saved story from an
  /// older edition switches to [ChairsideView.saved] and keeps the filter.
  ChairsideState jumpToStory(ChairsideState state, String storyId) {
    if (state.activeEditionStoryIds.contains(storyId)) {
      return state.copyWith(
        activeView: ChairsideView.activeEdition,
        clearTopicFilter: true,
        focusedStoryId: storyId,
      );
    }
    if (state.savedStoryIds.contains(storyId)) {
      return state.copyWith(
        activeView: ChairsideView.saved,
        focusedStoryId: storyId,
      );
    }
    return state;
  }

  /// Reorders [stories] according to [lens] without removing any story.
  List<ResearchStory> orderStoriesForLens(
    List<ResearchStory> stories,
    PerspectiveLens lens,
  ) {
    final copy = List<ResearchStory>.of(stories);
    if (lens == PerspectiveLens.bothChairs) return copy;
    copy.sort((a, b) {
      int score(ResearchStory s) {
        if (lens == PerspectiveLens.besideSomeone) {
          return (s.caregiverRelevant ? 2 : 0) + (s.supportiveCare ? 1 : 0);
        }
        return (!s.supportiveCare ? 2 : 0) +
            (s.evidenceStage.stepIndex >= 3 ? 1 : 0);
      }

      return score(b).compareTo(score(a));
    });
    return copy;
  }

  /// Filters [lifelines] by optional [category] and the kids-in-the-house switch.
  List<LifelineProgram> filterLifelines(
    ChairsideState state,
    List<LifelineProgram> lifelines, {
    String category = 'all',
  }) {
    return lifelines
        .where((item) {
          if (category != 'kids_at_home' &&
              item.kidsOnly &&
              !state.includeKidsPrograms) {
            return false;
          }
          if (category != 'all' && item.category != category) return false;
          return true;
        })
        .toList(growable: false);
  }

  /// Toggles a story ID in [ChairsideState.savedStoryIds].
  ChairsideState toggleSavedStory(ChairsideState state, String storyId) {
    final next = Set<String>.of(state.savedStoryIds);
    if (!next.add(storyId)) {
      next.remove(storyId);
    }
    return state.copyWith(savedStoryIds: next);
  }

  /// Toggles a lifeline ID in [ChairsideState.savedLifelineIds].
  ChairsideState toggleSavedLifeline(ChairsideState state, String lifelineId) {
    final next = Set<String>.of(state.savedLifelineIds);
    if (!next.add(lifelineId)) {
      next.remove(lifelineId);
    }
    return state.copyWith(savedLifelineIds: next);
  }

  /// Records a quiet nod ID, evicting the oldest entries past 500 IDs.
  ChairsideState recordQuietNod(ChairsideState state, String itemId) {
    final next = List<String>.of(state.quietNods);
    next.remove(itemId);
    next.add(itemId);
    if (next.length > ChairsideState.maxQuietNods) {
      next.removeRange(0, next.length - ChairsideState.maxQuietNods);
    }
    return state.copyWith(quietNods: next);
  }

  /// Adds a private oncologist question, clamping or rejecting past 280 runes.
  ChairsideState addQuestion(ChairsideState state, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return state;
    if (trimmed.runes.length > ChairsideState.maxQuestionRunes) {
      throw ArgumentError.value(
        trimmed.runes.length,
        'text',
        'Question exceeds ${ChairsideState.maxQuestionRunes} Unicode scalar values.',
      );
    }
    return state.copyWith(questions: [...state.questions, trimmed]);
  }

  /// Removes the question at [index] if in bounds.
  ChairsideState removeQuestionAt(ChairsideState state, int index) {
    if (index < 0 || index >= state.questions.length) return state;
    final next = List<String>.of(state.questions)..removeAt(index);
    return state.copyWith(questions: next);
  }

  /// Updates the Two Things Today triage while enforcing at most 2 urgent tasks.
  ChairsideState updateTriage(ChairsideState state, TwoThingsTriage triage) {
    if (triage.urgentItems.length > ChairsideState.maxUrgentItems) {
      throw ArgumentError.value(
        triage.urgentItems.length,
        'urgentItems',
        'At most ${ChairsideState.maxUrgentItems} urgent items are permitted.',
      );
    }
    return state.copyWith(triage: triage);
  }

  /// Updates a single allowed boundary script token (`Name`, `Partner`, `Helper`, or `Day`).
  ChairsideState updateScriptToken(
    ChairsideState state,
    String key,
    String value,
  ) {
    const allowed = {'Name', 'Partner', 'Helper', 'Day'};
    if (!allowed.contains(key)) {
      throw ArgumentError.value(key, 'key', 'Unsupported script token.');
    }
    return state.copyWith(
      tokenValues: {...state.tokenValues, key: value.trim()},
    );
  }

  /// Interpolates `[Name]`, `[Partner]`, `[Helper]`, and `[Day]` locally into [template].
  String interpolateScript(ChairsideState state, String template) {
    var result = template;
    for (final key in const ['Name', 'Partner', 'Helper', 'Day']) {
      final raw = state.tokenValues[key]?.trim();
      final fallback = switch (key) {
        'Name' => '[Name]',
        'Partner' => '[Partner]',
        'Helper' => '[Helper]',
        _ => 'Tuesday',
      };
      result = result.replaceAll(
        '[$key]',
        (raw == null || raw.isEmpty) ? fallback : raw,
      );
    }
    return result;
  }

  /// Returns whether audio playback for [storyId] is allowed.
  bool canPlayStoryAudio(ChairsideState state, String storyId) {
    return !state.retractedStoryIds.contains(storyId);
  }

  /// Filters an audio queue so retracted saved stories can never play.
  List<String> filterPlayableAudioQueue(
    ChairsideState state,
    List<String> requestedIds,
  ) {
    return requestedIds
        .where((id) => canPlayStoryAudio(state, id))
        .toList(growable: false);
  }

  /// Updates local comfort settings (palette, scale, or handedness).
  ChairsideState updateComfort(ChairsideState state, ComfortSettings comfort) {
    const allowedScales = <double>[1.0, 1.2, 1.4];
    final normalizedScale = allowedScales.contains(comfort.comfortScale)
        ? comfort.comfortScale
        : 1.0;
    return state.copyWith(
      comfort: comfort.copyWith(comfortScale: normalizedScale),
    );
  }
}
