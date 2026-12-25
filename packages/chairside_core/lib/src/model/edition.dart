import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'calendar_date.dart';
import 'json_object.dart';
import 'story.dart';
import 'wire_patterns.dart';

const _storyListEquals = ListEquality<Story>();
const _stringListEquals = ListEquality<String>();

int _utcEpochSecond(DateTime instant) {
  final us = instant.microsecondsSinceEpoch;
  return (us - (us % Duration.microsecondsPerSecond)) ~/
      Duration.microsecondsPerSecond;
}

/// One day's edition: a short list of stories and the ids that were retracted.
@immutable
final class Edition {
  /// Creates an edition.
  const Edition({
    required this.editionDate,
    required this.publishedAt,
    required this.stories,
    required this.retractedIds,
  });

  /// Reads an edition from its wire form.
  ///
  /// Unknown optional fields are ignored. Throws an `EditionFormatException`
  /// for a missing or broken field, a repeated story id, or a story that is
  /// also listed as retracted.
  factory Edition.fromJson(Object? value) {
    final json = JsonObject.of(value)
      ..constantText('format', formatName)
      ..constantInteger('version', formatVersion);
    final editionDate = json.date('edition_date');
    final publishedAt = json.timestamp('published_at');

    final storyIds = <String>{};
    final stories = <Story>[];
    for (final item in json.objects('stories')) {
      final story = Story.fromJson(item.raw, path: item.path);
      if (!storyIds.add(story.id)) item.fail('id', 'repeated story id');
      stories.add(story);
    }

    final retractedIds = <String>{};
    for (final (index, id) in json.texts('retracted_ids').indexed) {
      final key = 'retracted_ids[$index]';
      if (!isLowercaseUuid(id)) json.fail(key, 'not a lowercase UUID');
      if (storyIds.contains(id)) json.fail(key, 'also listed as a live story');
      if (!retractedIds.add(id)) json.fail(key, 'repeated story id');
    }

    return Edition(
      editionDate: editionDate,
      publishedAt: publishedAt,
      stories: List.unmodifiable(stories),
      retractedIds: List.unmodifiable(retractedIds),
    );
  }

  /// The value of the `format` field.
  static const formatName = 'chairside.edition';

  /// The value of the `version` field.
  static const formatVersion = 1;

  /// The most stories an edition ever holds.
  static const maxStories = 6;

  /// The day the edition is for.
  final CalendarDate editionDate;

  /// When this signed copy was made.
  final DateTime publishedAt;

  /// The stories, in reading order.
  final List<Story> stories;

  /// Every story id that was published and later retracted.
  final List<String> retractedIds;

  /// The wire form, with keys in the order the format prints them.
  Map<String, Object?> toJson() => {
    'format': formatName,
    'version': formatVersion,
    'edition_date': editionDate.toString(),
    'published_at': formatUtcTimestamp(publishedAt),
    'stories': [for (final story in stories) story.toJson()],
    'retracted_ids': retractedIds,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Edition &&
          other.editionDate == editionDate &&
          _utcEpochSecond(other.publishedAt) == _utcEpochSecond(publishedAt) &&
          _storyListEquals.equals(other.stories, stories) &&
          _stringListEquals.equals(other.retractedIds, retractedIds);

  @override
  int get hashCode => Object.hash(
    editionDate,
    _utcEpochSecond(publishedAt),
    Object.hashAll(stories),
    Object.hashAll(retractedIds),
  );
}
