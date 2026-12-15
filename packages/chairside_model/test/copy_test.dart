import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

/// Characters the house style does not allow in app copy: curly quotes, en
/// and em dashes, and the exclamation mark.
final _banned = RegExp('[\u2018\u2019\u201C\u201D\u2013\u2014!]');

bool _isEmoji(int rune) =>
    (rune >= 0x1F000 && rune <= 0x1FAFF) ||
    (rune >= 0x2600 && rune <= 0x27BF) ||
    rune == 0xFE0F;

void main() {
  test('every string follows the house style', () {
    for (final MapEntry(key: name, value: text) in AppCopy.all.entries) {
      expect(_banned.hasMatch(text), isFalse, reason: name);
      expect(text.runes.any(_isEmoji), isFalse, reason: name);
      expect(text.trim(), text, reason: name);
      expect(text, isNot(contains('  ')), reason: name);
    }
  });

  test('the fixed strings match the design system', () {
    expect(AppCopy.appName, 'Chairside');
    expect(AppCopy.presenceLine, 'Curated for quiet company in the chair');
    expect(
      AppCopy.disclaimer,
      'Curated oncology research summaries \u00B7 '
      'Educational only, not medical advice',
    );
    expect(AppCopy.endCardTitle, "You're all caught up for today. Rest easy.");
    expect(AppCopy.endCardReminder, 'Bring any questions to your care team.');
    expect(
      AppCopy.offlineWithCache,
      "You're offline. This is the latest edition you have.",
    );
    expect(
      AppCopy.editionCheckFailed,
      "Today's edition couldn't be checked. Please try again later.",
    );
    expect(
      AppCopy.editionStale,
      "Today's edition isn't ready yet. Here is the latest one.",
    );
    expect(AppCopy.questionMaxCharacters, 280);
  });

  test('every string appears in the design system page', () {
    // `dart test` runs in the package root; the page is two folders up.
    final page = File('../../docs/design-system.md').readAsStringSync();
    for (final MapEntry(key: name, value: text) in AppCopy.all.entries) {
      expect(page, contains(text), reason: name);
    }
  });

  test('the home-screen name carries no medical words', () {
    expect(AppCopy.appName.toLowerCase(), isNot(contains('cancer')));
    expect(AppCopy.appName.toLowerCase(), isNot(contains('onco')));
  });

  test('filter labels in the copy match the feed filters', () {
    expect(const AllCancerAdvances().label, AppCopy.allCancerAdvances);
    expect(const SavedStories().label, AppCopy.savedFilter);
  });

  test('AppCopy.all lists each string once', () {
    expect(AppCopy.all.values.toSet(), hasLength(AppCopy.all.length));
  });

  group('formatEditionDate', () {
    test('writes the weekday, day and month', () {
      expect(
        formatEditionDate(CalendarDate(2026, 12, 15)),
        'Tuesday, 15 December',
      );
      expect(formatEditionDate(CalendarDate(2027, 1, 1)), 'Friday, 1 January');
      expect(
        formatEditionDate(CalendarDate(2028, 2, 29)),
        'Tuesday, 29 February',
      );
      expect(
        formatEditionDate(CalendarDate(2026, 12, 20)),
        'Sunday, 20 December',
      );
    });
  });
}
