import '../model/edition.dart';
import '../model/story.dart';
import 'findings.dart';

/// How many places are held for supportive care stories.
const supportiveCarePlaces = 2;

/// Checks a finished edition.
///
/// [waiting] holds approved stories that were left out.
List<Finding> checkEdition(Edition edition, {List<Story> waiting = const []}) {
  final stories = edition.stories;
  final ids = {for (final story in stories) story.id};
  final retracted = edition.retractedIds.toSet();
  final supportive = stories.where((story) => story.isSupportiveCare).length;
  final hasRoom =
      supportive < supportiveCarePlaces &&
      waiting.any((story) => story.isSupportiveCare);
  return [
    if (stories.length > Edition.maxStories)
      Finding(
        RuleId.editionStoryCap,
        'An edition holds at most ${Edition.maxStories} stories, not '
        '${stories.length}.',
      ),
    if (ids.length != stories.length ||
        retracted.length != edition.retractedIds.length)
      const Finding(
        RuleId.editionDuplicateOrRetraction,
        'A story id is repeated.',
      ),
    if (ids.any(retracted.contains))
      const Finding(
        RuleId.editionDuplicateOrRetraction,
        'A retracted story is still in the edition.',
      ),
    if (hasRoom)
      const Finding(
        RuleId.editionSupportiveReserve,
        'Two places are held for supportive care while such stories wait.',
      ),
  ];
}

/// Chooses the stories for an edition.
///
/// Stories in [alreadyLive] are kept in their places, so an edition never
/// drops a story that readers saw earlier the same day. The rest come from
/// [approved], best score first. Two places are held for supportive care, and
/// a held place that nobody needs goes to the next best story.
List<Story> selectStories({
  required List<Story> approved,
  List<Story> alreadyLive = const [],
}) {
  final chosen = [...alreadyLive.take(Edition.maxStories)];
  final liveIds = {for (final story in chosen) story.id};
  final ranked = _byScore([
    for (final story in approved)
      if (!liveIds.contains(story.id)) story,
  ]);

  final needed =
      supportiveCarePlaces -
      chosen.where((story) => story.isSupportiveCare).length;
  final open = Edition.maxStories - chosen.length;
  final held = [
    for (final story in ranked)
      if (story.isSupportiveCare) story,
  ].take(needed.clamp(0, open)).toList();
  final others = ranked
      .where((story) => !held.contains(story))
      .take(open - held.length);
  return [
    ...chosen,
    ..._byScore([...held, ...others], tieOrder: ranked),
  ];
}

/// Sorts by score, best first. Equal scores keep the order of [tieOrder].
List<Story> _byScore(List<Story> stories, {List<Story>? tieOrder}) {
  final order = tieOrder ?? stories;
  final rank = <Story, int>{};
  for (var i = 0; i < order.length; i++) {
    rank.putIfAbsent(order[i], () => i);
  }
  return stories..sort((a, b) {
    final byScore = b.audit.compositeScore.compareTo(a.audit.compositeScore);
    return byScore != 0 ? byScore : (rank[a] ?? -1).compareTo(rank[b] ?? -1);
  });
}
