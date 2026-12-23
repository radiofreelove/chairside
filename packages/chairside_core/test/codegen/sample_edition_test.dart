import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:test/test.dart';

void main() {
  test('the sample edition is a valid full edition', () {
    expect(sampleEdition.stories, hasLength(Edition.maxStories));
    expect(Edition.fromJson(sampleEdition.toJson()), sampleEdition);
    expect(checkEdition(sampleEdition, waiting: const []), isEmpty);
  });

  test('every sample story has a fact sheet from its public source', () {
    for (final story in sampleEdition.stories) {
      final facts = sampleSources[story.id];
      expect(facts, isNotNull, reason: story.headline);
      expect(facts!.url, story.primarySource.url);
      expect(facts.title, story.primarySource.title);
      expect(facts.publishedOn, story.primarySource.publishedOn);
      expect(facts.identifiers, story.primarySource.identifiers);
      expect(facts.publisher, story.primarySource.publisher);
    }
  });

  for (final story in sampleEdition.stories) {
    group(story.badge, () {
      final facts = sampleSources[story.id]!;

      test('passes every draft rule', () {
        expect([
          for (final finding in checkDraft(StoryDraft.fromStory(story), facts))
            '$finding',
        ], isEmpty);
      });

      test('carries the badge that code would write', () {
        final topic = story.badge.split(' · ').last;
        expect(
          badgeFor(
            facts,
            stage: story.evidenceStage,
            jurisdiction: story.jurisdiction,
            pathway: story.approvalPathway,
            topic: topic,
          ),
          story.badge,
        );
      });
    });
  }

  test('the samples show each kind of card that readers will meet', () {
    final stories = sampleEdition.stories;
    expect({
      for (final story in stories) story.evidenceStage,
    }, hasLength(greaterThanOrEqualTo(5)));
    expect(
      stories.where((story) => story.isSupportiveCare),
      hasLength(greaterThanOrEqualTo(2)),
    );
    expect(
      stories.map((story) => findComparison(story.whyItMatters)).nonNulls,
      hasLength(greaterThanOrEqualTo(3)),
    );
  });
}
