import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

/// The copy contract, word for word.
const _contract = {
  'homeScreenName': 'Chairside',
  'mastheadTitle': 'Chairside',
  'mastheadPresenceLine': 'Quiet company in the chair',
  'mastheadDisclaimer':
      'Automated cancer research news\u00A0· Educational only, not medical '
      'advice',
  'endCardHeadline': "You're all caught up for today. Rest easy.",
  'endCardReminder': 'Bring any questions to your care team.',
  'saveOff': 'Save for my oncologist',
  'saveOn': 'Saved for my oncologist',
  'nodOff': 'Leave a quiet nod',
  'nodOn': 'Noted quietly',
  'listenOff': 'Listen',
  'listenPause': 'Pause listening',
  'listenResume': 'Resume listening',
  'listenOn': 'Stop listening',
  'layerTwoToggle': 'Go deeper: study notes',
  'privateNoteLabel':
      'Question for my oncologist (up to 280 characters, private)',
  'visitNoteLabel': 'Notes for this visit (up to 4,000 characters, private)',
  'verificationFooter':
      'Checked against the original source\u00A0· Not medical advice',
  'dockFilter': 'Filter',
  'dockComfort': 'Comfort',
  'dockVisitPrep': 'Visit prep',
  'dockAbout': 'About',
  'dockNext': 'Next story',
  'dockTop': 'Back to top',
  'offlineCached': "You're offline. This is the latest edition you have.",
  'offlineEmpty':
      "You're offline, and no edition has been saved on this device yet.",
  'verifyFailed':
      "Today's edition couldn't be checked. Please try again later.",
  'staleOver36h': "Today's edition isn't ready yet. Here is the latest one.",
  'retractedSaved':
      'This story was retracted after its source changed. Do not rely on it; '
      'remove it when ready.',
  'retry': 'Try again',
};

void main() {
  test('holds every string of the copy contract, word for word', () {
    for (final MapEntry(:key, :value) in _contract.entries) {
      expect(AppCopy.all[key], value, reason: key);
    }
  });

  test('lists each string once under a plain identifier', () {
    final identifier = RegExp(r'^[a-z][A-Za-z0-9]*$');
    expect(AppCopy.all, isNotEmpty);
    for (final MapEntry(:key, :value) in AppCopy.all.entries) {
      expect(key, matches(identifier));
      expect(value.trim(), value, reason: key);
      expect(value, isNotEmpty, reason: key);
    }
  });

  test('keeps every string in house style', () {
    for (final MapEntry(:key, :value) in AppCopy.all.entries) {
      expect(houseStyleProblems(value), isEmpty, reason: '$key: $value');
    }
  });

  test('no line can start with the dot between two parts', () {
    for (final MapEntry(:key, :value) in AppCopy.all.entries) {
      expect(value, isNot(contains(' ·')), reason: key);
    }
  });

  test('fills the blanks of a template', () {
    expect(AppCopy.storyPosition(2, 6), 'Story 2 of 6');
    expect(AppCopy.dockFilterCount(2), 'Filter (2)');
    expect(AppCopy.dockVisitPrepCount(1), 'Visit (1)');
    expect(AppCopy.dockVisitPrepCount(3), 'Visit (3)');
    expect(
      AppCopy.dockVisitPrepRetracted(1),
      'Visit (1), retracted story to review',
    );
    expect(
      AppCopy.dockVisitPrepRetracted(2),
      'Visit (2), retracted stories to review',
    );
    expect(
      AppCopy.dockVisitPrepRetracted(3),
      'Visit (3), retracted stories to review',
    );
    for (final count in [1, 2, 3]) {
      expect(
        AppCopy.dockVisitPrepRetracted(count),
        startsWith(AppCopy.dockVisitPrepCount(count)),
      );
    }
    expect(AppCopy.filterBannerSaved(1), 'Showing 1 saved story.');
    expect(AppCopy.filterBannerSaved(3), 'Showing 3 saved stories.');
    expect(
      AppCopy.filterBannerTopics(1, 'Breast'),
      'Showing 1 story for Breast.',
    );
    expect(
      AppCopy.filterBannerTopics(3, 'Breast, Lung'),
      'Showing 3 stories for Breast, Lung.',
    );
    expect(
      AppCopy.evidenceStep('Strong evidence', 3, 4),
      'Strong evidence, step 3 of 4',
    );
    expect(AppCopy.questionCount(12), '12 of 280 characters');
    expect(AppCopy.questionCount(42, limit: 4000), '42 of 4000 characters');
    expect(AppCopy.textTrimmed(280), 'Text past 280 characters was trimmed.');
    expect(AppCopy.textTrimmed(4000), 'Text past 4000 characters was trimmed.');
    expect(AppCopy.filterCount('Breast', 2), 'Breast (2)');
    expect(AppCopy.filterCount('Lung', 0), 'Lung (0)');
    expect(AppCopy.filterCountAccessible('Lung', 0), 'Lung, 0 stories');
    expect(AppCopy.filterCountAccessible('Breast', 1), 'Breast, 1 story');
    expect(AppCopy.filterCountAccessible('Breast', 2), 'Breast, 2 stories');
    expect(AppCopy.filterDone(0), 'Done (0 stories today)');
    expect(AppCopy.filterDone(0, savedOnly: true), 'Done (0 saved stories)');
    expect(AppCopy.filterDone(1), 'Show 1 story');
    expect(AppCopy.filterDone(1, savedOnly: true), 'Show 1 story');
    expect(AppCopy.filterDone(2), 'Show 2 stories');
    expect(AppCopy.filterDone(2, savedOnly: true), 'Show 2 stories');
    expect(AppCopy.filterDone(6), 'Show 6 stories');
    expect(AppCopy.published('5 June 2025'), 'Published 5 June 2025');
    expect(
      AppCopy.visitQuestionLabel('Exercise after treatment.'),
      '${AppCopy.privateNoteLabel}: Exercise after treatment.',
    );
    expect(
      AppCopy.visitReadStoryLabel('Exercise after treatment.'),
      '${AppCopy.visitReadStory}: Exercise after treatment.',
    );
    expect(
      AppCopy.visitSourceLinkLabel('Exercise after treatment.'),
      '${AppCopy.sourceLink}: Exercise after treatment.',
    );
    expect(
      AppCopy.visitRemoveStory('Exercise after treatment.'),
      '${AppCopy.visitRemove} Exercise after treatment.',
    );
    expect(
      AppCopy.visitRemoved('Exercise after treatment.'),
      'Removed from visit prep: Exercise after treatment.',
    );
    expect(
      AppCopy.visitRestored('Exercise after treatment.'),
      'Restored to visit prep: Exercise after treatment.',
    );
    expect(AppCopy.visitSaved('15 January 2027'), 'Saved 15 January 2027');
    expect(
      AppCopy.auditStamp(
        drafter: 'Google Gemini',
        rules: 58,
        auditors: ['Llama 4 Scout', 'Mistral Small 3.1'],
      ),
      'Drafted by Google Gemini. Checked by 58 automated checks, Llama 4 '
      'Scout, and Mistral Small 3.1.',
    );
  });

  test('refuses to fill a template with a missing or extra blank', () {
    const template = 'Story {current} of {total}';
    expect(fillCopy(template, {'current': '2', 'total': '6'}), 'Story 2 of 6');
    expect(
      () => fillCopy(template, {'current': '2'}),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      () => fillCopy(template, {'current': '2', 'total': '6', 'extra': ''}),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('never expands a blank inside a value that was filled in', () {
    expect(fillCopy('{a} {b}', {'a': '{b}', 'b': 'x'}), '{b} x');
  });

  test('says the care-team reminder in the About text', () {
    expect(AppCopy.aboutReminder, contains('care team'));
    expect(AppCopy.aboutReminder, contains('not medical advice'));
  });

  group('house style', () {
    test('accepts plain sentences', () {
      for (final good in [
        "You're all caught up for today. Rest easy.",
        'It cost \$15 (about 12 pounds).',
        'Use x != y in code.',
        'Phase 3 · Colon',
        'Temperatures of 5 °C, 50% of people, café, Łódź, α and ≥ 7.0:1.',
      ]) {
        expect(houseStyleProblems(good), isEmpty, reason: good);
      }
    });

    test('names each kind of problem', () {
      expect(houseStyleProblems('Rest \u2014 easy'), ['long dash']);
      expect(houseStyleProblems('Pages 3\u20134'), ['long dash']);
      expect(houseStyleProblems('It\u2019s here'), ['curly quote']);
      expect(houseStyleProblems('\u201cRest\u201d'), ['curly quote']);
      expect(houseStyleProblems('Rest easy!'), ['exclamation mark']);
      expect(houseStyleProblems('Rest easy \u{1F642}'), ['emoji']);
      expect(houseStyleProblems('Done \u2705'), ['emoji']);
      expect(houseStyleProblems('Love \u2764\uFE0F'), ['emoji']);
    });
  });
}
