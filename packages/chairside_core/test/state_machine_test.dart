import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

String _repoPath(String rel) => File(rel).existsSync() ? rel : '../../$rel';

void main() {
  const sm = ChairsideStateMachine();

  test('executes shared jumpToStory test vectors identically', () {
    final json = jsonDecode(
      File(_repoPath('test_vectors/state_machine_vectors.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    for (final raw in json['cases']! as List<Object?>) {
      final c = raw! as Map<String, Object?>;
      final state = ChairsideState(
        activeTopicFilter: c['active_topic_filter'] as String?,
        activeEditionStoryIds: (c['active_edition_story_ids']! as List<Object?>)
            .cast<String>(),
        savedStoryIds: (c['saved_story_ids']! as List<Object?>)
            .cast<String>()
            .toSet(),
      );
      final next = sm.jumpToStory(state, c['jump_to']! as String);
      final expectedView = c['expected_view'] == 'active_edition'
          ? ChairsideView.activeEdition
          : ChairsideView.saved;
      expect(
        next.activeView,
        equals(expectedView),
        reason: c['name']! as String,
      );
      expect(next.activeTopicFilter, equals(c['expected_topic_filter']));
      expect(next.focusedStoryId, equals(c['expected_focused_story_id']));
    }
  });

  test('enforces kids default off, 280-rune cap, 500 quiet nod cap, triage cap, and retracted audio block', () {
    var state = const ChairsideState(retractedStoryIds: {'s-bad'});
    expect(state.includeKidsPrograms, isFalse);

    const adult = LifelineProgram(
      id: 'a',
      name: 'A',
      category: 'money_and_bills',
      kidsOnly: false,
      tagline: 't',
      whatItActuallyIs: 'w',
      whoReallyQualifies: 'q',
      theCatch: 'c',
      applyMinutes: 5,
      url: 'https://dollarfor.org/',
      liveStatus: LifelineLiveStatus.verifyOnSite,
      statusNote: '',
    );
    const kids = LifelineProgram(
      id: 'k',
      name: 'K',
      category: 'kids_at_home',
      kidsOnly: true,
      tagline: 't',
      whatItActuallyIs: 'w',
      whoReallyQualifies: 'q',
      theCatch: 'c',
      applyMinutes: 5,
      url: 'https://www.kesem.org/',
      liveStatus: LifelineLiveStatus.verifyOnSite,
      statusNote: '',
    );
    expect(
      sm.filterLifelines(state, [adult, kids], category: 'kids_at_home').length,
      equals(1),
    );
    expect(sm.filterLifelines(state, [adult, kids]).length, equals(1));
    state = sm.setIncludeKidsPrograms(state, true);
    expect(sm.filterLifelines(state, [adult, kids]).length, equals(2));

    expect(() => sm.addQuestion(state, 'a' * 281), throwsArgumentError);
    state = sm.addQuestion(state, 'a' * 280);
    expect(state.questions.length, equals(1));

    for (var i = 0; i < 510; i++) {
      state = sm.recordQuietNod(state, 'n-$i');
    }
    expect(state.quietNods.length, equals(500));
    expect(state.quietNods.first, equals('n-10'));

    expect(
      () => sm.updateTriage(
        state,
        const TwoThingsTriage(urgentItems: ['1', '2', '3']),
      ),
      throwsArgumentError,
    );

    expect(sm.canPlayStoryAudio(state, 's-bad'), isFalse);
    expect(
      sm.filterPlayableAudioQueue(state, ['s-good', 's-bad']),
      equals(['s-good']),
    );

    // Empty fields stay neutral instead of pre-filling personal names.
    expect(
      sm.interpolateScript(
        state,
        'Hey [Name], update on [Partner] via [Helper] on [Day].',
      ),
      equals('Hey [Name], update on [Partner] via [Helper] on Tuesday.'),
    );
    state = sm.updateScriptToken(state, 'Name', 'Jordan');
    state = sm.updateScriptToken(state, 'Partner', 'Alex');
    state = sm.updateScriptToken(state, 'Helper', 'Maya');
    expect(
      sm.interpolateScript(
        state,
        'Hey [Name], update on [Partner] via [Helper] on [Day].',
      ),
      equals('Hey Jordan, update on Alex via Maya on Tuesday.'),
    );
  });
}
