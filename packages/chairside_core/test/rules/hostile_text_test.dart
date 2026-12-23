import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';

void main() {
  // Each of these once made a pattern scan the whole text for every match.
  const seeds = {
    'joined letters': 'a-b-c-',
    'a list of numbers': '1, 2, 3 and 4 to 5, ',
    'number words': 'a hundred and twenty thousand ',
    'negations': "didn't not no without ",
    'open brackets': '((((',
  };

  seeds.forEach((name, seed) {
    test('20,000 characters of $name are checked quickly', () {
      final source = record(text: seed * (20000 ~/ seed.length));
      final watch = Stopwatch()..start();
      checkPrefilter(source);
      checkDraft(quietStory(), source);
      provesLongerSurvival(source);
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });
}
