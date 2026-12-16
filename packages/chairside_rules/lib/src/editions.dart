/// Edition assembly: which approved stories go into an edition.
library;

import 'dart:math' as math;

import 'package:chairside_model/chairside_model.dart';

import 'findings.dart';

/// Slots held for supportive-care stories while any are waiting.
const int supportiveCareReserve = 2;

/// A story already in, or waiting for, an edition.
final class EditionEntry {
  const EditionEntry({
    required this.id,
    required this.isSupportiveCare,
    required this.retraction,
    this.approvedAt,
    this.composite = 0,
    this.alreadyPublished = false,
  });

  final String id;
  final bool isSupportiveCare;
  final RetractionStatus retraction;

  /// When the editor approved it. Earlier approvals go first.
  final DateTime? approvedAt;

  /// The final composite score, used to order stories approved at the same
  /// moment.
  final int composite;

  /// Whether this story was already published in this same edition date and
  /// keeps its place per rule 1.
  final bool alreadyPublished;
}

/// The result of assembly.
final class EditionPlan {
  const EditionPlan({
    required this.storyIds,
    required this.addedIds,
    required this.waitingIds,
    required this.droppedIds,
    required this.reserved,
  });

  /// The edition's stories in reading order: stories already published
  /// for the date, then the added ones.
  final List<String> storyIds;

  /// Approved stories added by this assembly.
  final List<String> addedIds;

  /// Approved stories left for a later edition.
  final List<String> waitingIds;

  /// Stories removed because their retraction status is not clear.
  final List<String> droppedIds;

  /// How many slots were held for supportive-care stories.
  final int reserved;
}

int _priority(EditionEntry a, EditionEntry b) {
  final at = a.approvedAt;
  final bt = b.approvedAt;
  if (at != null && bt != null && at != bt) return at.compareTo(bt);
  if (at != bt) return at == null ? 1 : -1;
  final byScore = b.composite.compareTo(a.composite);
  return byScore != 0 ? byScore : a.id.compareTo(b.id);
}

/// Builds an edition from the stories already published for the date and
/// the approved stories waiting.
///
/// 1. Published stories whose retraction status is not clear are dropped;
///    the rest keep their places.
/// 2. Waiting stories with a clear status are put in priority order:
///    earliest approval first, then higher composite, then ID.
/// 3. Up to 2 slots, less any supportive-care stories already in the
///    edition, go to the first waiting supportive-care stories. When fewer
///    are waiting, the unused slots open to other stories.
/// 4. The remaining slots, up to 6 stories in all, go to the other waiting
///    stories in priority order.
/// 5. The added stories follow the published ones, in priority order.
EditionPlan assembleEdition({
  required List<EditionEntry> published,
  required List<EditionEntry> approved,
}) {
  final kept = [
    for (final e in published)
      if (e.retraction == RetractionStatus.clear) e,
  ];
  final dropped = [
    for (final e in published)
      if (e.retraction != RetractionStatus.clear) e.id,
    for (final e in approved)
      if (e.retraction != RetractionStatus.clear) e.id,
  ];
  final inEdition = {for (final e in kept) e.id};
  final queue = [
    for (final e in approved)
      if (e.retraction == RetractionStatus.clear && !inEdition.contains(e.id))
        e,
  ]..sort(_priority);

  var capacity = maxStoriesPerEdition - kept.length;
  if (capacity < 0) capacity = 0;
  final supportiveInEdition = kept.where((e) => e.isSupportiveCare).length;
  final waitingSupportive = queue.where((e) => e.isSupportiveCare).toList();
  var reserve = supportiveCareReserve - supportiveInEdition;
  if (reserve < 0) reserve = 0;
  if (reserve > waitingSupportive.length) reserve = waitingSupportive.length;
  if (reserve > capacity) reserve = capacity;

  final chosen = <String>{
    for (final e in waitingSupportive.take(reserve)) e.id,
  };
  for (final e in queue) {
    if (chosen.length >= capacity) break;
    chosen.add(e.id);
  }
  final added = [
    for (final e in queue)
      if (chosen.contains(e.id)) e.id,
  ];
  return EditionPlan(
    storyIds: [for (final e in kept) e.id, ...added],
    addedIds: added,
    waitingIds: [
      for (final e in queue)
        if (!chosen.contains(e.id)) e.id,
    ],
    droppedIds: dropped,
    reserved: reserve,
  );
}

/// Checks an edition before it is signed: at most 6 stories, each with a
/// clear retraction status, no story twice, and the supportive-care
/// reservation.
///
/// [waiting] is every other approved story that could have gone in. While
/// supportive-care stories are approved (in the edition or waiting), up to
/// 2 slots are theirs: an edition may hold at most 6 less that many other
/// stories. An edition with room to spare passes, since nothing was pushed
/// out; the editor chose what to include.
List<Finding> checkEdition(
  List<EditionEntry> stories, {
  List<EditionEntry> waiting = const [],
}) {
  final findings = <Finding>[];
  final supportive = {
    for (final story in [...stories, ...waiting])
      if (story.isSupportiveCare && story.retraction == RetractionStatus.clear)
        story.id,
  };
  final held = math.min(supportiveCareReserve, supportive.length);
  final others = stories.where((story) => !story.isSupportiveCare).length;
  final newOthers = stories
      .where((story) => !story.isSupportiveCare && !story.alreadyPublished)
      .length;
  if (held > 0 && newOthers > 0 && others > maxStoriesPerEdition - held) {
    findings.add(
      Finding(
        RuleId.editionSupportiveReserve,
        'edition',
        'has $others stories that are not supportive care; with '
            '${supportive.length} supportive-care '
            '${supportive.length == 1 ? 'story' : 'stories'} approved, at '
            'most ${maxStoriesPerEdition - held} may be other stories',
      ),
    );
  }
  if (stories.length > maxStoriesPerEdition) {
    findings.add(
      Finding(
        RuleId.editionStoryCap,
        'edition',
        'has ${stories.length} stories; the limit is $maxStoriesPerEdition',
      ),
    );
  }
  final seen = <String>{};
  for (final story in stories) {
    if (story.retraction != RetractionStatus.clear) {
      findings.add(
        Finding(
          RuleId.editionRetraction,
          'edition',
          'includes a story whose retraction status is '
              '${story.retraction.wire}',
          excerpt: story.id,
        ),
      );
    }
    if (!seen.add(story.id)) {
      findings.add(
        Finding(
          RuleId.editionDuplicate,
          'edition',
          'includes the same story twice',
          excerpt: story.id,
        ),
      );
    }
  }
  return findings;
}
