import '../rules/limits.dart';

/// Every fixed string that a reader sees or hears in the app.
///
/// Dart reads these constants directly. Code generation copies [all] into
/// `ChairsideContract.swift`, so both platforms say exactly the same thing. A
/// word in braces, such as `{total}`, is a blank that a method below fills.
abstract final class AppCopy {
  /// The name under the Home Screen icon.
  static const homeScreenName = 'Chairside';

  /// The name at the top of the edition.
  static const mastheadTitle = 'Chairside';

  /// The line under the name.
  static const mastheadPresenceLine = 'Quiet company in the chair';

  /// The notice at the top of every edition.
  static const mastheadDisclaimer =
      'Automated cancer research news\u00A0· Educational only, not medical '
      'advice';

  /// The mode line under the name when showing saved stories.
  static const mastheadSaved = 'Saved stories';

  /// Where the reader is in the edition.
  static const storyPositionTemplate = 'Story {current} of {total}';

  /// The rail text on the resting end card.
  static const railEnd = "End of today's edition";

  /// The rail text on the resting end card in saved mode.
  static const railEndSaved = 'End of saved stories';

  /// The rail text on the resting end card when topic filters are active.
  static const railEndFiltered = 'End of filtered stories';

  /// What the voice says before the first paragraph.
  ///
  /// The page shows that paragraph without a label, in larger type.
  static const whyItMatters = 'Why it matters';

  /// The evidence meter in words.
  static const evidenceStepTemplate = '{label}, step {step} of {steps}';

  /// The save button before saving.
  static const saveOff = 'Save for my oncologist';

  /// The save button after saving.
  static const saveOn = 'Saved for my oncologist';

  /// The quiet nod before it is left.
  static const nodOff = 'Leave a quiet nod';

  /// The quiet nod after it is left.
  static const nodOn = 'Noted quietly';

  /// The read-aloud button when silent.
  static const listenOff = 'Listen';

  /// The read-aloud button that pauses speech while speaking.
  static const listenPause = 'Pause listening';

  /// The read-aloud button that resumes paused speech.
  static const listenResume = 'Resume listening';

  /// The read-aloud button that stops speech.
  static const listenOn = 'Stop listening';

  /// The control that opens the second layer.
  static const layerTwoToggle = 'Go deeper: study notes';

  /// What a screen reader says about this control while the notes are open.
  static const layerTwoOpen = 'Open';

  /// What a screen reader says about it while they are folded away.
  static const layerTwoClosed = 'Closed';

  /// The heading over the explanation.
  static const howItWorks = 'How it works';

  /// The heading over limits and open questions.
  static const whatsMissing = "What we still don't know";

  /// The heading over the glossary.
  static const glossaryHeading = 'Words to know';

  /// What a glossary word does when it is pressed.
  static const glossaryHint = 'Shows what this word means';

  /// The heading over the primary source.
  static const sourceHeading = 'Source';

  /// The link to the primary source.
  static const sourceLink = 'Read the original source';

  /// What the source link does.
  static const sourceLinkHint = 'Opens in your browser';

  /// When the source was published.
  static const publishedTemplate = 'Published {date}';

  /// The label on a correction note.
  static const correctionLabel = 'Correction';

  /// Who drafted a story and what checked it.
  static const auditStampTemplate =
      'Drafted by {drafter}. Checked by {rules} automated checks, {auditors}.';

  /// The label of the private question field.
  static const privateNoteLabel =
      'Question for my oncologist (up to 280 characters, private)';

  /// How much of a private text field is used.
  static const questionCountTemplate = '{count} of {limit} characters';

  /// Shown below a private text field when typed or pasted text is trimmed to
  /// its limit.
  static const textTrimmedTemplate =
      'Text past {limit} characters was trimmed.';

  /// The line at the foot of every story.
  static const verificationFooter =
      'Checked against the original source\u00A0· Not medical advice';

  /// The dock button for topics.
  static const dockFilter = 'Filter';

  /// The dock button for topics when one or more topics are active.
  static const dockFilterCountTemplate = 'Filter ({count})';

  /// The dock button for reading comfort.
  static const dockComfort = 'Comfort';

  /// The dock button for saved stories and questions.
  static const dockVisitPrep = 'Visit prep';

  /// The dock button for Visit prep when one or more saved stories were
  /// retracted.
  static const dockVisitPrepCountTemplate = 'Visit ({count})';

  /// The accessible label of the Visit prep dock button when 1 saved story was
  /// retracted.
  static const dockVisitPrepRetractedOne =
      'Visit (1), retracted story to review';

  /// The accessible label of the Visit prep dock button when multiple saved
  /// stories were retracted.
  static const dockVisitPrepRetractedManyTemplate =
      'Visit ({count}), retracted stories to review';

  /// The dock button for the publication's own facts.
  static const dockAbout = 'About';

  /// The dock button that goes back one page.
  static const dockPrevious = 'Previous';

  /// The dock button that goes on one story.
  static const dockNext = 'Next story';

  /// The dock button on the end card.
  static const dockTop = 'Back to top';

  /// The resting headline at the end of the edition.
  static const endCardHeadline = "You're all caught up for today. Rest easy.";

  /// The resting headline at the end of saved stories.
  static const endCardSavedHeadline =
      "You've reached the end of your saved stories.";

  /// The resting headline at the end of topic-filtered stories.
  static const endCardFilteredHeadline =
      "You've reached the end of your filtered stories.";

  /// The reminder at the end of the edition.
  static const endCardReminder = 'Bring any questions to your care team.';

  /// Shown while the first edition loads.
  static const loading = "Getting today's edition";

  /// Shown over a saved edition when there is no connection.
  static const offlineCached =
      "You're offline. This is the latest edition you have.";

  /// Shown when there is no connection and nothing saved.
  static const offlineEmpty =
      "You're offline, and no edition has been saved on this device yet.";

  /// Shown when a signature or the content does not check out.
  static const verifyFailed =
      "Today's edition couldn't be checked. Please try again later.";

  /// Shown over an edition more than 36 hours old.
  static const staleOver36h =
      "Today's edition isn't ready yet. Here is the latest one.";

  /// The button that asks for the edition again.
  static const retry = 'Try again';

  /// Shown while a manual check for today's edition is running.
  static const checking = "Checking for today's edition.";

  /// Shown when an edition has no stories.
  static const noStories =
      'There are no stories today. The next edition comes tomorrow.';

  /// Shown below the date of an edition without stories, when it is late or a
  /// newer one could not be read.
  static const latestIsEmpty = 'The latest edition has no stories.';

  /// The title of the topics sheet.
  static const filterTitle = 'Choose topics';

  /// How the topics sheet works.
  static const filterIntro =
      'You will see stories on the topics you choose. With none chosen, you '
      'see every story. Your choices stay on this device.';

  /// The choice that shows every story.
  static const filterAll = 'All Cancer Advances';

  /// The choice that shows saved stories.
  static const filterSaved = 'Saved';

  /// The button that clears every topic.
  static const filterClear = 'Show every topic';

  /// The button that returns from saved or filtered views to today's edition.
  static const backToToday = "Back to today's edition";

  /// Shown on each story page when one saved story is active.
  static const filterBannerSavedOne = 'Showing 1 saved story.';

  /// Shown on each story page when multiple saved stories are active.
  static const filterBannerSavedTemplate = 'Showing {count} saved stories.';

  /// Shown on each story page when one story matches active topic filters.
  static const filterBannerTopicsOneTemplate = 'Showing 1 story for {topics}.';

  /// Shown on each story page when multiple stories match active topic filters.
  static const filterBannerTopicsTemplate =
      'Showing {count} stories for {topics}.';

  /// Shown when no story matches the chosen topics.
  static const filterEmpty = 'No story today matches your topics.';

  /// A filter toggle label with its inline story count.
  static const filterCountTemplate = '{label} ({count})';

  /// The accessible label of a filter toggle with one matching story.
  static const filterCountAccessibleOneTemplate = '{label}, 1 story';

  /// The accessible label of a filter toggle with zero or multiple matching
  /// stories.
  static const filterCountAccessibleManyTemplate = '{label}, {count} stories';

  /// The close button on the filter sheet when no story matches today.
  static const filterDoneZero = 'Done (0 stories today)';

  /// The close button on the filter sheet when Saved is active with no saved
  /// stories.
  static const filterDoneSavedZero = 'Done (0 saved stories)';

  /// The close button on the filter sheet when one story matches.
  static const filterDoneOne = 'Show 1 story';

  /// The close button on the filter sheet when multiple stories match.
  static const filterDoneManyTemplate = 'Show {count} stories';

  /// The title of the comfort sheet.
  static const comfortTitle = 'Comfort';

  /// The heading over daylight and evening.
  static const comfortLook = 'Look';

  /// Follows the device's own light or dark setting.
  static const lookMatch = 'Match this device';

  /// The light look.
  static const lookDaylight = 'Daylight';

  /// The dark look.
  static const lookEvening = 'Evening';

  /// The heading over text sizes.
  static const comfortText = 'Text size';

  /// The first text size.
  static const textStandard = 'Standard';

  /// The second text size.
  static const textLarger = 'Larger';

  /// The third text size.
  static const textLargest = 'Largest';

  /// The heading over left and right.
  static const comfortHand = 'Thumb side';

  /// Keeps the main button under the right thumb.
  static const handRight = 'Right hand';

  /// Keeps the main button under the left thumb.
  static const handLeft = 'Left hand';

  /// The title of the visit prep sheet.
  static const visitTitle = 'Visit prep';

  /// What the visit prep sheet holds.
  static const visitIntro =
      'Stories you saved and questions you wrote. Everything here stays on '
      'this device unless you share or print it.';

  /// Shown when nothing is saved.
  static const visitEmpty =
      'Nothing saved yet. Save a story to bring it to your next visit.';

  /// The label of the free-text visit note.
  static const visitNoteLabel =
      'Notes for this visit (up to 4,000 characters, private)';

  /// The button that shares visit prep as text.
  static const visitShare = 'Share';

  /// The button that prints visit prep.
  static const visitPrint = 'Print';

  /// The button that removes a saved story.
  static const visitRemove = 'Remove';

  /// The inline prompt before removing a saved story that has a private question.
  static const visitRemoveConfirmQuestion =
      'Remove this story and its question?';

  /// The inline prompt before removing a saved story from an earlier edition.
  static const visitRemoveConfirmPrior = 'Remove this saved story?';

  /// The button that cancels removing a saved story.
  static const visitKeepSaved = 'Keep saved';

  /// The button that confirms removing a saved story.
  static const visitConfirmRemove = 'Remove story';

  /// Shown in the inline undo bar after a saved story is removed.
  static const visitUndoNotice = 'Removed from Visit prep';

  /// The button that restores the most recently removed saved story.
  static const visitUndo = 'Undo';

  /// The button that opens a saved story in the main deck.
  static const visitReadStory = 'Read story';

  /// The accessible label of a saved story's private question field.
  static const visitQuestionLabelTemplate = '$privateNoteLabel: {headline}';

  /// The accessible label of the button that opens a specific saved story.
  static const visitReadStoryLabelTemplate = '$visitReadStory: {headline}';

  /// The accessible label of the source link for a specific saved story.
  static const visitSourceLinkLabelTemplate = '$sourceLink: {headline}';

  /// The accessible label of the button that removes a specific saved story.
  static const visitRemoveStoryTemplate = '$visitRemove {headline}';

  /// Announced after a saved story is removed from visit prep.
  static const visitRemovedTemplate = 'Removed from visit prep: {headline}';

  /// Announced after a removed saved story is restored to visit prep.
  static const visitRestoredTemplate = 'Restored to visit prep: {headline}';

  /// When a story was saved, shown on its visit prep card.
  static const visitSavedTemplate = 'Saved {date}';

  /// The heading over saved stories in the printed page.
  static const visitStories = 'Saved stories';

  /// The label before a question in the printed page.
  static const visitQuestion = 'My question';

  /// The heading over the visit note in the printed page.
  static const visitNotes = 'Notes for this visit';

  /// When the printed page was made.
  static const visitMadeTemplate = 'Made with Chairside on {date}';

  /// Shown on a saved story whose source changed.
  static const retractedSaved =
      'This story was retracted after its source changed. Do not rely on it; '
      'remove it when ready.';

  /// Shown on the main screen when at least one saved story was retracted.
  static const retractedSavedNotice =
      'A story you saved for Visit prep was retracted. It will not be included '
      'when you share or print.';

  /// The button in the main-screen retraction notice that opens visit prep.
  static const reviewVisitPrep = 'Review Visit prep';

  /// Shown above Share and Print in visit prep when retracted stories exist.
  static const visitRetractedExcluded =
      'Retracted stories are left out when you share or print.';

  /// Shown in visit prep when only retracted stories remain and the visit note
  /// is empty.
  static const visitRetractedOnly =
      'Retracted stories are left out when you share or print. Add a visit '
      'note or save an active story to share or print.';

  /// Label above a saved question on a retracted story.
  static const retractedQuestionLabel =
      'Saved question (not included when you share or print)';

  /// The title of the about sheet.
  static const aboutTitle = 'About Chairside';

  /// What Chairside is.
  static const aboutWhat =
      'Chairside is a short daily edition of cancer research news for people '
      'in treatment and the people beside them. It holds six stories at most, '
      'and then it ends.';

  /// How a story is made.
  static const aboutMethod =
      'Google Gemini drafts each story from public source text. Automated '
      'checks verify every number, unit, study outcome, and comparison against '
      'that source. Two independent AI models from other companies check the '
      'claims and the balance. A story is published only when every check '
      'passes.';

  /// What people do and do not do.
  static const aboutPeople =
      'No person reads each story before it is published. A human editor '
      'handles corrections, retractions, and errors that readers report.';

  /// What happens to reader data.
  static const aboutPrivacy =
      'What you save, write, and choose stays on this device. The app makes '
      'one request, for the daily edition, and it sends nothing about you.';

  /// The care-team reminder in the about sheet.
  static const aboutReminder =
      'Chairside is educational and is not medical advice. Bring any questions '
      'to your care team.';

  /// The link to the full method.
  static const aboutMethodLink = 'Read the full method';

  /// The link to published corrections.
  static const aboutCorrectionsLink = 'See corrections';

  /// The link to the privacy policy.
  static const aboutPrivacyLink = 'Read the privacy policy';

  /// The link that opens a new email about an error.
  static const aboutReport = 'Report an error by email';

  /// The button that closes a sheet.
  static const sheetClose = 'Done';

  /// Where the reader is, such as `Story 2 of 6`.
  static String storyPosition(int current, int total) => fillCopy(
    storyPositionTemplate,
    {'current': '$current', 'total': '$total'},
  );

  /// The dock Filter label when [count] topics are active.
  static String dockFilterCount(int count) =>
      fillCopy(dockFilterCountTemplate, {'count': '$count'});

  /// The dock Visit prep label when [count] saved stories were retracted.
  static String dockVisitPrepCount(int count) =>
      fillCopy(dockVisitPrepCountTemplate, {'count': '$count'});

  /// The accessible label of the dock Visit prep button when [count] saved
  /// stories were retracted.
  static String dockVisitPrepRetracted(int count) => count == 1
      ? dockVisitPrepRetractedOne
      : fillCopy(dockVisitPrepRetractedManyTemplate, {'count': '$count'});

  /// The active banner text when [count] saved stories are shown.
  static String filterBannerSaved(int count) => count == 1
      ? filterBannerSavedOne
      : fillCopy(filterBannerSavedTemplate, {'count': '$count'});

  /// The active banner text when 1 story matches [topics].
  static String filterBannerTopicsOne(String topics) =>
      fillCopy(filterBannerTopicsOneTemplate, {'topics': topics});

  /// The active banner text when [count] stories match [topics].
  static String filterBannerTopics(int count, String topics) => count == 1
      ? filterBannerTopicsOne(topics)
      : fillCopy(filterBannerTopicsTemplate, {
          'count': '$count',
          'topics': topics,
        });

  /// The evidence meter in words, such as `Strong evidence, step 3 of 4`.
  static String evidenceStep(String label, int step, int steps) => fillCopy(
    evidenceStepTemplate,
    {'label': label, 'step': '$step', 'steps': '$steps'},
  );

  /// When the source was published, such as `Published 5 June 2025`.
  static String published(String date) =>
      fillCopy(publishedTemplate, {'date': date});

  /// When the printed page was made.
  static String visitMade(String date) =>
      fillCopy(visitMadeTemplate, {'date': date});

  /// The accessible label of the private question field for [headline].
  static String visitQuestionLabel(String headline) =>
      fillCopy(visitQuestionLabelTemplate, {'headline': headline});

  /// The accessible label of the read story button for [headline].
  static String visitReadStoryLabel(String headline) =>
      fillCopy(visitReadStoryLabelTemplate, {'headline': headline});

  /// The accessible label of the source link for [headline].
  static String visitSourceLinkLabel(String headline) =>
      fillCopy(visitSourceLinkLabelTemplate, {'headline': headline});

  /// The accessible label of the remove button for [headline].
  static String visitRemoveStory(String headline) =>
      fillCopy(visitRemoveStoryTemplate, {'headline': headline});

  /// What assistive technology announces after [headline] is removed.
  static String visitRemoved(String headline) =>
      fillCopy(visitRemovedTemplate, {'headline': headline});

  /// What assistive technology announces after [headline] is restored.
  static String visitRestored(String headline) =>
      fillCopy(visitRestoredTemplate, {'headline': headline});

  /// When a story was saved, such as `Saved 15 January 2027`.
  static String visitSaved(String date) =>
      fillCopy(visitSavedTemplate, {'date': date});

  /// How many characters of a private text field are used.
  static String questionCount(int count, {int limit = maxQuestionLength}) =>
      fillCopy(questionCountTemplate, {'count': '$count', 'limit': '$limit'});

  /// Shown when text typed or pasted into a private field exceeds [limit].
  static String textTrimmed(int limit) =>
      fillCopy(textTrimmedTemplate, {'limit': '$limit'});

  /// A filter toggle label with its inline story count, such as `Breast (2)`.
  static String filterCount(String label, int count) =>
      fillCopy(filterCountTemplate, {'label': label, 'count': '$count'});

  /// The accessible label of a filter toggle with its story count, such as
  /// `Breast, 2 stories` or `Lung, 0 stories`.
  static String filterCountAccessible(String label, int count) => count == 1
      ? fillCopy(filterCountAccessibleOneTemplate, {'label': label})
      : fillCopy(filterCountAccessibleManyTemplate, {
          'label': label,
          'count': '$count',
        });

  /// The close button label on the filter sheet for [count] matching stories.
  ///
  /// When [savedOnly] is true and [count] is zero, returns
  /// [filterDoneSavedZero] instead of [filterDoneZero].
  static String filterDone(int count, {bool savedOnly = false}) =>
      switch (count) {
        0 => savedOnly ? filterDoneSavedZero : filterDoneZero,
        1 => filterDoneOne,
        _ => fillCopy(filterDoneManyTemplate, {'count': '$count'}),
      };

  /// Who drafted a story and what checked it.
  static String auditStamp({
    required String drafter,
    required int rules,
    required List<String> auditors,
  }) => fillCopy(auditStampTemplate, {
    'drafter': drafter,
    'rules': '$rules',
    'auditors': auditors.length < 2
        ? 'and ${auditors.join()}'
        : '${auditors.take(auditors.length - 1).join(', ')}, and '
              '${auditors.last}',
  });

  /// Every string by its key, in the order that generated files use.
  static const all = <String, String>{
    'homeScreenName': homeScreenName,
    'mastheadTitle': mastheadTitle,
    'mastheadPresenceLine': mastheadPresenceLine,
    'mastheadDisclaimer': mastheadDisclaimer,
    'mastheadSaved': mastheadSaved,
    'storyPosition': storyPositionTemplate,
    'railEnd': railEnd,
    'railEndSaved': railEndSaved,
    'railEndFiltered': railEndFiltered,
    'whyItMatters': whyItMatters,
    'evidenceStep': evidenceStepTemplate,
    'saveOff': saveOff,
    'saveOn': saveOn,
    'nodOff': nodOff,
    'nodOn': nodOn,
    'listenOff': listenOff,
    'listenPause': listenPause,
    'listenResume': listenResume,
    'listenOn': listenOn,
    'layerTwoToggle': layerTwoToggle,
    'layerTwoOpen': layerTwoOpen,
    'layerTwoClosed': layerTwoClosed,
    'howItWorks': howItWorks,
    'whatsMissing': whatsMissing,
    'glossaryHeading': glossaryHeading,
    'glossaryHint': glossaryHint,
    'sourceHeading': sourceHeading,
    'sourceLink': sourceLink,
    'sourceLinkHint': sourceLinkHint,
    'published': publishedTemplate,
    'correctionLabel': correctionLabel,
    'auditStamp': auditStampTemplate,
    'privateNoteLabel': privateNoteLabel,
    'questionCount': questionCountTemplate,
    'textTrimmed': textTrimmedTemplate,
    'verificationFooter': verificationFooter,
    'dockFilter': dockFilter,
    'dockFilterCount': dockFilterCountTemplate,
    'dockComfort': dockComfort,
    'dockVisitPrep': dockVisitPrep,
    'dockVisitPrepCount': dockVisitPrepCountTemplate,
    'dockVisitPrepRetractedOne': dockVisitPrepRetractedOne,
    'dockVisitPrepRetractedMany': dockVisitPrepRetractedManyTemplate,
    'dockAbout': dockAbout,
    'dockPrevious': dockPrevious,
    'dockNext': dockNext,
    'dockTop': dockTop,
    'endCardHeadline': endCardHeadline,
    'endCardSavedHeadline': endCardSavedHeadline,
    'endCardFilteredHeadline': endCardFilteredHeadline,
    'endCardReminder': endCardReminder,
    'loading': loading,
    'offlineCached': offlineCached,
    'offlineEmpty': offlineEmpty,
    'verifyFailed': verifyFailed,
    'staleOver36h': staleOver36h,
    'retry': retry,
    'checking': checking,
    'noStories': noStories,
    'latestIsEmpty': latestIsEmpty,
    'filterTitle': filterTitle,
    'filterIntro': filterIntro,
    'filterAll': filterAll,
    'filterSaved': filterSaved,
    'filterClear': filterClear,
    'backToToday': backToToday,
    'filterBannerSavedOne': filterBannerSavedOne,
    'filterBannerSaved': filterBannerSavedTemplate,
    'filterBannerTopicsOne': filterBannerTopicsOneTemplate,
    'filterBannerTopics': filterBannerTopicsTemplate,
    'filterEmpty': filterEmpty,
    'filterCount': filterCountTemplate,
    'filterCountAccessibleOne': filterCountAccessibleOneTemplate,
    'filterCountAccessibleMany': filterCountAccessibleManyTemplate,
    'filterDoneZero': filterDoneZero,
    'filterDoneSavedZero': filterDoneSavedZero,
    'filterDoneOne': filterDoneOne,
    'filterDoneMany': filterDoneManyTemplate,
    'comfortTitle': comfortTitle,
    'comfortLook': comfortLook,
    'lookMatch': lookMatch,
    'lookDaylight': lookDaylight,
    'lookEvening': lookEvening,
    'comfortText': comfortText,
    'textStandard': textStandard,
    'textLarger': textLarger,
    'textLargest': textLargest,
    'comfortHand': comfortHand,
    'handRight': handRight,
    'handLeft': handLeft,
    'visitTitle': visitTitle,
    'visitIntro': visitIntro,
    'visitEmpty': visitEmpty,
    'visitNoteLabel': visitNoteLabel,
    'visitShare': visitShare,
    'visitPrint': visitPrint,
    'visitRemove': visitRemove,
    'visitRemoveConfirmQuestion': visitRemoveConfirmQuestion,
    'visitRemoveConfirmPrior': visitRemoveConfirmPrior,
    'visitKeepSaved': visitKeepSaved,
    'visitConfirmRemove': visitConfirmRemove,
    'visitUndoNotice': visitUndoNotice,
    'visitUndo': visitUndo,
    'visitReadStory': visitReadStory,
    'visitQuestionLabel': visitQuestionLabelTemplate,
    'visitReadStoryLabel': visitReadStoryLabelTemplate,
    'visitSourceLinkLabel': visitSourceLinkLabelTemplate,
    'visitRemoveStory': visitRemoveStoryTemplate,
    'visitRemoved': visitRemovedTemplate,
    'visitRestored': visitRestoredTemplate,
    'visitSaved': visitSavedTemplate,
    'visitStories': visitStories,
    'visitQuestion': visitQuestion,
    'visitNotes': visitNotes,
    'visitMade': visitMadeTemplate,
    'retractedSaved': retractedSaved,
    'retractedSavedNotice': retractedSavedNotice,
    'reviewVisitPrep': reviewVisitPrep,
    'visitRetractedExcluded': visitRetractedExcluded,
    'visitRetractedOnly': visitRetractedOnly,
    'retractedQuestionLabel': retractedQuestionLabel,
    'aboutTitle': aboutTitle,
    'aboutWhat': aboutWhat,
    'aboutMethod': aboutMethod,
    'aboutPeople': aboutPeople,
    'aboutPrivacy': aboutPrivacy,
    'aboutReminder': aboutReminder,
    'aboutMethodLink': aboutMethodLink,
    'aboutCorrectionsLink': aboutCorrectionsLink,
    'aboutPrivacyLink': aboutPrivacyLink,
    'aboutReport': aboutReport,
    'sheetClose': sheetClose,
  };
}

final _blank = RegExp(r'\{([a-z]+)\}');

/// The names of the blanks in [template], in order.
List<String> copyBlanks(String template) => [
  for (final match in _blank.allMatches(template)) match[1]!,
];

/// Fills every blank in [template] from [values].
///
/// Throws an [ArgumentError] when a blank has no value or a value has no
/// blank. Text inside a value is never treated as another blank.
String fillCopy(String template, Map<String, String> values) {
  final blanks = copyBlanks(template).toSet();
  if (blanks.length != values.length || !blanks.every(values.containsKey)) {
    throw ArgumentError.value(values, 'values', 'expected exactly $blanks');
  }
  return template.replaceAllMapped(_blank, (match) => values[match[1]]!);
}
