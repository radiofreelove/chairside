import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  group('houseStyleProblems exclamation marks', () {
    test('flags plain, leading, trailing, and repeated exclamation marks', () {
      for (final bad in [
        '!',
        '!leading',
        'trailing!',
        'Hello! World',
        'Wait!!',
        '<!DOCTYPE html> Hello!',
        'a != b!',
        '![alt](img)!',
      ]) {
        expect(houseStyleProblems(bad), ['exclamation mark'], reason: bad);
      }
    });

    test('allows operators, Markdown images, and HTML declarations', () {
      for (final good in [
        '',
        'a != b',
        '!=',
        '![alt](img.png)',
        '![',
        '<!DOCTYPE html>',
        '<!-- comment -->',
        '<!',
        '<!=',
        '<![CDATA[x]]>',
      ]) {
        expect(houseStyleProblems(good), isEmpty, reason: good);
      }
    });

    test('flags Unicode exclamation marks even beside allowed neighbors', () {
      for (final bad in [
        '\u00a1Hola',
        'Wide\uff01',
        'Double\u203c',
        'Interrobang\u2049',
        '<\u00a1=',
        '<\uff01[',
        '<\u203c=',
        '<\u2049[',
      ]) {
        expect(houseStyleProblems(bad), ['exclamation mark'], reason: bad);
      }
    });

    test('preserves problem ordering when multiple violations appear', () {
      expect(houseStyleProblems('One \u2014 \u201ctwo\u201d! \u{1F642}'), [
        'long dash',
        'curly quote',
        'exclamation mark',
        'emoji',
      ]);
    });
  });
}
