/// The app's fixed words, from docs/design-system.md.
///
/// Changing a string here needs the same change in the design system page
/// first. Tests hold every string to the house style.
library;

import 'dates.dart';

/// Fixed app copy.
abstract final class AppCopy {
  static const String appName = 'Chairside';
  static const String presenceLine = 'Curated for quiet company in the chair';
  static const String disclaimer =
      'Curated oncology research summaries \u00B7 '
      'Educational only, not medical advice';

  static const String endCardTitle =
      "You're all caught up for today. Rest easy.";
  static const String endCardReminder =
      'Bring any questions to your care team.';

  static const String nodAction = 'Leave a quiet nod';
  static const String nodActiveAction = 'Noted quietly';
  static const String saveAction = 'Save for my oncologist';
  static const String saveActiveAction = 'Saved for my oncologist';
  static const String listenAction = 'Listen';
  static const String listenActiveAction = 'Stop listening';
  static const String studyNotes = 'Study notes';
  static const String questionLabel = 'Question for my oncologist';

  /// The most characters a reader's question may hold.
  static const int questionMaxCharacters = 280;

  static const String filterButton = 'Filter';
  static const String comfortButton = 'Comfort';
  static const String visitPrepButton = 'Visit prep';
  static const String aboutButton = 'About';
  static const String nextCardButton = 'Next card';
  static const String backToTopButton = 'Back to top';

  static const String filterSheetTitle = 'Diagnosis filter';
  static const String allCancerAdvances = 'All Cancer Advances';
  static const String savedFilter = 'Saved';

  static const String comfortSheetTitle = 'Comfort settings';
  static const String paletteSetting = 'Palette';
  static const String textSizeSetting = 'Text size';
  static const String thumbBarSetting = 'Thumb bar';

  static const String visitSheetTitle = 'Clinic Visit Prep';
  static const String shareVisitList = 'Share visit list';
  static const String printVisitList = 'Print visit list';

  static const String aboutSheetTitle = 'About, safety & editorial standards';

  static const String offlineWithCache =
      "You're offline. This is the latest edition you have.";
  static const String offlineNoCache =
      "You're offline, and no edition has been saved on this device yet.";
  static const String editionCheckFailed =
      "Today's edition couldn't be checked. Please try again later.";
  static const String editionStale =
      "Today's edition isn't ready yet. Here is the latest one.";
  static const String storyRetractedNotice =
      'This story was retracted after its source changed. '
      'Do not rely on it; remove it when ready.';
  static const String tryAgain = 'Try again';

  /// Every string above, by name, for tests and reviews.
  static const Map<String, String> all = {
    'appName': appName,
    'presenceLine': presenceLine,
    'disclaimer': disclaimer,
    'endCardTitle': endCardTitle,
    'endCardReminder': endCardReminder,
    'nodAction': nodAction,
    'nodActiveAction': nodActiveAction,
    'saveAction': saveAction,
    'saveActiveAction': saveActiveAction,
    'listenAction': listenAction,
    'listenActiveAction': listenActiveAction,
    'studyNotes': studyNotes,
    'questionLabel': questionLabel,
    'filterButton': filterButton,
    'comfortButton': comfortButton,
    'visitPrepButton': visitPrepButton,
    'aboutButton': aboutButton,
    'nextCardButton': nextCardButton,
    'backToTopButton': backToTopButton,
    'filterSheetTitle': filterSheetTitle,
    'allCancerAdvances': allCancerAdvances,
    'savedFilter': savedFilter,
    'comfortSheetTitle': comfortSheetTitle,
    'paletteSetting': paletteSetting,
    'textSizeSetting': textSizeSetting,
    'thumbBarSetting': thumbBarSetting,
    'visitSheetTitle': visitSheetTitle,
    'shareVisitList': shareVisitList,
    'printVisitList': printVisitList,
    'aboutSheetTitle': aboutSheetTitle,
    'offlineWithCache': offlineWithCache,
    'offlineNoCache': offlineNoCache,
    'editionCheckFailed': editionCheckFailed,
    'editionStale': editionStale,
    'storyRetractedNotice': storyRetractedNotice,
    'tryAgain': tryAgain,
  };
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The edition date as readers see it, for example "Tuesday, 15 December".
String formatEditionDate(CalendarDate date) =>
    '${_weekdays[date.weekday - 1]}, ${date.day} ${_months[date.month - 1]}';
