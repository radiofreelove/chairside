import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../crypto/edition_verifier.dart';
import '../design/design_tokens.dart';
import '../enums/wire_enums.dart';
import '../model/calendar_date.dart';
import '../model/edition.dart';
import '../model/edition_format_exception.dart';
import '../model/json_object.dart';
import '../model/story.dart';
import '../model/wire_patterns.dart';
import 'edition_deck.dart';

/// The light or dark look that the reader chose.
enum ReaderLook {
  /// Follow the device.
  match('match'),

  /// Always light.
  daylight('daylight'),

  /// Always dark.
  evening('evening');

  const ReaderLook(this.wire);

  /// The stored value.
  final String wire;
}

/// The side of the screen where the reader's thumb rests.
enum ThumbSide {
  /// The main button sits on the right.
  right('right'),

  /// The main button sits on the left.
  left('left');

  const ThumbSide(this.wire);

  /// The stored value.
  final String wire;
}

/// How the reader likes to read. Kept only on the device.
@immutable
final class ComfortPreferences {
  /// Creates comfort preferences. The defaults follow the device.
  const ComfortPreferences({
    this.look = ReaderLook.match,
    this.textSize = ComfortSize.standard,
    this.thumbSide = ThumbSide.right,
  });

  /// Light, dark, or the same as the device.
  final ReaderLook look;

  /// An extra step of text size on top of the device's own.
  final ComfortSize textSize;

  /// Where the main button sits.
  final ThumbSide thumbSide;

  /// Whether to draw the evening look.
  bool isDark({required bool deviceIsDark}) => switch (look) {
    ReaderLook.match => deviceIsDark,
    ReaderLook.daylight => false,
    ReaderLook.evening => true,
  };

  /// A copy with some choices changed.
  ComfortPreferences copyWith({
    ReaderLook? look,
    ComfortSize? textSize,
    ThumbSide? thumbSide,
  }) => ComfortPreferences(
    look: look ?? this.look,
    textSize: textSize ?? this.textSize,
    thumbSide: thumbSide ?? this.thumbSide,
  );

  /// The stored form.
  Map<String, Object?> toJson() => {
    'look': look.wire,
    'text_size': textSize.wire,
    'thumb_side': thumbSide.wire,
  };

  @override
  bool operator ==(Object other) =>
      other is ComfortPreferences &&
      other.look == look &&
      other.textSize == textSize &&
      other.thumbSide == thumbSide;

  @override
  int get hashCode => Object.hash(look, textSize, thumbSide);
}

/// Which stories the reader wants to see.
@immutable
final class StoryFilter {
  /// Creates a filter. The default shows every story.
  const StoryFilter({this.topics = const {}, this.savedOnly = false});

  /// The chosen topics. None means every topic.
  final Set<CancerTag> topics;

  /// Whether to show the reader's saved stories instead of the edition.
  final bool savedOnly;

  /// Whether nothing is held back.
  bool get isEverything => topics.isEmpty && !savedOnly;
}

/// A story that the reader saved, copied in full so it stays readable after
/// its edition is gone.
@immutable
final class SavedStory {
  /// Creates a saved story.
  const SavedStory({
    required this.story,
    required this.savedOn,
    this.question = '',
    this.isRetracted = false,
  });

  /// Reads the stored form.
  factory SavedStory.fromJson(JsonObject json) => SavedStory(
    story: Story.fromJson(json.object('story').raw, path: json.pathOf('story')),
    savedOn: json.date('saved_on'),
    question: json.optionalText('question') ?? '',
    isRetracted: json.flag('is_retracted'),
  );

  /// The full story.
  final Story story;

  /// The day the reader saved it.
  final CalendarDate savedOn;

  /// The reader's private question, or an empty string.
  final String question;

  /// Whether a later edition withdrew the story.
  final bool isRetracted;

  /// A copy with some parts changed.
  SavedStory copyWith({Story? story, String? question, bool? isRetracted}) =>
      SavedStory(
        story: story ?? this.story,
        savedOn: savedOn,
        question: question ?? this.question,
        isRetracted: isRetracted ?? this.isRetracted,
      );

  /// The stored form.
  Map<String, Object?> toJson() => {
    'story': story.toJson(),
    'saved_on': savedOn.toString(),
    'question': question.isEmpty ? null : question,
    'is_retracted': isRetracted,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedStory &&
          other.savedOn == savedOn &&
          other.question == question &&
          other.isRetracted == isRetracted &&
          other.story == story;

  @override
  int get hashCode => Object.hash(story, savedOn, question, isRetracted);
}

/// Everything the reader app remembers. It never leaves the device.
@immutable
final class ReaderState {
  /// Creates a state. The defaults are a first launch.
  const ReaderState({
    this.edition,
    this.watermark,
    this.filter = const StoryFilter(),
    this.saved = const [],
    this.nods = const [],
    this.visitNote = '',
    this.comfort = const ComfortPreferences(),
    this.openStoryId,
  });

  /// Reads the stored form.
  ///
  /// A damaged part is dropped and the rest is kept, so one bad value never
  /// costs a reader their other saved stories.
  factory ReaderState.fromJson(Map<String, Object?> json) {
    final comfort = _map(json['comfort']);
    return ReaderState(
      watermark: _tryRead(
        () => EditionWatermark.fromJson(_map(json['watermark'])),
      ),
      filter: StoryFilter(
        topics: {
          for (final wire in _strings(json['topics']))
            ?CancerTag.tryParse(wire),
        },
        savedOnly: json['saved_only'] == true,
      ),
      saved: [
        for (final item in _list(json['saved']))
          ?_tryRead(() => SavedStory.fromJson(JsonObject.of(item))),
      ],
      nods: [
        for (final id in _strings(json['nods']))
          if (isLowercaseUuid(id)) id,
      ],
      visitNote: switch (json['visit_note']) {
        final String note => note,
        _ => '',
      },
      comfort: ComfortPreferences(
        look: _choice(
          ReaderLook.values,
          (look) => look.wire,
          comfort['look'],
          ReaderLook.match,
        ),
        textSize: _choice(
          ComfortSize.values,
          (size) => size.wire,
          comfort['text_size'],
          ComfortSize.standard,
        ),
        thumbSide: _choice(
          ThumbSide.values,
          (side) => side.wire,
          comfort['thumb_side'],
          ThumbSide.right,
        ),
      ),
      openStoryId: _openStoryId(json['open_story_id']),
    );
  }

  /// The edition on screen, or null before the first one arrives.
  ///
  /// It is not part of the stored form. The signed file is cached on its own
  /// and checked again on every cold start.
  final Edition? edition;

  /// The newest edition this device has accepted.
  final EditionWatermark? watermark;

  /// Which stories to show.
  final StoryFilter filter;

  /// Saved stories, newest first.
  final List<SavedStory> saved;

  /// The ids of stories with a quiet nod, oldest first.
  final List<String> nods;

  /// Free text for the next visit.
  final String visitNote;

  /// How the reader likes to read.
  final ComfortPreferences comfort;

  /// The id of the open story, [endOfEditionMarker] for the resting card, or
  /// null for the first story.
  final String? openStoryId;

  /// Whether the story with [id] is saved.
  bool isSaved(String id) => saved.any((item) => item.story.id == id);

  /// The saved copy of the story with [id], or null.
  SavedStory? savedStory(String id) =>
      saved.firstWhereOrNull((item) => item.story.id == id);

  /// Whether removing the saved story with [storyId] needs confirmation first.
  ///
  /// Returns `true` when the saved copy has a non-empty private question or
  /// when the story is absent from [edition], because removing it would lose
  /// the only local copy. Returns `false` when the story is not saved.
  bool needsRemovalConfirmation(String storyId) {
    final item = savedStory(storyId);
    if (item == null) return false;
    if (item.question.isNotEmpty) return true;
    final inEdition =
        edition?.stories.any((story) => story.id == storyId) ?? false;
    return !inEdition;
  }

  /// Whether the story with [id] has a quiet nod.
  bool hasNod(String id) => nods.contains(id);

  /// A copy with some parts changed.
  ReaderState copyWith({
    Edition? edition,
    EditionWatermark? watermark,
    StoryFilter? filter,
    List<SavedStory>? saved,
    List<String>? nods,
    String? visitNote,
    ComfortPreferences? comfort,
    Object? openStoryId = _unset,
  }) => ReaderState(
    edition: edition ?? this.edition,
    watermark: watermark ?? this.watermark,
    filter: filter ?? this.filter,
    saved: saved ?? this.saved,
    nods: nods ?? this.nods,
    visitNote: visitNote ?? this.visitNote,
    comfort: comfort ?? this.comfort,
    openStoryId: identical(openStoryId, _unset)
        ? this.openStoryId
        : openStoryId as String?,
  );

  /// The stored form.
  Map<String, Object?> toJson() => {
    'watermark': watermark?.toJson(),
    'topics': [for (final topic in filter.topics) topic.wire],
    'saved_only': filter.savedOnly,
    'saved': [for (final item in saved) item.toJson()],
    'nods': nods,
    'visit_note': visitNote,
    'comfort': comfort.toJson(),
    'open_story_id': openStoryId,
  };
}

const _unset = Object();

String? _openStoryId(Object? value) => switch (value) {
  final String id when id == endOfEditionMarker || isLowercaseUuid(id) => id,
  _ => null,
};

T? _tryRead<T extends Object>(T Function() read) {
  try {
    return read();
  } on EditionFormatException {
    return null;
  }
}

Map<String, Object?> _map(Object? value) =>
    value is Map<String, Object?> ? value : const {};

List<Object?> _list(Object? value) => value is List<Object?> ? value : const [];

Iterable<String> _strings(Object? value) => _list(value).whereType<String>();

T _choice<T>(
  List<T> values,
  String Function(T value) wireOf,
  Object? wire,
  T otherwise,
) => values.firstWhere(
  (value) => wireOf(value) == wire,
  orElse: () => otherwise,
);
