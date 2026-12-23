import '../model/calendar_date.dart';

/// The names of the weekdays, from Monday.
const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// The names of the months, from January.
const monthNames = [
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

/// The date of an edition, such as `Wednesday, 23 December`.
String formatEditionDate(CalendarDate date) =>
    '${weekdayNames[date.weekday - 1]}, ${date.day} '
    '${monthNames[date.month - 1]}';

/// A full date, such as `23 December 2026`.
String formatLongDate(CalendarDate date) =>
    '${date.day} ${monthNames[date.month - 1]} ${date.year}';
