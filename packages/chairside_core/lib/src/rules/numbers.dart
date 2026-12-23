import 'package:meta/meta.dart';

import 'findings.dart';
import 'quantities.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// Every number that a source gives, ready to compare with a story.
@immutable
final class SourceNumbers {
  const SourceNumbers._({
    required this.keys,
    required this.ages,
    required this.ratios,
    required this.hasMedian,
    required this.hasEqualGroups,
  });

  /// Reads the numbers in [source].
  factory SourceNumbers.of(SourceRecord source) {
    final keys = <String>{};
    final ages = <String>{};
    final ratios = <double>{};
    var hasMedian = false;
    var hasEqualGroups = false;
    for (final sentence in clinicalSentences(source.groundingText)) {
      hasMedian |= _median.hasMatch(sentence);
      hasEqualGroups |= sentence.contains('1:1');
      ratios.addAll(relativeRatiosIn(sentence));
      for (final quantity in parseQuantities(sentence)) {
        keys.add(quantity.key);
        if (quantity.isInherited) keys.add('${quantity.value}|');
        if (quantity.isAge) ages.add(quantity.value);
        if (quantity.unit == QuantityUnit.pair) {
          keys.addAll([for (final part in quantity.value.split('/')) '$part|']);
        }
      }
    }
    return SourceNumbers._(
      keys: keys,
      ages: ages,
      ratios: ratios,
      hasMedian: hasMedian,
      hasEqualGroups: hasEqualGroups,
    );
  }

  /// Every value with its unit.
  final Set<String> keys;

  /// Every value given as an age.
  final Set<String> ages;

  /// Hazard ratios, risk ratios, and odds ratios.
  final Set<double> ratios;

  /// Whether the source reports a median.
  final bool hasMedian;

  /// Whether the source says that people were split one to one.
  final bool hasEqualGroups;

  static final _median = RegExp(r'\bmedian\b', caseSensitive: false);

  bool _has(String value, String unit) => keys.contains('$value|$unit');

  /// Whether the source gives [quantity], found in a story's [sentence].
  bool contains(Quantity quantity, String sentence) {
    final Quantity(:value, :unit) = quantity;
    if (_has(value, unit)) return true;
    return switch (unit) {
      QuantityUnit.none =>
        ages.contains(value) &&
            !_countsPeople.hasMatch(textAfter(sentence, quantity.end)),
      QuantityUnit.half =>
        hasMedian || hasEqualGroups || _has('50', QuantityUnit.percent),
      QuantityUnit.cutInHalf =>
        _has('1/2', QuantityUnit.half) || _has('50', QuantityUnit.percent),
      _ when quantity.isInherited => _has(value, QuantityUnit.none),
      _ => false,
    };
  }

  /// Whether [quantity] is the percentage form of one of the source's ratios.
  ///
  /// A hazard ratio of 0.62 becomes 38 percent lower, and 1.25 becomes 25
  /// percent higher.
  bool isRatioComplement(Quantity quantity) => ratioBehind(quantity) != null;

  /// The ratio whose percentage form is [quantity], if there is one.
  double? ratioBehind(Quantity quantity) {
    if (quantity.unit != QuantityUnit.percent) return null;
    final value = double.parse(quantity.value);
    final tolerance = quantity.value.contains('.') ? 0.051 : 0.501;
    for (final ratio in ratios) {
      if (((1 - ratio).abs() * 100 - value).abs() < tolerance) return ratio;
    }
    return null;
  }

  static final _countsPeople = RegExp(
    r'^ (?:[a-z-]+ ){0,2}(?:people|patients|adults|women|men|participants|'
    r'children|volunteers|survivors|caregivers)\b',
  );
}

/// The hazard, risk, and odds ratios printed in a normalized [sentence].
Iterable<double> relativeRatiosIn(String sentence) => [
  for (final match in _ratio.allMatches(sentence))
    if (double.parse(match[1]!) case final ratio when ratio > 0 && ratio < 20)
      ratio,
];

final _ratio = RegExp(
  r'\b(?:[Hh]azard [Rr]atios?|[Rr]elative [Rr]isks?|[Rr]isk [Rr]atios?|'
  r'[Rr]ate [Rr]atios?|[Oo]dds [Rr]atios?|HRs?|RRs?|ORs?)\b'
  r'(?:(?!\b(?:[Hh]azard|HR|P|p)\b)[^\d;])*?(\d+\.\d+)(?![\d%])',
);

/// Checks that every number in the story is in the source with the same unit.
///
/// A percentage worked out from a hazard ratio is left to
/// `hrComplementFraming`, which judges how it is worded.
List<Finding> checkNumbers(StoryDraft draft, SourceRecord source) {
  final numbers = SourceNumbers.of(source);
  return [
    for (final MapEntry(key: field, value: text) in draft.claimFields.entries)
      for (final sentence in clinicalSentences(text))
        for (final quantity in parseQuantities(sentence))
          if (!numbers.contains(quantity, sentence) &&
              !numbers.isRatioComplement(quantity))
            Finding(
              RuleId.numberNotInSource,
              'The source does not give this number with this unit. Copy the '
              'number exactly, or leave it out.',
              field: field,
              excerpt: quantity.text,
            ),
  ];
}
