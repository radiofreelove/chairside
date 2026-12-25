import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/story_fixtures.dart';

Story story(int index, {bool supportive = false, int score = 85}) {
  final json = specificationStory()
    ..['id'] = storyId(index)
    ..['is_supportive_care'] = supportive;
  (json['audit']! as Map<String, Object?>)['composite_score'] = score;
  return Story.fromJson(json);
}

Edition edition(List<Story> stories, {List<String> retracted = const []}) =>
    Edition(
      editionDate: CalendarDate.parse('2027-01-15'),
      publishedAt: DateTime.utc(2027, 1, 15, 8, 21, 4),
      stories: stories,
      retractedIds: retracted,
    );

Set<RuleId> rulesFor(Edition edition, {List<Story> waiting = const []}) => {
  for (final finding in checkEdition(edition, waiting: waiting)) finding.rule,
};

void main() {
  test('an edition holds at most six stories', () {
    expect(rulesFor(edition([for (var i = 0; i < 6; i++) story(i)])), isEmpty);
    expect(
      rulesFor(edition([for (var i = 0; i < 7; i++) story(i)])),
      contains(RuleId.editionStoryCap),
    );
  });

  test('ids never repeat and never return after a retraction', () {
    expect(
      rulesFor(edition([story(1), story(1)])),
      contains(RuleId.editionDuplicateOrRetraction),
    );
    expect(
      rulesFor(edition([story(1)], retracted: [storyId(1)])),
      contains(RuleId.editionDuplicateOrRetraction),
    );
    expect(
      rulesFor(edition([story(1)], retracted: [storyId(2), storyId(2)])),
      contains(RuleId.editionDuplicateOrRetraction),
    );
    expect(rulesFor(edition([story(1)], retracted: [storyId(2)])), isEmpty);
  });

  test('two places are held for supportive care while any is waiting', () {
    final six = [for (var i = 0; i < 6; i++) story(i)];
    final waiting = [story(20, supportive: true)];
    expect(rulesFor(edition(six)), isEmpty);
    expect(
      rulesFor(edition(six), waiting: waiting),
      contains(RuleId.editionSupportiveReserve),
    );
    expect(
      rulesFor(edition([story(1)]), waiting: waiting),
      contains(RuleId.editionSupportiveReserve),
      reason: 'an open place should go to a waiting supportive story',
    );
    final reserved = [
      for (var i = 0; i < 4; i++) story(i),
      story(10, supportive: true),
      story(11, supportive: true),
    ];
    expect(rulesFor(edition(reserved), waiting: waiting), isEmpty);
  });

  group('selectStories', () {
    List<String> select(
      List<Story> approved, {
      List<Story> live = const [],
    }) => [
      for (final chosen in selectStories(approved: approved, alreadyLive: live))
        chosen.id,
    ];

    test('takes the best six in order of score', () {
      final approved = [for (var i = 0; i < 8; i++) story(i, score: 80 + i)];
      expect(select(approved), [for (var i = 7; i > 1; i--) storyId(i)]);
    });

    test('keeps two places for supportive care', () {
      final approved = [
        for (var i = 0; i < 6; i++) story(i, score: 95),
        story(10, supportive: true, score: 80),
        story(11, supportive: true, score: 81),
        story(12, supportive: true, score: 82),
      ];
      final chosen = select(approved);
      expect(chosen, hasLength(6));
      expect(chosen, containsAll([storyId(12), storyId(11)]));
      expect(chosen, isNot(contains(storyId(10))));
    });

    test('gives an unused reserved place to the next story', () {
      final approved = [
        for (var i = 0; i < 6; i++) story(i, score: 95 - i),
        story(10, supportive: true, score: 80),
      ];
      final chosen = select(approved);
      expect(chosen, contains(storyId(10)));
      expect(chosen, hasLength(6));
      expect(chosen, isNot(contains(storyId(5))));
    });

    test('stories that readers already have today stay in place', () {
      final live = [story(1, score: 80), story(2, score: 81)];
      final approved = [for (var i = 3; i < 10; i++) story(i, score: 99)];
      final chosen = select(approved, live: live);
      expect(chosen.take(2), [storyId(1), storyId(2)]);
      expect(chosen, hasLength(6));
    });

    test('ties keep the order in which stories were approved', () {
      expect(select([story(3), story(1), story(2)]), [
        storyId(3),
        storyId(1),
        storyId(2),
      ]);
    });

    test('keeps exact tie-breaking order across 200 tied candidates', () {
      final approved = [
        for (var i = 0; i < 200; i++)
          story(i, supportive: i == 50 || i == 100 || i == 150, score: 85),
      ];
      final originalIds = [for (final item in approved) item.id];

      final chosen = select(approved);
      expect(chosen, [
        storyId(0),
        storyId(1),
        storyId(2),
        storyId(3),
        storyId(50),
        storyId(100),
      ]);
      expect([for (final item in approved) item.id], originalIds);
    });

    test('what it selects always passes the edition rules', () {
      for (var supportive = 0; supportive <= 8; supportive++) {
        for (var other = 0; other <= 8; other++) {
          final approved = [
            for (var i = 0; i < other; i++) story(i, score: 90 + i % 3),
            for (var i = 0; i < supportive; i++)
              story(20 + i, supportive: true, score: 80 + i % 5),
          ];
          final chosen = selectStories(approved: approved);
          final waiting = [
            for (final item in approved)
              if (!chosen.contains(item)) item,
          ];
          expect(
            checkEdition(edition(chosen), waiting: waiting),
            isEmpty,
            reason: '$supportive supportive, $other other',
          );
        }
      }
    });
  });
}
