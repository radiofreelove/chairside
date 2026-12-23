import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/rule_sources.dart';

(String, String, double)? _part(ComparedNumber? part) => part == null
    ? null
    : (part.value, part.caption, double.parse(part.share.toStringAsFixed(4)));

void main() {
  test('reads two percentages from one sentence', () {
    final found = findComparison(
      'Everyone had finished treatment. After 5 years, 80.3% of people in an '
      'exercise program were alive and cancer-free, compared with 73.9% of '
      'people who got health-education materials.',
    );
    expect(_part(found?.first), (
      '80.3%',
      'of people in an exercise program were alive and cancer-free',
      0.803,
    ));
    expect(_part(found?.second), (
      '73.9%',
      'of people who got health-education materials',
      0.739,
    ));
  });

  test('reads counts as parts of a whole', () {
    final found = findComparison(
      'In this trial, 48 of 95 women who used scalp cooling kept most of '
      'their hair after 4 cycles, compared with 0 of 47 women who did not '
      'use it.',
    );
    expect(_part(found?.first), (
      '48 of 95',
      'women who used scalp cooling kept most of their hair after 4 cycles',
      0.5053,
    ));
    expect(_part(found?.second), ('0 of 47', 'women who did not use it', 0.0));
  });

  test('scales times to the longer one and uses the words before', () {
    final found = findComparison(lungStory().whyItMatters);
    expect(_part(found?.first), (
      'at least 19.2 months',
      'half of the people who took both drugs lived',
      1.0,
    ));
    expect(_part(found?.second), (
      '14.8 months',
      'for those who took docetaxel alone',
      0.7708,
    ));
  });

  test('keeps a hedge with its number', () {
    final found = findComparison(
      'About 74 percent of patients had no vomiting, versus nearly 45 percent '
      'given standard care.',
    );
    expect(found?.first.value, 'About 74 percent');
    expect(found?.second.value, 'nearly 45 percent');
  });

  test('finds nothing when the numbers do not match in kind', () {
    for (final text in [
      'The FDA approved the drug on Friday.',
      'About 80% of people improved, compared with 12 months before.',
      'Survival was 19.2 months, compared with 14.8 weeks for others.',
      'People lived longer, compared with 14.8 months for others.',
      'In all, 120% of people improved, compared with 45% of others.',
      'In all, 95 of 48 people improved, compared with 3 of 47 people.',
      'In all, 3 of 0 people improved, compared with 0 of 0 people.',
      'It lasted 0 months with both, compared with 0 months with one.',
      'It helped 80% of people. That was good, compared with 45% of others.',
      'It helped 80% of people, compared with 45%.',
    ]) {
      expect(findComparison(text), isNull, reason: text);
    }
  });

  test('reads thousands and decimals', () {
    final found = findComparison(
      'It helped 1,204 of 2,408 people in one group, versus 301 of 1,204 '
      'people in the other.',
    );
    expect(found?.first.value, '1,204 of 2,408');
    expect(found?.first.share, 0.5);
    expect(found?.second.share, 0.25);
  });

  test('every caption is an exact piece of the story', () {
    final text = lungStory().whyItMatters;
    final found = findComparison(text)!;
    for (final part in [found.first, found.second]) {
      expect(text, contains(part.value));
      expect(text, contains(part.caption));
    }
  });
}
