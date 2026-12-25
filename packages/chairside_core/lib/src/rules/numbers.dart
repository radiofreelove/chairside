import 'package:meta/meta.dart';

import 'findings.dart';
import 'parsed_context.dart';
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
    required this.medians,
    required this.hasEqualGroups,
    required this.hasFiftyPercentReduction,
  });

  /// Reads the numbers in [source].
  factory SourceNumbers.of(SourceRecord source) {
    final sentences = clinicalSentences(source.groundingText);
    return sourceNumbersFromParsed(sentences, [
      for (final sentence in sentences) parseQuantities(sentence),
    ]);
  }

  /// Every value with its unit.
  final Set<String> keys;

  /// Every value given as an age.
  final Set<String> ages;

  /// Hazard ratios, risk ratios, and odds ratios.
  final Set<double> ratios;

  /// Every value in a sentence about a median, with its unit.
  final Set<String> medians;

  /// Whether the source says that people were split one to one.
  final bool hasEqualGroups;

  /// Whether the source reports a reduction of about 50 percent.
  final bool hasFiftyPercentReduction;

  static final _median = RegExp(r'\bmedian\b', caseSensitive: false);
  static final _reductionWord = RegExp(
    r'\b(?:reduc\w*|lower(?:ed|s|ing)?|cut(?:s|ting)?|decreas\w*|drop\w*|fell|'
    r'declin\w*|fewer|less)\b',
    caseSensitive: false,
  );
  static final _eligibilityFifty = RegExp(
    r'(?:at least|>=|\u2265|or more|cutoff|>|over) $',
    caseSensitive: false,
  );
  static final _ofCellsAfter = RegExp(
    r'^ of (?:tumou?r |cancer )?cells\b',
    caseSensitive: false,
  );
  static final _downwardBefore = RegExp(
    r'\b(?:fell|dropped|decreased|declined|lowered|reduced|lost|went down)'
    r'(?: (?:by|an average of|a median of|about|nearly|almost|roughly))? $',
    caseSensitive: false,
  );
  static final _pairedDownwardBefore = RegExp(
    r'\b(?:fell|dropped|decreased|declined|lowered|reduced|lost|went down)\b'
    r'(?![^;]*\b(?:rose|increased|gained|improved|higher|up|changed|was|were|'
    r'is|are|had|did|remained|stayed|but|though|while|whereas|although)\b)'
    r'[^;]{1,80}?'
    r'(?:\band|\bversus|\bvs\.?|\bcompared (?:with|to))'
    r'(?: (?:by|an average of|a median of|about|nearly|almost|roughly))? $',
    caseSensitive: false,
  );
  static final _downwardAfter = RegExp(
    r'^ (?:lower|drop|decrease|decline|reduction|loss)\b',
    caseSensitive: false,
  );
  static final _upwardBefore = RegExp(
    r'\b(?:rose|increased|gained|improved|higher|up)'
    r'(?: (?:by|about|nearly|almost|roughly))? $',
    caseSensitive: false,
  );

  bool _has(String value, String unit) => keys.contains('$value|$unit');

  /// Whether the source gives [quantity], found in a story's [sentence].
  bool contains(Quantity quantity, String sentence) =>
      sourceNumbersContains(this, quantity, sentence);

  /// Whether [sentence] gives a value that the source reports as a median, as
  /// in `half of the people lived at least 19.2 months`, or explains what a
  /// median is.
  bool _namesMedian(String sentence, List<Quantity>? sentenceQuantities) =>
      (sentenceQuantities ?? parseQuantities(sentence)).any(
        (it) => medians.contains(it.key),
      ) ||
      medians.isNotEmpty && _middle.hasMatch(sentence);

  static final _middle = RegExp(
    r'\b(?:middle|midpoint|median)\b',
    caseSensitive: false,
  );

  /// The words after `half` when they say what a group was given.
  static final _getTreatment = RegExp(
    r'^(?: of (?:the |all )?(?:[\w-]+ )?(?:them|those|people|patients|adults|'
    r'women|men|participants|children))?(?: in (?:the|this) (?:trial|study))?'
    r'(?: also| then| only)? (?:got|took|received|joined|used|started|'
    r'followed|(?:was|were) (?:randomly )?(?:given|assigned|asked|put|placed|'
    r'told)|stayed on|kept taking)\b',
  );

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
Iterable<double> relativeRatiosIn(String sentence) {
  final cleaned = sentence.replaceAll(_criteriaVersion, '');
  return [
    for (final match in _ratio.allMatches(cleaned))
      if (double.parse(match[1]!) case final ratio when ratio > 0 && ratio < 20)
        ratio,
  ];
}

final _criteriaVersion = RegExp(
  r'\b(?:[A-Za-z]*RECIST|RANO|CTCAE|Lugano|WHO|version|v\.?)'
  r'(?: [Vv](?:ersion)?\.?)? ?\d+(?:\.\d+)?\b',
  caseSensitive: false,
);

final _ratio = RegExp(
  r'\b(?:[Hh]azard [Rr]atios?|[Rr]elative [Rr]isks?|[Rr]isk [Rr]atios?|'
  r'[Rr]ate [Rr]atios?|[Oo]dds [Rr]atios?|HRs?|RRs?|ORs?)\b'
  r'(?:(?!\b(?:[Hh]azard|HR|P|p)\b)[^\d;])*?(\d+\.\d+)(?![\d%])',
);

final _probability = RegExp(
  r'(?<![A-Za-z])[Pp](?:[- ]?values?)?(?: (?:of|was|is))?[ ,:]*'
  '(?:[<=:\u2264 ]| )*(\\d*\\.\\d+)',
);

/// Whether a normalized [text] gives a probability value.
bool givesProbability(String text) => _probability.hasMatch(text);

/// Whether a normalized [text] gives a probability value below 0.05.
bool hasLowProbability(String text) => _probability
    .allMatches(text)
    .any((match) => double.parse(match[1]!) < 0.05);

/// Builds [SourceNumbers] from pre-split source [sentences] and their parsed
/// [sentenceQuantities].
SourceNumbers sourceNumbersFromParsed(
  List<String> sentences,
  List<List<Quantity>> sentenceQuantities,
) {
  final keys = <String>{};
  final ages = <String>{};
  final ratios = <double>{};
  final medians = <String>{};
  var hasEqualGroups = false;
  var hasFiftyPercentReduction = false;
  for (var i = 0; i < sentences.length; i++) {
    final sentence = sentences[i];
    final hasMedian = SourceNumbers._median.hasMatch(sentence);
    hasEqualGroups |= sentence.contains('1:1');
    final sentenceRatios = relativeRatiosIn(sentence).toList();
    ratios.addAll(sentenceRatios);
    if (sentenceRatios.any(
      (ratio) => ratio < 1 && ((1 - ratio) * 100 - 50).abs() < 0.501,
    )) {
      hasFiftyPercentReduction = true;
    }
    final sentenceHasReduction = SourceNumbers._reductionWord.hasMatch(
      sentence,
    );
    for (final quantity in sentenceQuantities[i]) {
      final isBare = quantity.isInherited || quantity.isAge;
      keys.add(quantity.key);
      if (quantity.isInherited) keys.add('${quantity.value}|');
      if (quantity.isAge) ages.add(quantity.value);
      if (hasMedian) {
        medians.addAll([quantity.key, if (isBare) '${quantity.value}|']);
      }
      if (quantity.unit == QuantityUnit.pair) {
        keys.addAll([for (final part in quantity.value.split('/')) '$part|']);
      }
      if (quantity.unit == QuantityUnit.cutInHalf) {
        hasFiftyPercentReduction = true;
      }
      if (quantity.unit == QuantityUnit.percent &&
          quantity.value == '50' &&
          sentenceHasReduction &&
          !SourceNumbers._eligibilityFifty.hasMatch(
            textBefore(sentence, quantity.start),
          ) &&
          !SourceNumbers._ofCellsAfter.hasMatch(
            textAfter(sentence, quantity.end),
          )) {
        hasFiftyPercentReduction = true;
      }
    }
  }
  return SourceNumbers._(
    keys: keys,
    ages: ages,
    ratios: ratios,
    medians: medians,
    hasEqualGroups: hasEqualGroups,
    hasFiftyPercentReduction: hasFiftyPercentReduction,
  );
}

/// Checks whether [numbers] contains [quantity] in [sentence], reusing
/// pre-parsed [sentenceQuantities] when available.
bool sourceNumbersContains(
  SourceNumbers numbers,
  Quantity quantity,
  String sentence, [
  List<Quantity>? sentenceQuantities,
]) {
  final Quantity(:value, :unit) = quantity;
  if (numbers._has(value, unit)) return true;
  if (!value.startsWith('-') && numbers._has('-$value', unit)) {
    final before = textBefore(sentence, quantity.start);
    final after = textAfter(sentence, quantity.end);
    if (!SourceNumbers._upwardBefore.hasMatch(before) &&
        (SourceNumbers._downwardBefore.hasMatch(before) ||
            SourceNumbers._pairedDownwardBefore.hasMatch(before) ||
            SourceNumbers._downwardAfter.hasMatch(after))) {
      return true;
    }
  }
  return switch (unit) {
    QuantityUnit.none =>
      numbers.ages.contains(value) &&
          !SourceNumbers._countsPeople.hasMatch(
            textAfter(sentence, quantity.end),
          ),
    QuantityUnit.half =>
      numbers._has('50', QuantityUnit.percent) ||
          numbers._namesMedian(sentence, sentenceQuantities) ||
          numbers.hasEqualGroups &&
              SourceNumbers._getTreatment.hasMatch(
                textAfter(sentence, quantity.end),
              ),
    QuantityUnit.cutInHalf => numbers.hasFiftyPercentReduction,
    _ when quantity.isInherited => numbers._has(value, QuantityUnit.none),
    _ => false,
  };
}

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

/// Checks numbers using pre-parsed call-scoped [context].
List<Finding> checkNumbersWithContext(ParsedDraftContext context) {
  final numbers = context.sourceNumbers;
  return [
    for (final MapEntry(key: field, value: sentences)
        in context.claimSentences.entries)
      for (final parsed in sentences)
        for (final quantity in parsed.quantities)
          if (!sourceNumbersContains(
                numbers,
                quantity,
                parsed.text,
                parsed.quantities,
              ) &&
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
