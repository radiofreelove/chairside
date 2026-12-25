import 'package:meta/meta.dart';

/// A calendar day with no time and no time zone, written `YYYY-MM-DD`.
///
/// Editions, sources, and corrections all use this strict form. Parsing never
/// guesses: a day that does not exist, or a value with extra characters, is
/// rejected.
@immutable
final class CalendarDate implements Comparable<CalendarDate> {
  const CalendarDate._(this.year, this.month, this.day);

  /// Reads a strict `YYYY-MM-DD` date.
  ///
  /// Throws a [FormatException] when [value] is not a real date in that form.
  factory CalendarDate.parse(String value) =>
      tryParse(value) ??
      (throw FormatException('Not a YYYY-MM-DD calendar date', value));

  /// The UTC calendar day that contains [instant].
  factory CalendarDate.fromInstant(DateTime instant) {
    final utc = instant.toUtc();
    return CalendarDate._(utc.year, utc.month, utc.day);
  }

  /// Reads a strict `YYYY-MM-DD` date, or returns null when it is not one.
  static CalendarDate? tryParse(String value) {
    if (value.length != 10 ||
        value.codeUnitAt(4) != _hyphen ||
        value.codeUnitAt(7) != _hyphen) {
      return null;
    }
    final year = _digits(value, 0, 4);
    final month = _digits(value, 5, 7);
    final day = _digits(value, 8, 10);
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > daysInMonth(year, month)) return null;
    return CalendarDate._(year, month, day);
  }

  /// The number of days in [month] of [year].
  static int daysInMonth(int year, int month) => switch (month) {
    2 => _isLeapYear(year) ? 29 : 28,
    4 || 6 || 9 || 11 => 30,
    _ => 31,
  };

  /// The four-digit year.
  final int year;

  /// The month, from 1 to 12.
  final int month;

  /// The day of the month, from 1.
  final int day;

  /// The weekday, from [DateTime.monday] (1) to [DateTime.sunday] (7).
  int get weekday => _utc.weekday;

  DateTime get _utc => DateTime.utc(year, month, day);

  /// The first moment of this day in UTC.
  DateTime get startUtc => _utc;

  /// The number of whole days from [other] to this date.
  int differenceInDays(CalendarDate other) =>
      _utc.difference(other._utc).inDays;

  /// The date [days] after this one, or before it when [days] is negative.
  CalendarDate addDays(int days) =>
      CalendarDate.fromInstant(DateTime.utc(year, month, day + days));

  @override
  int compareTo(CalendarDate other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) =>
      other is CalendarDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}

/// Reads a strict `YYYY-MM-DDTHH:MM:SSZ` timestamp, or returns null.
///
/// Offsets, fractions of a second, and lowercase letters are rejected so that
/// Dart and Swift accept exactly the same text.
DateTime? parseUtcTimestamp(String value) {
  if (value.length != 20 ||
      value.codeUnitAt(10) != 0x54 ||
      value.codeUnitAt(13) != _colon ||
      value.codeUnitAt(16) != _colon ||
      value.codeUnitAt(19) != 0x5a) {
    return null;
  }
  final date = CalendarDate.tryParse(value.substring(0, 10));
  final hour = _digits(value, 11, 13);
  final minute = _digits(value, 14, 16);
  final second = _digits(value, 17, 19);
  if (date == null || hour == null || minute == null || second == null) {
    return null;
  }
  if (hour > 23 || minute > 59 || second > 59) return null;
  return DateTime.utc(date.year, date.month, date.day, hour, minute, second);
}

/// Writes [instant] as a whole-second UTC timestamp, `YYYY-MM-DDTHH:MM:SSZ`.
String formatUtcTimestamp(DateTime instant) {
  final utc = instant.toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${CalendarDate.fromInstant(utc)}'
      'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}Z';
}

/// The whole-second UTC Unix timestamp for [instant], floored toward negative
/// infinity.
int utcEpochSecond(DateTime instant) {
  final us = instant.microsecondsSinceEpoch;
  return (us - (us % Duration.microsecondsPerSecond)) ~/
      Duration.microsecondsPerSecond;
}

const _hyphen = 0x2d;
const _colon = 0x3a;

bool _isLeapYear(int year) =>
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

int? _digits(String value, int start, int end) {
  var result = 0;
  for (var i = start; i < end; i++) {
    final digit = value.codeUnitAt(i) - 0x30;
    if (digit < 0 || digit > 9) return null;
    result = result * 10 + digit;
  }
  return result;
}
