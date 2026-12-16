/// Finding and normalizing numbers for grounding.
library;

import 'endpoints.dart';
import 'text.dart';

/// The unit a number is reported in.
enum NumberUnit {
  percent,
  hazardRatio,
  days,
  weeks,
  months,
  years,
  phase,
  stage,
  none,
}

/// One number found in text.
final class FoundNumber {
  FoundNumber({
    required this.text,
    required this.value,
    required this.unit,
    required this.start,
    required this.sentence,
    required this.family,
    this.isHalf = false,
  });

  /// The text as written, for messages.
  final String text;

  /// The normalized value: digits for numbers ("5100", "0.5", "14.2"), or
  /// a sub-labeled numeral for phases and stages ("2b").
  final String value;

  final NumberUnit unit;

  /// Position in the sentence.
  final int start;

  /// The sentence it is in.
  final String sentence;

  /// The endpoint family it is attributed to, if the sentence names one.
  final EndpointFamily? family;

  /// Whether this came from the word "half".
  final bool isHalf;

  /// The value as a number, or null for phases and stages.
  double? get number => unit == NumberUnit.phase || unit == NumberUnit.stage
      ? null
      : double.tryParse(value);

  bool get isDuration =>
      unit == NumberUnit.days ||
      unit == NumberUnit.weeks ||
      unit == NumberUnit.months ||
      unit == NumberUnit.years;

  /// Value and unit keys this number can be matched by. "half" matches 50
  /// percent and 0.5.
  Set<String> get keys =>
      isHalf ? {'percent:50', 'none:0.5', 'half'} : {'${unit.name}:$value'};

  @override
  String toString() => '$text ($value ${unit.name})';
}

RegExp _i(String pattern) =>
    RegExp(pattern, caseSensitive: false, unicode: true);

/// Confidence intervals: "95% CI, 0.62 to 0.91", "(CI 0.6-0.9)",
/// "confidence interval of 1.2 to 3.4 months".
final _confidenceInterval = RegExp(
  r'(?:\b\d{2}(?:\.\d+)?\s?(?:%|percent)\s*)?'
  r'\b(?:CI|[Cc]onfidence [Ii]ntervals?)\b[\s,:;=]*(?:(?:was|of|from)\s+)?'
  r'(?:-?\d[\d.,]*\s*(?:%|percent)?\s*(?:to|\p{Pd}|,|and)\s*-?\.?\d[\d.,]*'
  r'\s*(?:%|percent)?)?',
  unicode: true,
);

/// Text that holds digits but is not a quantity: links, DOIs, registry
/// numbers, gene and drug names (BRCA1, HER2, CDK4/6, PD-L1, 5-FU),
/// ordinals and ratios such as 2:1.
final _notQuantities = [
  RegExp(r'https?://\S+'),
  RegExp(r'\b10\.\d{4,9}/\S+'),
  RegExp(
    r'\b[A-Za-z]+[\p{Pd}]?\d+[A-Za-z\d]*(?:/\d+[A-Za-z\d]*)*',
    unicode: true,
  ),
  RegExp(
    r'(?<![\d.,])\d+[\p{Pd}]?(?!(?:percent|days?|weeks?|months?|years?|mo|wk|'
    r'yrs?|year-old|fold|mg|mcg|ug|g|kg|ml|l|dl|gy|cgy|mm|cm|iu|mmol|umol|'
    r'ng|pg)\b)[A-Za-z]+\b',
    caseSensitive: false,
    unicode: true,
  ),
  RegExp(r'\b\d+:\d+\b'),
];

const _unitValues = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, //
  'seven': 7, 'eight': 8, 'nine': 9,
};

const _smallValues = {
  ..._unitValues,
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

const _tensValues = {
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'seventy': 70,
  'eighty': 80,
  'ninety': 90,
};

const _romanValues = {'i': '1', 'ii': '2', 'iii': '3', 'iv': '4', 'v': '5'};

final _phaseOrStage = _i(
  r'\b(phase|stage)\s*(iv|v|i{1,3}|[1-5])([abc])?\b(?:\s*/\s*(iv|v|i{1,3}|'
  r'[1-5])([abc])?\b)?',
);

final _digits = RegExp(
  r'(?<![\w.,])(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|(?<![\w.])\.\d+',
);

final _numberWord = _i(
  '\\b(?:(${_tensValues.keys.join('|')})(?:[\\s\\p{Pd}](${_unitValues.keys.join('|')}))?|'
  '(${_smallValues.keys.join('|')}))(?:[\\s\\p{Pd}]+(hundred|thousand))?\\b',
);

final _half = _i(r'\bhalf\b(?![\s\p{Pd}]*li(?:fe|ves)\b)');

final _percentAfter = _i(
  r'^\s*(?:%|percent\b|per cent\b|percentage points?\b)',
);
final _sharedUnit = _i(
  r'^(?:\s*(?:,|;)?\s*(?:vs\.?|versus|and|to|or|,)\s*\.?\d[\d.,]*)+',
);
final _durationAfter = _i(
  r'^[\s\p{Pd}]*(days?|weeks?|wks?|months?|mos?|years?|yrs?)\b',
);
final _hazardBefore = RegExp(
  r'(?:\b[Hh]azard [Rr]atio|\bHR)\b(?:\s+for\s+[\w\s-]{1,40}?)?\s*'
  r'(?:\([^)]*\)\s*|\[[^\]]*\]\s*)?(?:,|:|=|of|was|were|is)?\s*$',
);

/// Normalizes a numeric string: drops thousands separators, adds a leading
/// zero, and drops trailing zeros after the point ("12.0" is "12").
String normalizeNumber(String digits) {
  var text = digits.replaceAll(',', '');
  if (text.startsWith('.')) text = '0$text';
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '');
    if (text.endsWith('.')) text = text.substring(0, text.length - 1);
  }
  text = text.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  return text;
}

String _canonical(double value) {
  final fixed = value.toStringAsFixed(6);
  return normalizeNumber(fixed);
}

/// [text] with confidence intervals blanked out, positions kept.
String maskConfidenceIntervals(String text) =>
    blankOut(text, _confidenceInterval);

/// Every number in [text], sentence by sentence, with its unit and
/// endpoint family.
List<FoundNumber> findNumbers(String text) {
  final found = <FoundNumber>[];
  for (final sentence in splitSentences(text)) {
    found.addAll(_inSentence(sentence));
  }
  return found;
}

List<FoundNumber> _inSentence(String sentence) {
  var masked = maskConfidenceIntervals(sentence);
  final mentions = endpointMentions(sentence);
  final found = <FoundNumber>[];

  FoundNumber make(
    String text,
    String value,
    NumberUnit unit,
    int start, {
    bool isHalf = false,
  }) => FoundNumber(
    text: text,
    value: value,
    unit: unit,
    start: start,
    sentence: sentence,
    family: familyAt(mentions, start),
    isHalf: isHalf,
  );

  for (final match in _phaseOrStage.allMatches(masked)) {
    final unit = match[1]!.toLowerCase() == 'phase'
        ? NumberUnit.phase
        : NumberUnit.stage;
    String numeral(String n, String? sub) =>
        '${_romanValues[n.toLowerCase()] ?? n}${(sub ?? '').toLowerCase()}';
    found.add(make(match[0]!, numeral(match[2]!, match[3]), unit, match.start));
    if (match[4] != null) {
      found.add(
        make(match[0]!, numeral(match[4]!, match[5]), unit, match.start),
      );
    }
  }
  masked = blankOut(masked, _phaseOrStage);
  for (final pattern in _notQuantities) {
    masked = blankOut(masked, pattern);
  }

  NumberUnit unitAt(int start, int end) {
    var after = masked.substring(end);
    // "30.1 vs. 25.4 months" and "10, 20 and 30 months" share one unit.
    final shared = _sharedUnit.firstMatch(after);
    if (shared != null && !_percentAfter.hasMatch(after)) {
      final rest = after.substring(shared.end);
      if (_percentAfter.hasMatch(rest) || _durationAfter.hasMatch(rest)) {
        after = rest;
      }
    }
    if (_percentAfter.hasMatch(after)) return NumberUnit.percent;
    final duration = _durationAfter.firstMatch(after);
    if (duration != null) {
      final word = duration[1]!.toLowerCase();
      if (word.startsWith('d')) return NumberUnit.days;
      if (word.startsWith('w')) return NumberUnit.weeks;
      if (word.startsWith('m')) return NumberUnit.months;
      return NumberUnit.years;
    }
    if (_hazardBefore.hasMatch(masked.substring(0, start))) {
      return NumberUnit.hazardRatio;
    }
    return NumberUnit.none;
  }

  for (final match in _digits.allMatches(masked)) {
    found.add(
      make(
        match[0]!,
        normalizeNumber(match[0]!),
        unitAt(match.start, match.end),
        match.start,
      ),
    );
  }
  for (final match in _numberWord.allMatches(masked)) {
    final unit = unitAt(match.start, match.end);
    final tensWord = match[1];
    final onesWord = match[2];
    final smallWord = match[3];
    final multiplierWord = match[4]?.toLowerCase();
    var value = smallWord != null
        ? _smallValues[smallWord.toLowerCase()]!
        : _tensValues[tensWord!.toLowerCase()]! +
              (onesWord == null ? 0 : _unitValues[onesWord.toLowerCase()]!);
    if (multiplierWord == 'hundred') {
      value *= 100;
    } else if (multiplierWord == 'thousand') {
      value *= 1000;
    }
    // "One" is a number only with a unit or multiplier: "one year", "one hundred", not "one of".
    if (value == 1 && unit == NumberUnit.none) continue;
    found.add(make(match[0]!, '$value', unit, match.start));
  }
  for (final match in _half.allMatches(masked)) {
    found.add(
      make(match[0]!, '50', NumberUnit.percent, match.start, isHalf: true),
    );
  }
  found.sort((a, b) => a.start.compareTo(b.start));
  return found;
}

/// The relative reduction a hazard ratio implies, `(1 - HR) * 100`, as
/// a canonical value.
String hazardComplement(double hazardRatio) =>
    _canonical((1 - hazardRatio) * 100);

/// Months for a duration, for comparing gains across units.
double? inMonths(FoundNumber number) {
  final value = number.number;
  if (value == null) return null;
  return switch (number.unit) {
    NumberUnit.days => value / 30.4375,
    NumberUnit.weeks => value * 7 / 30.4375,
    NumberUnit.months => value,
    NumberUnit.years => value * 12,
    _ => null,
  };
}
