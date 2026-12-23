import 'dart:math' as math;

import 'package:meta/meta.dart';

/// A number with its unit, and any hedge in front of it.
///
/// The groups are the hedge, the number, the unit, and the whole for counts
/// such as `48 of 95`. Word edges are spelled out because `\b` treats letters
/// outside ASCII differently in Dart and in Swift.
const comparedQuantityPattern =
    '(?:(about|nearly|almost|only|just|around|roughly|at least|at most|up to|'
    'more than|less than|fewer than) )?'
    r'(?<![A-Za-z0-9_])([0-9]+(?:,[0-9]{3})*(?:\.[0-9]+)?)'
    '(?:(%)| (percent|years?|months?|weeks?|days?)(?![A-Za-z0-9_])|'
    ' of ([0-9]+(?:,[0-9]{3})*)(?![A-Za-z0-9_]))';

/// The words that compare one number with the next.
const comparisonConnectorPattern =
    ',? (?:compared with|compared to|versus|vs) ';

/// The end of a sentence. A decimal point is not one.
const sentenceEndPattern = r'[.;?](?= |$)';

final _quantity = RegExp(comparedQuantityPattern, caseSensitive: false);
final _connector = RegExp(comparisonConnectorPattern);
final _sentenceEnd = RegExp(sentenceEndPattern);

/// One side of a comparison, in the story's own words.
@immutable
final class ComparedNumber {
  /// Creates one side.
  const ComparedNumber({
    required this.value,
    required this.caption,
    required this.share,
  });

  /// The number as the story writes it, such as `80.3%`.
  final String value;

  /// Who or what it describes, cut from the same sentence.
  final String caption;

  /// How much of the bar to fill, from 0 to 1.
  final double share;
}

/// Two numbers that one sentence sets side by side.
@immutable
final class NumberComparison {
  /// Creates a comparison.
  const NumberComparison(this.first, this.second);

  /// The number before the connecting words.
  final ComparedNumber first;

  /// The number after them.
  final ComparedNumber second;
}

/// Finds two numbers of the same kind that [text] compares, or null.
///
/// Percentages and counts fill their share of the whole. Times fill their
/// share of the longer time. Every word comes from [text], so the bars can
/// never say something that the story does not.
NumberComparison? findComparison(String text) {
  for (final connector in _connector.allMatches(text)) {
    final second = _quantity.matchAsPrefix(text, connector.end);
    if (second == null) continue;
    final start = _sentenceStart(text, connector.start);
    final before = text.substring(start, connector.start);
    final first = _quantity
        .allMatches(before)
        .where((match) => _kind(match) == _kind(second))
        .lastOrNull;
    if (first == null) continue;

    final shares = _shares(first, second);
    final captions = (
      _captionAround(before, first),
      _captionAfter(text, second.end),
    );
    if (shares == null || captions.$1.isEmpty || captions.$2.isEmpty) continue;
    return NumberComparison(
      ComparedNumber(value: first[0]!, caption: captions.$1, share: shares.$1),
      ComparedNumber(value: second[0]!, caption: captions.$2, share: shares.$2),
    );
  }
  return null;
}

int _sentenceStart(String text, int before) {
  var start = 0;
  for (final end in _sentenceEnd.allMatches(text)) {
    if (end.start >= before) break;
    start = end.end;
  }
  return start;
}

String _kind(Match match) {
  if (match[3] != null) return 'percent';
  final unit = match[4];
  if (unit == null) return 'count';
  final lower = unit.toLowerCase();
  return lower.endsWith('s') ? lower.substring(0, lower.length - 1) : lower;
}

double _number(String digits) => double.parse(digits.replaceAll(',', ''));

(double, double)? _shares(Match first, Match second) {
  final a = _number(first[2]!);
  final b = _number(second[2]!);
  switch (_kind(first)) {
    case 'percent':
      return a > 100 || b > 100 ? null : (a / 100, b / 100);
    case 'count':
      final wholeA = _number(first[5]!);
      final wholeB = _number(second[5]!);
      if (wholeA == 0 || wholeB == 0 || a > wholeA || b > wholeB) return null;
      return (a / wholeA, b / wholeB);
    default:
      final longer = math.max(a, b);
      return longer == 0 ? null : (a / longer, b / longer);
  }
}

/// The words after the first number, or before it when there are none after.
String _captionAround(String clause, Match number) {
  final after = _trim(clause.substring(number.end));
  if (after.isNotEmpty) return after;
  final before = _trim(clause.substring(0, number.start));
  return before.substring(before.lastIndexOf(', ') + 1).trim();
}

String _captionAfter(String text, int from) {
  final end = _sentenceEnd.allMatches(text, from).firstOrNull?.start;
  return _trim(text.substring(from, end));
}

String _trim(String words) => words.replaceAll(RegExp('^[ ,]+|[ ,]+\$'), '');
