import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

void main() {
  group('CalendarDate', () {
    test('rejects dates that do not exist', () {
      expect(() => CalendarDate(2026, 2, 29), throwsArgumentError);
      expect(() => CalendarDate(2026, 13, 1), throwsArgumentError);
      expect(() => CalendarDate(2026, 4, 31), throwsArgumentError);
      expect(() => CalendarDate(0, 1, 1), throwsArgumentError);
      expect(CalendarDate(2028, 2, 29).day, 29);
    });

    test('parses exactly YYYY-MM-DD', () {
      expect(CalendarDate.tryParse('2026-12-15'), CalendarDate(2026, 12, 15));
      for (final bad in [
        '2026-12-5',
        '2026-2-05',
        '2026-02-30',
        '2026-12-15 ',
        '2026-12-15T00:00:00Z',
        '20261215',
        '0000-01-01',
        '',
      ]) {
        expect(CalendarDate.tryParse(bad), isNull, reason: bad);
      }
    });

    test('writes zero-padded text', () {
      expect(CalendarDate(42, 3, 4).toString(), '0042-03-04');
      expect(CalendarDate(2026, 12, 15).toString(), '2026-12-15');
    });

    test('knows weekdays and day arithmetic', () {
      final date = CalendarDate(2026, 12, 15);
      expect(date.weekday, DateTime.tuesday);
      expect(date.addDays(17), CalendarDate(2027, 1, 1));
      expect(date.addDays(-15), CalendarDate(2026, 11, 30));
      expect(CalendarDate(2028, 2, 28).addDays(1), CalendarDate(2028, 2, 29));
      expect(date.daysUntil(CalendarDate(2027, 3, 15)), 90);
      expect(CalendarDate(2027, 3, 15).daysUntil(date), -90);
    });

    test('compares and hashes by value', () {
      final a = CalendarDate(2026, 12, 15);
      final b = CalendarDate(2026, 12, 16);
      expect(a.isBefore(b), isTrue);
      expect(b.isAfter(a), isTrue);
      expect(a.compareTo(CalendarDate(2026, 12, 15)), 0);
      expect(a, CalendarDate(2026, 12, 15));
      expect(a.hashCode, CalendarDate(2026, 12, 15).hashCode);
      expect([b, a]..sort(), [a, b]);
      expect(CalendarDate(2025, 12, 31).isBefore(a), isTrue);
      expect(CalendarDate(2026, 11, 30).isBefore(a), isTrue);
    });

    test('takes the UTC date of a time', () {
      expect(
        CalendarDate.ofUtc(DateTime.utc(2026, 12, 15, 23, 59, 59)),
        CalendarDate(2026, 12, 15),
      );
    });
  });

  group('UTC timestamps', () {
    test('parse exactly YYYY-MM-DDTHH:MM:SSZ', () {
      expect(
        tryParseUtcTimestamp('2026-12-15T14:02:11Z'),
        DateTime.utc(2026, 12, 15, 14, 2, 11),
      );
      for (final bad in [
        '2026-12-15T14:02:11.5Z',
        '2026-12-15T14:02:11z',
        '2026-12-15T14:02:11+00:00',
        '2026-12-15T14:02Z',
        '2026-12-15T24:00:00Z',
        '2026-12-15T14:60:00Z',
        '2026-02-30T00:00:00Z',
        '2026-12-15 14:02:11Z',
      ]) {
        expect(tryParseUtcTimestamp(bad), isNull, reason: bad);
      }
    });

    test('format in UTC without fractions of a second', () {
      final time = DateTime.utc(2026, 1, 2, 3, 4, 5, 678);
      expect(formatUtcTimestamp(time), '2026-01-02T03:04:05Z');
      expect(formatUtcTimestamp(time.toLocal()), '2026-01-02T03:04:05Z');
    });
  });
}
