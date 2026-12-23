import 'package:chairside_core/chairside_core.dart';

const _months = [
  'jan',
  'feb',
  'mar',
  'apr',
  'may',
  'jun',
  'jul',
  'aug',
  'sep',
  'oct',
  'nov',
  'dec',
];

final _dayMonthYear = RegExp(r'\b(\d{1,2})\s+([A-Za-z]{3,9})\.?\s+(\d{4})\b');
final _yearMonthDay = RegExp(r'^\s*(\d{4})-(\d{2})-(\d{2})');
final _monthDayYear = RegExp(r'^\s*(\d{1,2})/(\d{1,2})/(\d{4})\s*$');

/// The day in [text], as the publisher wrote it, or null.
///
/// It reads feed dates (`Fri, 18 Dec 2026 17:34:36 EST`), ISO dates, and dates
/// in the US order (`12/18/2026`). The time zone does not matter, because the
/// day a publisher prints is the day of publication.
CalendarDate? writtenDate(String text) {
  if (_dayMonthYear.firstMatch(text) case final match?) {
    return dateOf(match[3], match[2], match[1]);
  }
  if (_yearMonthDay.firstMatch(text) case final match?) {
    return dateOf(match[1], match[2], match[3]);
  }
  if (_monthDayYear.firstMatch(text) case final match?) {
    return dateOf(match[3], match[1], match[2]);
  }
  return null;
}

/// The day with these parts, or null when one is missing or wrong.
///
/// The [month] may be a number or an English name.
CalendarDate? dateOf(String? year, String? month, String? day) {
  if (year == null || month == null || day == null || month.isEmpty) {
    return null;
  }
  final named = month.length < 3
      ? 0
      : _months.indexOf(month.substring(0, 3).toLowerCase()) + 1;
  final number = int.tryParse(month) ?? named;
  return CalendarDate.tryParse(
    '$year-${'$number'.padLeft(2, '0')}-${day.padLeft(2, '0')}',
  );
}
