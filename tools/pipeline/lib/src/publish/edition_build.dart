/// Building the edition the editor queued, after running every rule again.
///
/// Nothing the Editor or the desk stored about a story is trusted here: the
/// rules, the scores and the gate are worked out again from the story's
/// text and its source, as the nightly run did when it drafted it. Any
/// problem stops the edition, and the problems are what the editor sees.
library;

import 'dart:convert';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';

import '../sources/source_config.dart';
import 'credits.dart';
import 'publish_desk.dart';

/// How long a retraction stays in `retracted_ids`, so apps mark any saved copy
/// even if they skip editions.
const Duration retractionNotice = Duration(days: 90);

/// The result of [buildEdition]: an edition, or the reasons there is none.
final class EditionBuild {
  const EditionBuild._(this.edition, this.problems);

  final Edition? edition;

  /// Every reason the edition cannot be published, in plain words. Empty
  /// when [edition] is set.
  final List<String> problems;

  bool get ok => edition != null;
}

/// Checks every queued story and builds the edition.
///
/// A story may go in when it is approved, or already published in this
/// edition (a correction or an added story), its retraction status is
/// clear, and it passes every rule and the gate now. The edition itself
/// must pass [checkEdition], including the supportive-care reservation
/// counted against [otherApproved].
EditionBuild buildEdition({
  required QueuedEdition queued,
  required List<StoryForPublish> stories,
  required List<EditionEntry> otherApproved,
  required List<String> retractedIds,
  required SourceList sources,
  required DateTime publishedAt,
}) {
  final problems = <String>[];
  final byId = {for (final story in stories) story.id: story};
  final built = <Story>[];
  final entries = <EditionEntry>[];
  for (final id in queued.storyIds) {
    final story = byId[id];
    if (story == null) {
      problems.add('Story $id is not in the desk.');
      continue;
    }
    final label = storyLabel(story.id, story.headline);
    final storyProblems = checkStoryForEdition(story, queued.date, sources);
    if (storyProblems.isNotEmpty) {
      problems.addAll([for (final p in storyProblems) '$label: $p']);
      continue;
    }
    try {
      final reader = readerStory(story, sources);
      final findings = readerCheck(reader);
      if (findings.isNotEmpty) {
        problems.addAll([for (final f in findings) '$label: ${describe(f)}']);
        continue;
      }
      built.add(reader);
    } on Object catch (error) {
      problems.add('$label: ${_message(error)}');
      continue;
    }
    entries.add(
      EditionEntry(
        id: story.id,
        isSupportiveCare: story.isSupportiveCare,
        retraction: story.retraction,
        alreadyPublished:
            story.status == EditorialStatus.published &&
            story.editionDate == queued.date,
      ),
    );
  }
  if (problems.isEmpty) {
    for (final finding in checkEdition(entries, waiting: otherApproved)) {
      problems.add('The edition: ${describe(finding)}');
    }
  }
  if (problems.isNotEmpty) return EditionBuild._(null, problems);

  final inEdition = {for (final story in built) story.id};
  try {
    final edition = Edition(
      editionDate: queued.date,
      publishedAt: DateTime.fromMillisecondsSinceEpoch(
        publishedAt.toUtc().millisecondsSinceEpoch ~/ 1000 * 1000,
        isUtc: true,
      ),
      stories: built,
      retractedIds: [
        for (final id in retractedIds)
          if (!inEdition.contains(id)) id,
      ],
    );
    // Read the payload back exactly as the app will.
    final reread = Edition.fromBytes(edition.toPayloadBytes());
    if (jsonEncode(reread.toJson()) != jsonEncode(edition.toJson())) {
      return const EditionBuild._(null, [
        'The edition does not read back the same; nothing was signed.',
      ]);
    }
    return EditionBuild._(edition, const []);
  } on Object catch (error) {
    return EditionBuild._(null, ['The edition: ${_message(error)}']);
  }
}

/// Every reason one story cannot go into the edition for [date]: its state,
/// every draft rule on its current text against its source, and the gate.
/// Empty when it may go in.
List<String> checkStoryForEdition(
  StoryForPublish story,
  CalendarDate date,
  SourceList sources,
) {
  final mayPublish =
      story.status == EditorialStatus.approved ||
      (story.status == EditorialStatus.published && story.editionDate == date);
  if (!mayPublish) {
    return [
      'it is ${story.status.wire}${story.editionDate == null ? '' : ' in '
                    'the edition for ${story.editionDate}'}; only approved '
          'stories, and stories already in this edition, can be published',
    ];
  }
  if (story.retraction != RetractionStatus.clear) {
    return ['its retraction status is ${story.retraction.wire}'];
  }
  final SourceRecord source;
  try {
    source = story.candidate.toRecord(sources).sourceRecord;
  } on StateError catch (error) {
    return [
      '${error.message}, so the rules cannot be checked against the source',
    ];
  }
  final assessment = assessStory(
    draft: draftOf(story),
    source: source,
    stage: story.evidenceStage,
    pathway: story.approvalPathway,
    jurisdiction: story.jurisdiction,
    isSupportiveCare: story.isSupportiveCare,
    modelScores: story.modelScores,
  );
  return [
    for (final finding in assessment.findings) describe(finding),
    for (final reason in assessment.gate.reasons)
      if (!reason.endsWith('rule finding') && !reason.endsWith('findings'))
        'the gate: $reason',
  ];
}

/// The story's text as the rules see it.
Draft draftOf(StoryForPublish story) => Draft(
  badge: story.badge,
  headline: story.headline,
  whyItMatters: story.whyItMatters,
  layerTwoBody: story.layerTwoBody,
  studyContext: story.studyContext,
  primarySourceUrl: switch (story.primarySource['url']) {
    final String url => url,
    _ => '',
  },
  glossary: story.glossary,
  correctionNote: story.correctionNote,
);

/// The story as readers get it, with the credit its source's terms ask for.
///
/// Throws [ArgumentError] or [FormatException] when a stored field breaks
/// the edition format.
Story readerStory(StoryForPublish story, SourceList sources) {
  final source = sources.byId(story.candidate.sourceId);
  if (source == null) {
    throw StateError(
      'Source ${story.candidate.sourceId} is no longer in the source list',
    );
  }
  final usedRegistry =
      story.candidate.registryMetadata != null ||
      source.adapter == AdapterKind.clinicalTrials;
  return Story(
    id: story.id,
    cancerTag: story.cancerTag,
    evidenceStage: story.evidenceStage,
    jurisdiction: story.jurisdiction,
    approvalPathway: story.approvalPathway,
    isSupportiveCare: story.isSupportiveCare,
    badge: story.badge,
    headline: story.headline,
    whyItMatters: story.whyItMatters,
    layerTwoBody: story.layerTwoBody,
    studyContext: story.studyContext,
    glossary: story.glossary,
    primarySource: primarySourceFromJson(
      story.primarySource,
      credit: storyCredit(
        source: source,
        nct: story.candidate.nct,
        registryReadAt: usedRegistry ? story.fetchedAt : null,
      ),
    ),
    correctionNote: story.correctionNote,
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      story.textChangedAt.toUtc().millisecondsSinceEpoch ~/ 1000 * 1000,
      isUtc: true,
    ),
  );
}

/// Reads a stored `primary_source` object, as
/// `CandidateRecord.primarySource` wrote it, and adds [credit].
///
/// Throws [FormatException] or [ArgumentError] when it does not fit the
/// edition format.
PrimarySource primarySourceFromJson(
  Map<String, Object?> json, {
  String? credit,
}) {
  String text(String key) => switch (json[key]) {
    final String value => value,
    _ => throw FormatException('The stored source has no $key'),
  };
  final date = CalendarDate.tryParse(text('published_on'));
  if (date == null) {
    throw const FormatException('The stored source date is not YYYY-MM-DD');
  }
  final ids = switch (json['identifiers']) {
    null => const <String, Object?>{},
    final Map<String, Object?> map => map,
    _ => throw const FormatException('The stored identifiers are not a map'),
  };
  String? id(String key, RegExp pattern) => switch (ids[key]) {
    null => null,
    final String value when pattern.hasMatch(value) => value,
    _ => throw FormatException('The stored $key is not valid'),
  };
  return PrimarySource(
    title: text('title'),
    publisher: text('publisher'),
    url: text('url'),
    publishedOn: date,
    identifiers: StudyIdentifiers(
      doi: id('doi', doiPattern),
      nct: id('nct', nctPattern),
      pmid: id('pmid', pmidPattern),
    ),
    credit: credit,
  );
}

/// A rule finding in words for the editor.
String describe(Finding finding) {
  final excerpt = finding.excerpt?.replaceAll(RegExp(r'\s+'), ' ').trim();
  return [
    '${finding.rule.id} in ${finding.field}: ${finding.message}',
    if (excerpt != null && excerpt.isNotEmpty)
      ' ("${excerpt.length > 80 ? '${excerpt.substring(0, 77)}...' : excerpt}")',
  ].join();
}

/// How a story is named in problems: the start of its headline and its ID.
String storyLabel(String id, String headline) {
  final singleLine = headline.replaceAll(RegExp(r'\s+'), ' ').trim();
  final short = singleLine.length > 60
      ? '${singleLine.substring(0, 57)}...'
      : singleLine;
  return 'Story "$short" ($id)';
}

/// [message] as it may appear in a log that anyone can read: each story label
/// keeps only the story ID, and quoted excerpts of story text are dropped, so
/// an approved story that is not yet published never shows in public Actions
/// logs. The desk keeps the full message for the editor.
String forPublicLog(String message) => message
    .replaceAllMapped(_storyLabel, (match) => 'Story ${match[1]}')
    .replaceAll(_quotedExcerpt, '');

final _storyLabel = RegExp(
  r'Story "[^\n]*?" \(([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-'
  r'[0-9a-f]{12})\)',
);

final _quotedExcerpt = RegExp(r' \("[^\n]*"\)$', multiLine: true);

String _message(Object error) => switch (error) {
  ArgumentError(:final message) => '$message',
  FormatException(:final message) => message,
  StateError(:final message) => message,
  EditionFormatException() => error.toString(),
  _ => '$error',
};
