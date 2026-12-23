import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  group('CalendarDate.parse', () {
    test('accepts a zero-padded date and prints it back unchanged', () {
      expect(CalendarDate.parse('2027-01-15').toString(), '2027-01-15');
    });

    test('accepts February 29 only in leap years', () {
      expect(CalendarDate.parse('2028-02-29').day, 29);
      expect(CalendarDate.tryParse('2027-02-29'), isNull);
      expect(CalendarDate.tryParse('2100-02-29'), isNull);
      expect(CalendarDate.tryParse('2000-02-29'), isNotNull);
    });

    test('rejects dates that do not exist or are not written strictly', () {
      const bad = [
        '',
        '2027-1-15',
        '2027-01-5',
        '2027-13-01',
        '2027-00-10',
        '2027-04-31',
        '2027-01-00',
        '2027/01/15',
        ' 2027-01-15',
        '2027-01-15 ',
        '2027-01-15T00:00:00Z',
        '27-01-15',
        '+2027-01-15',
        '20270115',
        '٢٠٢٧-01-15',
      ];
      for (final value in bad) {
        expect(CalendarDate.tryParse(value), isNull, reason: '"$value"');
      }
    });
  });

  test('knows the weekday, the order, and the distance between dates', () {
    final a = CalendarDate.parse('2026-12-23');
    final b = CalendarDate.parse('2027-01-15');
    expect(a.weekday, DateTime.wednesday);
    expect(b.weekday, DateTime.friday);
    expect(a.compareTo(b), lessThan(0));
    expect(b.differenceInDays(a), 23);
    expect(a.addDays(9).toString(), '2027-01-01');
    expect(b.addDays(-15).toString(), '2026-12-31');
    expect(a, CalendarDate.parse('2026-12-23'));
    expect(a.hashCode, CalendarDate.parse('2026-12-23').hashCode);
  });

  group('parseUtcTimestamp', () {
    test('accepts whole-second UTC timestamps', () {
      final parsed = parseUtcTimestamp('2027-01-15T08:21:04Z');
      expect(parsed, DateTime.utc(2027, 1, 15, 8, 21, 4));
      expect(formatUtcTimestamp(parsed!), '2027-01-15T08:21:04Z');
    });

    test('rejects offsets, fractions, missing zones, and impossible times', () {
      const bad = [
        '2027-01-15T08:21:04',
        '2027-01-15T08:21:04+00:00',
        '2027-01-15T08:21:04.000Z',
        '2027-01-15 08:21:04Z',
        '2027-01-15T24:00:00Z',
        '2027-01-15T08:60:00Z',
        '2027-01-15T08:21:60Z',
        '2027-02-30T08:21:04Z',
        '2027-01-15T8:21:04Z',
        '2027-01-15t08:21:04z',
      ];
      for (final value in bad) {
        expect(parseUtcTimestamp(value), isNull, reason: value);
      }
    });

    test('formatting drops fractions and converts to UTC', () {
      final local = DateTime.parse('2027-01-15T10:21:04.789+02:00');
      expect(formatUtcTimestamp(local), '2027-01-15T08:21:04Z');
    });
  });
}
