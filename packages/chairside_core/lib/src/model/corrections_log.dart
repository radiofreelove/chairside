import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../rules/limits.dart';
import 'calendar_date.dart';
import 'edition.dart';
import 'edition_format_exception.dart';
import 'json_object.dart';
import 'wire_patterns.dart';

/// What happened to a published story.
enum CorrectionKind {
  /// The story was fixed and stays available.
  correction('correction'),

  /// The story was taken down.
  retraction('retraction');

  const CorrectionKind(this.wire);

  /// The value in the file.
  final String wire;

  /// The kind for [wire], or null when it is unknown.
  static CorrectionKind? tryParse(String wire) =>
      values.firstWhereOrNull((kind) => kind.wire == wire);
}

/// One public correction or retraction.
@immutable
final class CorrectionEntry {
  /// Creates an entry.
  const CorrectionEntry({
    required this.kind,
    required this.date,
    required this.storyId,
    required this.headline,
    required this.note,
    required this.sourceUrl,
  });

  factory CorrectionEntry._fromJson(JsonObject json) {
    final entry = CorrectionEntry(
      kind: json.choice('kind', CorrectionKind.tryParse),
      date: json.date('date'),
      storyId: json.text('story_id'),
      headline: json.text('headline'),
      note: json.text('note'),
      sourceUrl: json.text('source_url'),
    );
    if (!isLowercaseUuid(entry.storyId)) {
      json.fail('story_id', 'not a lowercase UUID');
    }
    if (checkCorrectionNote(entry.note).isNotEmpty) {
      json.fail('note', 'breaks a rule for correction notes');
    }
    if (!isPlainHttpsUrl(entry.sourceUrl)) {
      json.fail('source_url', 'not a plain https link');
    }
    return entry;
  }

  /// Whether the story was fixed or taken down.
  final CorrectionKind kind;

  /// The UTC date of the change.
  final CalendarDate date;

  /// The story's id.
  final String storyId;

  /// The headline that readers saw.
  final String headline;

  /// What was wrong, in at most 80 words.
  final String note;

  /// The primary source of the story.
  final String sourceUrl;

  /// The entry as JSON.
  Map<String, Object?> toJson() => {
    'kind': kind.wire,
    'date': '$date',
    'story_id': storyId,
    'headline': headline,
    'note': note,
    'source_url': sourceUrl,
  };
}

/// Every public correction and retraction, newest first.
///
/// The website shows this log at `/corrections`, and the override command adds
/// to it.
@immutable
final class CorrectionsLog {
  const CorrectionsLog._(this.entries);

  /// Reads the log from decoded JSON.
  ///
  /// Throws an [EditionFormatException] for a broken field and for entries
  /// that are not newest first.
  factory CorrectionsLog.fromJson(Object? value) {
    final json = JsonObject.of(value)
      ..constantText('format', _formatName)
      ..constantInteger('version', _formatVersion);
    final entries = [
      for (final item in json.objects('entries'))
        CorrectionEntry._fromJson(item),
    ];
    if (!entries.isSorted((a, b) => b.date.compareTo(a.date))) {
      json.fail('entries', 'not in order, newest first');
    }
    return CorrectionsLog._(List.unmodifiable(entries));
  }

  /// Reads the log from the text of its file.
  factory CorrectionsLog.parse(String text) {
    try {
      return CorrectionsLog.fromJson(jsonDecode(text));
    } on FormatException {
      throw const EditionFormatException('', 'not JSON');
    }
  }

  static const _formatName = 'chairside.corrections';
  static const _formatVersion = 1;

  /// The entries, newest first.
  final List<CorrectionEntry> entries;

  /// Whether the log already tells of the change that [entry] describes.
  ///
  /// The words of the note do not matter. Somebody may have improved them.
  bool tellsOf(CorrectionEntry entry) =>
      entries.any((old) => _isSameChange(old, entry));

  /// The ids of stories that [edition] corrects or withdraws while this log
  /// says nothing about it.
  List<String> missingFrom(Edition edition) => [
    for (final story in edition.stories)
      if (story.correctionNote != null)
        if (!entries.any(
          (entry) =>
              entry.kind == CorrectionKind.correction &&
              entry.storyId == story.id &&
              entry.date == CalendarDate.fromInstant(story.updatedAt),
        ))
          story.id,
    for (final id in edition.retractedIds)
      if (!entries.any(
        (entry) =>
            entry.kind == CorrectionKind.retraction && entry.storyId == id,
      ))
        id,
  ];

  static bool _isSameChange(CorrectionEntry a, CorrectionEntry b) =>
      a.kind == b.kind && a.date == b.date && a.storyId == b.storyId;

  /// The log with [entry] in its place by date.
  ///
  /// It takes the place of an older entry about the same change.
  CorrectionsLog withEntry(CorrectionEntry entry) {
    final others = entries.whereNot((old) => _isSameChange(old, entry));
    final kept = [...others];
    final at = kept.indexWhere((old) => old.date.compareTo(entry.date) <= 0);
    return CorrectionsLog._(
      List.unmodifiable(kept..insert(at < 0 ? kept.length : at, entry)),
    );
  }

  /// The log as JSON.
  Map<String, Object?> toJson() => {
    'format': _formatName,
    'version': _formatVersion,
    'entries': [for (final entry in entries) entry.toJson()],
  };

  /// The text of the file.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
}
