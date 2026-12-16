/// Numbers, endpoints and comparisons in a draft, and where the same ones
/// appear in its source.
///
/// A reading aid beside the rules, built from the rules' own parsers: a
/// mark is "found" when the source has a number with the same value and
/// unit, names the same endpoint, or compares the same two things. The
/// grounding rules decide what passes; they also allow some numbers this
/// does not mark as found, such as a hazard ratio's complement in a
/// sentence framed as a relative reduction.
library;

import 'package:chairside_rules/chairside_rules.dart';

/// What the source holds, worked out once per source.
final class SourceFacts {
  SourceFacts._(this.numberKeys, this.families, this.pairs);

  factory SourceFacts.of(String text) => SourceFacts._(
    {for (final number in findNumbers(text)) ...number.keys},
    {
      for (final sentence in splitSentences(text))
        for (final mention in endpointMentions(sentence)) mention.family,
    },
    comparatorPairs(text, includeComparedWith: true),
  );

  final Set<String> numberKeys;
  final Set<EndpointFamily> families;
  final List<ComparatorPair> pairs;
}

/// What to highlight in the source.
sealed class SourceFocus {
  const SourceFocus();

  /// Where it appears in one paragraph of the source, as start and end
  /// offsets.
  List<(int, int)> rangesIn(String paragraph);

  /// Plain words for the focus, for screen readers and the source pane.
  String get label;
}

final class NumberFocus extends SourceFocus {
  const NumberFocus(this.text, this.keys);

  final String text;
  final Set<String> keys;

  @override
  List<(int, int)> rangesIn(String paragraph) => [
    for (final mark in _numberMarks(paragraph, keys))
      if (mark.found) (mark.start, mark.end),
  ];

  @override
  String get label => 'the number $text';
}

final class EndpointFocus extends SourceFocus {
  const EndpointFocus(this.family);

  final EndpointFamily family;

  @override
  List<(int, int)> rangesIn(String paragraph) => [
    for (final (sentenceStart, sentence) in _sentences(paragraph))
      for (final mention in endpointMentions(sentence))
        if (mention.family == family)
          (sentenceStart + mention.start, sentenceStart + mention.end),
  ];

  @override
  String get label => family.description;
}

final class ComparatorFocus extends SourceFocus {
  const ComparatorFocus(this.pair);

  final ComparatorPair pair;

  @override
  List<(int, int)> rangesIn(String paragraph) => [
    for (final other in comparatorPairs(paragraph, includeComparedWith: true))
      if (other.sameAs(pair)) ..._occurrences(paragraph, other.text),
  ];

  @override
  String get label => 'the comparison "${pair.text}"';
}

/// A quote, such as one the fact check gave for a claim.
final class QuoteFocus extends SourceFocus {
  const QuoteFocus(this.quote);

  final String quote;

  @override
  List<(int, int)> rangesIn(String paragraph) =>
      _occurrences(paragraph, quote.trim(), ignoreCase: true);

  @override
  String get label => 'the quote "${quote.trim()}"';
}

enum MarkKind { number, endpoint, comparator }

/// One number, endpoint or comparison in a piece of draft text.
final class TextMark {
  const TextMark({
    required this.start,
    required this.end,
    required this.text,
    required this.kind,
    required this.found,
    required this.focus,
  });

  final int start;
  final int end;
  final String text;
  final MarkKind kind;
  final bool found;
  final SourceFocus focus;
}

/// Every number, endpoint and comparison in [text], in order, each marked
/// found or not against [source].
List<TextMark> marksIn(String text, SourceFacts source) {
  final marks = <TextMark>[
    for (final number in _numberMarks(text, source.numberKeys))
      TextMark(
        start: number.start,
        end: number.end,
        text: number.text,
        kind: MarkKind.number,
        found: number.found,
        focus: NumberFocus(number.text, number.keys),
      ),
    for (final (sentenceStart, sentence) in _sentences(text))
      for (final mention in endpointMentions(sentence))
        TextMark(
          start: sentenceStart + mention.start,
          end: sentenceStart + mention.end,
          text: sentence.substring(mention.start, mention.end),
          kind: MarkKind.endpoint,
          found: source.families.contains(mention.family),
          focus: EndpointFocus(mention.family),
        ),
    for (final pair in comparatorPairs(text))
      for (final (start, end) in _occurrences(text, pair.text).take(1))
        TextMark(
          start: start,
          end: end,
          text: pair.text,
          kind: MarkKind.comparator,
          found: source.pairs.any(pair.sameAs),
          focus: ComparatorFocus(pair),
        ),
  ]..sort((a, b) => a.start.compareTo(b.start));
  return marks;
}

/// The marks that do not overlap, for drawing inside a text field: numbers
/// and endpoints win over the comparisons that hold them.
List<TextMark> inlineMarks(List<TextMark> marks) {
  final kept = <TextMark>[];
  for (final mark in marks.where((m) => m.kind != MarkKind.comparator)) {
    if (kept.isEmpty || mark.start >= kept.last.end) kept.add(mark);
  }
  return kept;
}

/// The sentences of [text] with their start offsets.
Iterable<(int, String)> _sentences(String text) sync* {
  var from = 0;
  for (final sentence in splitSentences(text)) {
    final at = text.indexOf(sentence, from);
    if (at < 0) continue;
    yield (at, sentence);
    from = at + sentence.length;
  }
}

typedef _NumberMark = ({
  int start,
  int end,
  String text,
  Set<String> keys,
  bool found,
});

List<_NumberMark> _numberMarks(String text, Set<String> sourceKeys) => [
  for (final (sentenceStart, sentence) in _sentences(text))
    for (final number in findNumbers(sentence))
      if (sentenceStart + number.start + number.text.length <= text.length &&
          text.substring(
                sentenceStart + number.start,
                sentenceStart + number.start + number.text.length,
              ) ==
              number.text)
        (
          start: sentenceStart + number.start,
          end: sentenceStart + number.start + number.text.length,
          text: number.text,
          keys: number.keys,
          found: number.keys.any(sourceKeys.contains),
        ),
];

List<(int, int)> _occurrences(
  String text,
  String part, {
  bool ignoreCase = false,
}) {
  if (part.isEmpty) return const [];
  final haystack = ignoreCase ? text.toLowerCase() : text;
  final needle = ignoreCase ? part.toLowerCase() : part;
  final found = <(int, int)>[];
  var at = haystack.indexOf(needle);
  while (at >= 0) {
    found.add((at, at + needle.length));
    at = haystack.indexOf(needle, at + needle.length);
  }
  return found;
}
