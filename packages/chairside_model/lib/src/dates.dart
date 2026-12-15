/// Strict date and time types for the edition format.
library;

final _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
final _timestampPattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})Z$',
);

/// A calendar date with no time or zone, written `YYYY-MM-DD`.
final class CalendarDate implements Comparable<CalendarDate> {
  /// Creates a date. Throws [ArgumentError] if it does not exist.
  CalendarDate(this.year, this.month, this.day) {
    final check = DateTime.utc(year, month, day);
    if (year < 1 ||
        year > 9999 ||
        check.year != year ||
        check.month != month ||
        check.day != day) {
      throw ArgumentError('Not a real date: $year-$month-$day');
    }
  }

  /// The UTC calendar date of [time].
  factory CalendarDate.ofUtc(DateTime time) {
    final utc = time.toUtc();
    return CalendarDate(utc.year, utc.month, utc.day);
  }

  final int year;
  final int month;
  final int day;

  /// Parses `YYYY-MM-DD`, or returns null if [text] is not a real date in
  /// exactly that form.
  static CalendarDate? tryParse(String text) {
    final match = _datePattern.firstMatch(text);
    if (match == null) return null;
    try {
      return CalendarDate(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      );
    } on ArgumentError {
      return null;
    }
  }

  /// Day of the week, Monday is 1 and Sunday is 7.
  int get weekday => DateTime.utc(year, month, day).weekday;

  /// Whole days from this date to [other] (negative if [other] is earlier).
  int daysUntil(CalendarDate other) => DateTime.utc(
    other.year,
    other.month,
    other.day,
  ).difference(DateTime.utc(year, month, day)).inDays;

  /// The date [days] after this one.
  CalendarDate addDays(int days) =>
      CalendarDate.ofUtc(DateTime.utc(year, month, day + days));

  bool isBefore(CalendarDate other) => compareTo(other) < 0;

  bool isAfter(CalendarDate other) => compareTo(other) > 0;

  @override
  int compareTo(CalendarDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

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

/// Parses a UTC timestamp written exactly as `YYYY-MM-DDTHH:MM:SSZ`, or
/// returns null.
DateTime? tryParseUtcTimestamp(String text) {
  final match = _timestampPattern.firstMatch(text);
  if (match == null) return null;
  final parts = [for (var i = 1; i <= 6; i++) int.parse(match[i]!)];
  final time = DateTime.utc(
    parts[0],
    parts[1],
    parts[2],
    parts[3],
    parts[4],
    parts[5],
  );
  if (time.year != parts[0] ||
      time.month != parts[1] ||
      time.day != parts[2] ||
      time.hour != parts[3] ||
      time.minute != parts[4] ||
      time.second != parts[5]) {
    return null;
  }
  return time;
}

/// Writes [time] as `YYYY-MM-DDTHH:MM:SSZ`, dropping fractions of a second.
String formatUtcTimestamp(DateTime time) {
  final utc = time.toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${CalendarDate.ofUtc(utc)}T'
      '${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}Z';
}
