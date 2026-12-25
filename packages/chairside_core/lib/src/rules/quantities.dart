import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import 'text.dart';

/// Units that are not everyday measures.
abstract final class QuantityUnit {
  /// A plain number.
  static const none = '';

  /// A share of a group.
  static const percent = '%';

  /// A difference between two shares.
  static const percentagePoint = 'percentage point';

  /// A year, including ages.
  static const year = 'year';

  /// A trial phase.
  static const phase = 'phase';

  /// A cancer stage.
  static const stage = 'stage';

  /// The grade of a side effect or tumor.
  static const grade = 'grade';

  /// A count out of a total, such as `48/95`.
  static const pair = 'of';

  /// A multiple, such as twice as many.
  static const fold = 'fold';

  /// How often something is done.
  static const frequency = 'times';

  /// A fraction in words, such as two thirds.
  static const fraction = 'fraction';

  /// Half of a group, or a median.
  static const half = 'half';

  /// A reduction to one half.
  static const cutInHalf = 'halved';

  /// A round word such as hundreds.
  static const vague = 'vague';

  /// A confidence interval.
  static const interval = 'interval';

  /// A probability value.
  static const probability = 'p';

  /// Lengths of time.
  static const time = {'minute', 'hour', 'day', 'week', 'month', 'year'};
}

/// One number with its unit, found in a sentence.
@immutable
final class Quantity {
  /// Creates a quantity.
  const Quantity(
    this.value,
    this.unit, {
    required this.start,
    required this.end,
    required this.text,
    this.isInherited = false,
    this.isAge = false,
    this.isAdjective = false,
  });

  /// The number in its shortest decimal form, or a pair such as `48/95`.
  final String value;

  /// The unit in its singular form, or one of [QuantityUnit].
  final String unit;

  /// Where the quantity starts in the normalized sentence.
  final int start;

  /// Where the quantity ends in the normalized sentence.
  final int end;

  /// The words as they appear.
  final String text;

  /// Whether the unit was taken from the next number in a list, as in
  /// `9.6 and 5.4 months`.
  final bool isInherited;

  /// Whether the number is a person's age.
  final bool isAge;

  /// Whether the unit is part of an adjective, as in `12-month`.
  final bool isAdjective;

  /// The value and unit together.
  String get key => '$value|$unit';

  Quantity _with({
    String? value,
    String? unit,
    bool? isInherited,
    bool? isAge,
  }) => Quantity(
    value ?? this.value,
    unit ?? this.unit,
    start: start,
    end: end,
    text: text,
    isInherited: isInherited ?? this.isInherited,
    isAge: isAge ?? this.isAge,
    isAdjective: isAdjective,
  );

  @override
  String toString() => '$value $unit'.trim();
}

/// Finds every quantity in [sentence], which must already be normalized with
/// `normalizeClinicalText`.
///
/// Names that contain digits, such as `HER2` or `5-FU`, are not quantities.
List<Quantity> parseQuantities(String sentence) {
  final found = <Quantity>[];
  final hasDigit = _hasDigit.hasMatch(sentence);
  final scanner = hasDigit ? _scanner : _wordScanner;
  var offset = 0;
  while (offset < sentence.length) {
    var restarted = false;
    for (final match in scanner.allMatches(sentence, offset)) {
      if (match.namedGroup('number') != null) {
        final (:quantity, :end) = _readNumberOrPair(
          match,
          sentence,
          hasDigit: hasDigit,
        );
        if (quantity != null) found.add(quantity);
        if (end > match.end) {
          offset = end;
          restarted = true;
          break;
        }
      } else {
        found.addAll(_read(match, sentence, hasDigit: hasDigit));
      }
    }
    if (!restarted) break;
  }
  return _inheritUnits(found, sentence);
}

/// The last few words of [sentence] before [position].
///
/// Rules look at the words around a number. A short window keeps them fast on
/// hostile text that never ends a sentence.
String textBefore(String sentence, int position) =>
    sentence.substring(math.max(0, position - _window), position);

/// The first few words of [sentence] after [position].
String textAfter(String sentence, int position) =>
    sentence.substring(position, math.min(sentence.length, position + _window));

const _window = 160;

final _trailingZeros = RegExp(r'0+$');
final _trailingDot = RegExp(r'\.$');
final _leadingZeros = RegExp(r'^0+(?=\d)');

/// [value] without extra zeros, so `74.0` and `74` are the same.
String canonicalDecimal(String value) {
  var text = value;
  if (text.contains('.')) {
    text = text.replaceFirst(_trailingZeros, '').replaceFirst(_trailingDot, '');
  }
  text = text.replaceFirst(_leadingZeros, '');
  return text;
}

// ---------------------------------------------------------------------------
// Number words

const _small = {
  'zero': 0,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
};
const _tens = {
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'seventy': 70,
  'eighty': 80,
  'ninety': 90,
};
const _scales = {'hundred': 100, 'thousand': 1000, 'million': 1000000};

final _smallWords = _small.keys.toList().reversed.join('|');
final _tensWords = _tens.keys.join('|');
final _below100 =
    '(?:(?:$_tensWords)(?:[- ](?:one|two|three|four|five|six|seven|eight|'
    'nine))?|$_smallWords)(?![a-z])';
final _below1000 =
    '(?:(?:$_below100|a) hundred(?:(?: and)? $_below100)?|$_below100)';
final _wordNumber =
    '(?:$_below1000 (?:thousand|million)(?:,?(?: and)? $_below1000)?|'
    '$_below1000)';

/// Digits or number words, in any capitalization.
final _number = '(?:\\d+(?:\\.\\d+)?|${_eitherCase(_wordNumber)})';

/// A single starter token for a number word, kept compact for [_scanner].
final _wordNumberHead = '(?:$_tensWords|$_smallWords|a hundred)(?![a-z])';

/// Digits or a single number-word starter token for [_scanner].
final _numberHead = '(?:\\d+(?:\\.\\d+)?|${_eitherCase(_wordNumberHead)})';

/// Anchored matcher that extends a word-number starter to a full word number.
final _wordNumberMatcher = RegExp(_eitherCase(_wordNumber));

/// Lets the first letter of each word in [pattern] be a capital.
String _eitherCase(String pattern) => pattern.replaceAllMapped(
  RegExp(r'(?<![a-z\\(?!\[])([a-z])(?=[a-z]+)'),
  (match) => '[${match[1]!.toUpperCase()}${match[1]}]',
);

final _startsWithDigit = RegExp(r'^\d');
final _wordNumberSeparator = RegExp('[ ,-]+');

String _numberValue(String text) {
  if (_startsWithDigit.hasMatch(text)) return canonicalDecimal(text);
  var total = 0;
  var current = 0;
  for (final word in text.toLowerCase().split(_wordNumberSeparator)) {
    if (_small[word] ?? _tens[word] case final value?) {
      current += value;
    } else if (word == 'hundred') {
      current = (current == 0 ? 1 : current) * 100;
    } else if (_scales[word] case final scale?) {
      total += (current == 0 ? 1 : current) * scale;
      current = 0;
    }
  }
  return '${total + current}';
}

// ---------------------------------------------------------------------------
// The scanner

const _people =
    'people|persons?|patients?|adults|women|woman|men|man|participants?|'
    'children|child|volunteers?|survivors?|caregivers?';
const _timeUnits =
    r'minutes?|mins?|hours?|hrs?|h|days?|d|weeks?|wks?|months?|mos?|years?|'
    r'yrs?|y';
const _doseUnits =
    r'mg/m2|mg/kg|mg/d|mg|milligrams?|mcg|ug|micrograms?|g|grams?|kg|'
    r'kilograms?|pounds?|lbs?|mL|ml|milliliters?|cm|centimeters?|mm|'
    r'millimeters?|cGy|Gy|grays?';
const _eventUnits = 'doses?|cycles?|courses?|fractions?|sessions?';
const _stepValue = r'(?:IV|III|II|I|[0-5])(?:[A-Ea-e]\d?)?(?![A-Za-z0-9]|\.\d)';
const _listJoin = r'(?: ?(?:,|/|-|&|\bto\b|\bor\b|\band\b|\bthrough\b) ?)+';

final _scanner = RegExp(
  [
    // 95% CI, 0.51 to 0.76
    r'(?<interval>(?:\d{2}(?:\.\d+)?% ?)?'
        r'(?:[Cc]onfidence [Ii]ntervals?|[Cc]redible [Ii]ntervals?|CIs?|CrIs?)'
        r'(?![A-Za-z])(?: ?[\[(](?:CIs?|CrIs?)[\])])?'
        r'(?:[\s,:;=(\[]*(?:(?:of|from|was|is) )?'
        r'(?<low>-?\d+(?:\.\d+)?)(?:%| [a-z]+)? ?(?:to|-|,|and|;) ?'
        r'(?<high>-?\d+(?:\.\d+)?|not [a-z]+|N[REA])%?)?)',
    // P<0.001, p-value 0.0140
    r'(?<probability>(?<![A-Za-z])[Pp](?:[- ]?values?)?(?: (?:of|was|is|for '
        r'[a-z]+))?[ ,:]*[<>=\u2264\u2265]* ?(?<p>\d*\.\d+))',
    // phase III, stage IIIB or IV, grades 3-4
    r'(?<step>(?<![A-Za-z])(?<label>[Pp]hase|PHASE|[Ss]tage|[Gg]rade)s?[ -]'
        '(?:[<>=\u2264\u2265]+ ?)?(?<steps>$_stepValue(?:$_listJoin$_stepValue)*))',
    // two thirds, a quarter of
    r'(?<fraction>\b(?<numerator>[Oo]ne|[Tt]wo|[Tt]hree|[Ff]our|[Aa](?= '
        r'(?:third|quarter|fifth) (?:of|fewer|less|more|lower|higher|as)\b))'
        r'[ -](?<denominator>thirds?|quarters?|fourths?|fifths?|tenths?)\b)',
    // half of the people, cut in half
    r'(?<half>\b(?:(?<cut>(?:in|by) )(?:[Oo]ne[- ])?[Hh]alf\b'
        r'(?!-| (?:life|an?|hour|day|dose|year)\b)|'
        r'[Oo]ne[- ][Hh]alf\b(?!-| (?:life|an?|hour|day|dose|year)\b)|'
        r'[Hh]alf\b(?!-| (?:life|an?|hour|day|dose|year)\b)|'
        r'[Hh]alv(?:ed|es|ing)\b))',
    // twice as many, doubled
    r'(?<multiple>\b(?:[Tt]wice|[Dd]oubled|[Dd]oubling|[Dd]oubles?(?= (?:the|'
        r'that)\b)|[Tt]ripled|[Tt]ripling|[Tt]riples?(?= (?:the|that)\b)|'
        r'[Qq]uadrupled)\b(?<often>(?:-| an? | per | each | every | )'
        r'(?:day|daily|week|weekly|month|monthly|year|yearly)\b)?)',
    r'(?<vague>\b(?:[Dd]ozens|[Hh]undreds|[Tt]housands|[Mm]illions|'
        r'[Bb]illions)\b)',
    // week 24, day 1
    r'(?<point>(?<![A-Za-z])(?<pointUnit>[Ww]eek|[Dd]ay|[Mm]onth|[Yy]ear|'
        r'[Cc]ycle)s?[ -](?<points>\d+(?![\d.]*\d|%| ?%)'
        r'(?:(?: ?(?:,|-|\bto\b|\bor\b|\band\b) ?)+\d+(?![\d.]*\d|%| ?%))*))',
    // Names: HER2, CDK4/6, PD-L1, 5-FU, 177Lu, receptor 2, 1st
    r'(?<name>(?<![A-Za-z0-9])(?:'
        r'[A-Za-z]{1,24}(?:-[A-Za-z]{1,24}){0,3}-?\d[A-Za-z0-9]{0,24}'
        r'(?:[/.+-][A-Za-z0-9]{1,24}){0,4}|'
        r'\d+(?:,\d+)*-(?:[A-Z][A-Za-z0-9]*|(?:fluoro|hydroxy|deoxy|aza|'
        r'methyl|oxo|mercapto|thio|amino|alpha|beta)[a-z]*)|'
        '\\d+(?!(?:$_timeUnits|$_doseUnits|x|fold)\\b)[A-Za-z]+[A-Za-z0-9/-]*|'
        r'(?:[Rr]eceptor|[Ll]igand|[Pp]rotein|[Kk]inases?|[Tt]ype|[Ff]actor|'
        r'[Ii]nterleukin|[Cc]laudin|[Pp]eptide|[Oo]mega|[Ee]xons?|'
        r'[Cc]hromosome|[Tt]opoisomerase|CDK|PD|PARP|IL|CA)[ -]\d+(?:\.\d+)?'
        r'(?:(?:/| and | or )\d+(?![\d%]|\.\d))?))',
    // 74%, 12-month, 3 more weeks, 604, -8.4 points, and pair heads
    '(?<number>(?<![\\w.])(?<sign>(?:(?<=^)|(?<=[ (\\[:=,<>]))-(?=\\d))?'
        '(?<value>$_numberHead))',
    // after a year
    r'(?<single>(?<=\b(?:after|within|for|at|over|by|about|nearly|almost) )'
        r'an? (?:full )?(?<singleUnit>year|month|week|day|hour)\b)',
  ].join('|'),
);

final _hasDigit = RegExp(r'\d');

/// Matches only the branches of [_scanner] that can match without ASCII digits.
final _wordScanner = RegExp(
  [
    // phase III, stage IIIB or IV
    r'(?<step>(?<![A-Za-z])(?<label>[Pp]hase|PHASE|[Ss]tage|[Gg]rade)s?[ -]'
        '(?:[<>=\u2264\u2265]+ ?)?(?<steps>$_stepValue(?:$_listJoin$_stepValue)*))',
    // two thirds, a quarter of
    r'(?<fraction>\b(?<numerator>[Oo]ne|[Tt]wo|[Tt]hree|[Ff]our|[Aa](?= '
        r'(?:third|quarter|fifth) (?:of|fewer|less|more|lower|higher|as)\b))'
        r'[ -](?<denominator>thirds?|quarters?|fourths?|fifths?|tenths?)\b)',
    // half of the people, cut in half
    r'(?<half>\b(?:(?<cut>(?:in|by) )(?:[Oo]ne[- ])?[Hh]alf\b'
        r'(?!-| (?:life|an?|hour|day|dose|year)\b)|'
        r'[Oo]ne[- ][Hh]alf\b(?!-| (?:life|an?|hour|day|dose|year)\b)|'
        r'[Hh]alf\b(?!-| (?:life|an?|hour|day|dose|year)\b)|'
        r'[Hh]alv(?:ed|es|ing)\b))',
    // twice as many, doubled
    r'(?<multiple>\b(?:[Tt]wice|[Dd]oubled|[Dd]oubling|[Dd]oubles?(?= (?:the|'
        r'that)\b)|[Tt]ripled|[Tt]ripling|[Tt]riples?(?= (?:the|that)\b)|'
        r'[Qq]uadrupled)\b(?<often>(?:-| an? | per | each | every | )'
        r'(?:day|daily|week|weekly|month|monthly|year|yearly)\b)?)',
    r'(?<vague>\b(?:[Dd]ozens|[Hh]undreds|[Tt]housands|[Mm]illions|'
        r'[Bb]illions)\b)',
    // word numbers
    '(?<number>(?<![\\w.])(?<value>${_eitherCase(_wordNumberHead)}))',
    // after a year
    r'(?<single>(?<=\b(?:after|within|for|at|over|by|about|nearly|almost) )'
        r'an? (?:full )?(?<singleUnit>year|month|week|day|hour)\b)',
  ].join('|'),
);

final _integerDigits = RegExp(r'^\d+$');
final _inPart = RegExp(
  '^(?:[1-9]|${_eitherCase('one|two|three|four|five|six|seven|eight|nine')})\$',
);
final _pairOfTail = RegExp(
  '(?: out of | of )(?:(?:the|every|all|these) )?(?<whole>$_number)'
  r'(?![\d%]|\.\d|/)',
);
final _pairPerTail = RegExp(
  ' per (?:every )?(?<whole>$_number)'
  '(?![\\d%]|\\.\\d|/| ?(?:$_timeUnits)\\b| (?:person|patient|'
  'participant|woman|treatment)s?[- ](?:years?|months?|days?)\\b)',
);
final _pairInTail = RegExp(
  ' in (?:every )?(?<whole>\\d{1,2}|100|${_eitherCase(_below100)})'
  '(?![\\d%]|\\.\\d| ?(?:$_timeUnits)\\b)',
);
final _pairSlashTail = RegExp(r'/(?<whole>\d+)(?![\w./])');

final _numberSuffix = RegExp(
  r'(?:'
  r'(?<points2>[- ]?(?:% ?points?|percentage[- ]points?)\b)|'
  r'(?<percent>%| (?:percent|per cent)\b)|'
  r'(?<fold>[- ]?fold\b|x\b| times\b(?<often2> (?:an?|per|each|every) '
  r'(?:day|week|month|year)\b| (?:daily|weekly|monthly|yearly)\b)?)|'
  r'(?<age>[- ](?:and|or)[- ](?:older|over|above|younger|under|up)\b)|'
  '(?<unit>(?<hyphen>-)?(?: ?|(?: (?:more|extra|additional|full|whole|'
  r'consecutive|straight|weekly|monthly|daily))? )'
  '(?<measure>$_timeUnits|$_doseUnits|$_eventUnits|points?)\\b'
  r'(?<old>[- ]olds?\b| of age\b|(?:,? (?:and|or))? (?:older|younger|'
  r'over|under)\b)?)'
  r')',
);

Iterable<Quantity> _read(
  RegExpMatch match,
  String sentence, {
  required bool hasDigit,
}) sync* {
  String? group(String name) => match.namedGroup(name);
  Quantity make(
    String value,
    String unit, {
    String? text,
    bool isAge = false,
    bool isAdjective = false,
  }) => Quantity(
    value,
    unit,
    start: match.start,
    end: match.end,
    text: (text ?? match[0]!).trim(),
    isAge: isAge,
    isAdjective: isAdjective,
  );

  if (hasDigit && group('interval') != null) {
    final low = group('low');
    final high = group('high');
    if (low != null && high != null) {
      yield make('$low to $high', QuantityUnit.interval);
    }
  } else if (hasDigit && group('probability') != null) {
    yield make(canonicalDecimal(group('p')!), QuantityUnit.probability);
  } else if (group('step') != null) {
    final label = group('label')!.toLowerCase();
    for (final value in _steps(group('steps')!)) {
      yield make(value, label, text: '$label $value');
    }
  } else if (group('fraction') != null) {
    final numerator = _small[group('numerator')!.toLowerCase()] ?? 1;
    final denominator = switch (group('denominator')!.substring(0, 2)) {
      'th' => 3,
      'qu' || 'fo' => 4,
      'fi' => 5,
      _ => 10,
    };
    yield make('$numerator/$denominator', QuantityUnit.fraction);
  } else if (group('half') != null) {
    final isCut =
        group('cut') != null || match[0]!.toLowerCase().startsWith('halv');
    yield make('1/2', isCut ? QuantityUnit.cutInHalf : QuantityUnit.half);
  } else if (group('multiple') != null) {
    final value = switch (match[0]!.toLowerCase().substring(0, 2)) {
      'tr' => '3',
      'qu' => '4',
      _ => '2',
    };
    yield make(
      value,
      group('often') == null ? QuantityUnit.fold : QuantityUnit.frequency,
    );
  } else if (group('vague') != null) {
    yield make(match[0]!.toLowerCase(), QuantityUnit.vague);
  } else if (hasDigit && group('point') != null) {
    final unit = group('pointUnit')!.toLowerCase();
    for (final value in _digits.allMatches(group('points')!)) {
      final isCalendarYear = unit == 'year' && value[0]!.length == 4;
      yield make(
        canonicalDecimal(value[0]!),
        isCalendarYear ? QuantityUnit.none : unit,
      );
    }
  } else if (group('single') != null) {
    yield make('1', group('singleUnit')!);
  }
}

RegExpMatch? _prefix(RegExp pattern, String text, int start) =>
    pattern.matchAsPrefix(text, start) as RegExpMatch?;

bool _canStartPair(String sentence, int start, String? sign) {
  if (sign != null) return false;
  if (start == 0) return true;
  final prev = sentence.codeUnitAt(start - 1);
  return prev != 0x2F /* / */ && prev != 0x2D /* - */;
}

RegExpMatch? _matchPairTail(String sentence, String raw, int numberEnd) {
  if (numberEnd >= sentence.length) return null;
  final next = sentence.codeUnitAt(numberEnd);
  if (next == 0x2F /* / */ ) {
    if (!_integerDigits.hasMatch(raw)) return null;
    return _prefix(_pairSlashTail, sentence, numberEnd);
  }
  if (next != 0x20 /* space */ ) return null;
  if (sentence.startsWith(' out of ', numberEnd) ||
      sentence.startsWith(' of ', numberEnd)) {
    return _prefix(_pairOfTail, sentence, numberEnd);
  }
  if (sentence.startsWith(' per ', numberEnd)) {
    return _prefix(_pairPerTail, sentence, numberEnd);
  }
  if (sentence.startsWith(' in ', numberEnd) && _inPart.hasMatch(raw)) {
    return _prefix(_pairInTail, sentence, numberEnd);
  }
  return null;
}

({Quantity? quantity, int end}) _readNumberOrPair(
  RegExpMatch match,
  String sentence, {
  required bool hasDigit,
}) {
  final sign = hasDigit ? match.namedGroup('sign') : null;
  var raw = match.namedGroup('value')!;
  var numberEnd = match.end;

  if (sign == null && !_startsWithDigit.hasMatch(raw)) {
    final wordMatch = _prefix(_wordNumberMatcher, sentence, match.start);
    if (wordMatch != null) {
      raw = wordMatch[0]!;
      numberEnd = wordMatch.end;
    }
  }

  if (_canStartPair(sentence, match.start, sign)) {
    final pairMatch = _matchPairTail(sentence, raw, numberEnd);
    if (pairMatch != null) {
      final whole = pairMatch.namedGroup('whole')!;
      final end = pairMatch.end;
      return (
        quantity: Quantity(
          '${_numberValue(raw)}/${_numberValue(whole)}',
          QuantityUnit.pair,
          start: match.start,
          end: end,
          text: sentence.substring(match.start, end).trim(),
        ),
        end: end,
      );
    }
  }

  final suffixMatch = _prefix(_numberSuffix, sentence, numberEnd);
  final end = suffixMatch?.end ?? numberEnd;
  Quantity make(
    String value,
    String unit, {
    String? text,
    bool isAge = false,
    bool isAdjective = false,
  }) => Quantity(
    value,
    unit,
    start: match.start,
    end: end,
    text: (text ?? sentence.substring(match.start, end)).trim(),
    isAge: isAge,
    isAdjective: isAdjective,
  );

  return (
    quantity: _readNumber(
      raw: raw,
      sign: sign,
      start: match.start,
      end: end,
      suffix: suffixMatch,
      sentence: sentence,
      make: make,
    ),
    end: end,
  );
}

typedef _Make = Quantity Function(
  String value,
  String unit, {
  String? text,
  bool isAge,
  bool isAdjective,
});

Quantity? _readNumber({
  required String raw,
  required String? sign,
  required int start,
  required int end,
  required RegExpMatch? suffix,
  required String sentence,
  required _Make make,
}) {
  String? group(String name) => suffix?.namedGroup(name);
  final base = _numberValue(raw);
  final value = sign != null && base != '0' ? '-$base' : base;
  final rest = textAfter(sentence, end);

  if (group('points2') != null) {
    return make(value, QuantityUnit.percentagePoint);
  }
  if (group('percent') != null) return make(value, QuantityUnit.percent);
  if (group('fold') != null) {
    return make(
      value,
      group('often2') == null ? QuantityUnit.fold : QuantityUnit.frequency,
    );
  }
  if (group('age') != null) return make(value, QuantityUnit.year, isAge: true);
  if (group('unit') != null) {
    final unit = _singular(group('measure')!);
    final before = textBefore(sentence, start);
    return make(
      value,
      unit,
      isAge:
          unit == QuantityUnit.year &&
          (group('old') != null || _ageBefore.hasMatch(before)),
      isAdjective: group('hyphen') != null,
    );
  }

  final isSmallWord = _smallWord.hasMatch(raw);
  if (isSmallWord && !_countsSomething(raw.toLowerCase(), rest)) return null;
  return make(
    value,
    QuantityUnit.none,
    isAge: _ageBefore.hasMatch(textBefore(sentence, start)),
  );
}

final _smallWord = RegExp(r'^(?:one|two)$', caseSensitive: false);
final _ageBefore = RegExp(
  r'\b(?:aged?|ages|older than|younger than)(?: (?:of|was|at|least|over|under|'
  r'from|between|than))*[ ,:]*[<>=\u2264\u2265]* ?$',
  caseSensitive: false,
);
final _twoCounted = RegExp(
  '^ (?:[a-z-]+ )?(?:$_people|deaths|trials|studies|centers|centres|'
  r'hospitals|countries|sites|relapses|cases)\b',
);
final _oneCounted = RegExp('^ (?:[a-z-]+ )?(?:$_people|death)\\b');

/// Whether the word one or two is a count here, and not just grammar, as in
/// `one of the drugs` or `the two groups`.
bool _countsSomething(String word, String rest) =>
    (word == 'one' ? _oneCounted : _twoCounted).hasMatch(rest);

final _digits = RegExp(r'\d+');
final _stepToken = RegExp(r'(IV|III|II|I|[0-5])([A-Ea-e]\d?)?(?![A-Za-z0-9])');
final _stepRangeJoiner = RegExp('-|to|through');

/// The values in a list such as `III-IV` or `2/3`, with ranges filled in.
Iterable<String> _steps(String list) sync* {
  int? previous;
  var previousEnd = 0;
  for (final match in _stepToken.allMatches(list)) {
    final number =
        const {'I': 1, 'II': 2, 'III': 3, 'IV': 4}[match[1]] ??
        int.parse(match[1]!);
    final joiner = list.substring(previousEnd, match.start);
    if (previous != null && _stepRangeJoiner.hasMatch(joiner)) {
      for (var i = previous + 1; i < number; i++) {
        yield '$i';
      }
    }
    yield '$number';
    if (match[2] case final suffix?) yield '$number${suffix.toLowerCase()}';
    previous = number;
    previousEnd = match.end;
  }
}

String _singular(String unit) => switch (unit) {
  'minutes' || 'min' || 'mins' => 'minute',
  'hours' || 'hr' || 'hrs' || 'h' => 'hour',
  'days' || 'd' => 'day',
  'weeks' || 'wk' || 'wks' => 'week',
  'months' || 'mo' || 'mos' => 'month',
  'years' || 'yr' || 'yrs' || 'y' => 'year',
  'milligram' || 'milligrams' => 'mg',
  'ug' || 'microgram' || 'micrograms' => 'mcg',
  'gram' || 'grams' => 'g',
  'kilogram' || 'kilograms' => 'kg',
  'pounds' || 'lb' || 'lbs' => 'pound',
  'mL' || 'milliliter' || 'milliliters' => 'ml',
  'centimeter' || 'centimeters' => 'cm',
  'millimeter' || 'millimeters' => 'mm',
  'gray' || 'grays' => 'Gy',
  _ when unit.length > 3 && unit.endsWith('s') => unit.substring(
    0,
    unit.length - 1,
  ),
  _ => unit,
};

const _inheritable = {
  QuantityUnit.percent,
  QuantityUnit.percentagePoint,
  ...QuantityUnit.time,
  'mg',
  'mg/m2',
  'mg/kg',
  'mcg',
  'g',
  'Gy',
  'cm',
  'mm',
  'dose',
  'cycle',
};

final _listOnly = RegExp(
  r'^(?:[ ,]|-|/|\band\b|\bor\b|\bto\b|\bvs\b\.?|\bversus\b|\bthrough\b|'
  r'\bcompared (?:with|to)\b)+$',
);

List<Quantity> _inheritUnits(List<Quantity> found, String sentence) {
  final result = [...found];
  bool isList(Quantity first, Quantity second) =>
      second.start >= first.end &&
      _listOnly.hasMatch(sentence.substring(first.end, second.start));

  for (var i = result.length - 2; i >= 0; i--) {
    final current = result[i];
    final next = result[i + 1];
    if (current.unit == QuantityUnit.none &&
        _inheritable.contains(next.unit) &&
        isList(current, next)) {
      result[i] = current._with(unit: next.unit, isInherited: true);
    }
  }
  for (var i = 1; i < result.length; i++) {
    final current = result[i];
    if (current.unit == QuantityUnit.none &&
        _changesThatTo.hasMatch(textBefore(sentence, current.start))) {
      final pair = result
          .take(i)
          .lastWhereOrNull((earlier) => earlier.unit == QuantityUnit.pair);
      if (pair != null) {
        final whole = pair.value.split('/').last;
        result[i] = current._with(
          value: '${current.value}/$whole',
          unit: QuantityUnit.pair,
        );
      }
    }
  }
  for (var i = 1; i < result.length; i++) {
    final isSpan = isList(result[i - 1], result[i]);
    if (isSpan && result[i - 1].isAge) {
      result[i] = result[i]._with(isAge: true);
    } else if (isSpan && result[i].isAge) {
      result[i - 1] = result[i - 1]._with(isAge: true);
    }
  }
  return result;
}

/// `728 per 1000 would develop it, and cooling would reduce this to 444`.
final _changesThatTo = RegExp(
  r'\b(?:reduc|lower|cut|decreas|rais|increas)[a-z]* (?:this|that|it) to $',
);

/// The normalized sentences of a clinical text.
List<String> clinicalSentences(String text) => [
  for (final sentence in splitSentences(text)) normalizeClinicalText(sentence),
];
