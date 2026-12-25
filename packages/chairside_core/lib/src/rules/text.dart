import 'dart:math' as math;

/// Returns a case-insensitive regular expression for [pattern].
RegExp anyCase(String pattern) => RegExp(pattern, caseSensitive: false);

/// Abbreviations whose period does not end a sentence.
const nonTerminalAbbreviations = {
  'vs',
  'e.g',
  'i.e',
  'al',
  'approx',
  'dr',
  'mr',
  'mrs',
  'ms',
  'prof',
  'st',
  'no',
  'fig',
  'inc',
  'ltd',
};

final _letterOrDigit = RegExp('[A-Za-z0-9\u00c0-\u024f]');
final _whitespace = RegExp(r'\s+');

/// The words in [text]: runs between spaces that hold a letter or a digit.
List<String> wordsIn(String text) => [
  for (final token in text.split(_whitespace))
    if (_letterOrDigit.hasMatch(token)) token,
];

/// How many words [text] has.
int countWords(String text) => wordsIn(text).length;

/// Splits [text] into sentences.
///
/// Decimal points, known abbreviations, and initials such as `U.S.` do not end
/// a sentence. A line break always does.
List<String> splitSentences(String text) {
  final sentences = <String>[];
  for (final line in text.split('\n')) {
    var start = 0;
    for (final match in _terminator.allMatches(line)) {
      if (!_endsSentence(line, match)) continue;
      sentences.add(line.substring(start, match.end).trim());
      start = match.end;
    }
    sentences.add(line.substring(start).trim());
  }
  return [
    for (final sentence in sentences)
      if (_letterOrDigit.hasMatch(sentence)) sentence,
  ];
}

/// A period, question mark, or exclamation mark, with any closing quotes or
/// brackets, before a space or the end of the line.
final _terminator = RegExp('[.?!]+["\'\u201d\u2019)\\]]*(?=\\s|\$)');
final _dottedInitials = RegExp(r'^(?:[A-Za-z]\.)*[A-Za-z]$');
final _trailingWhitespace = RegExp(r'\s*$');
final _startsWithDigit = RegExp(r'\s*[(#]?\d');
final _sentenceOpener = RegExp(
  r'\s*(?:The|This|These|That|It|In|A|An|People|Patients|They|But|For|At|'
  r'About|Doctors|Researchers|More|Most|No|Two|Three|We|If|When|After)\b',
);

bool _isAsciiLetterOrPeriod(int codeUnit) =>
    (codeUnit >= 0x41 && codeUnit <= 0x5a) ||
    (codeUnit >= 0x61 && codeUnit <= 0x7a) ||
    codeUnit == 0x2e;

bool _endsSentence(String line, RegExpMatch match) {
  if (!line.startsWith('.', match.start)) return true;
  if (_trailingWhitespace.matchAsPrefix(line, match.end) != null) return true;
  var wordStart = match.start;
  while (wordStart > 0 &&
      _isAsciiLetterOrPeriod(line.codeUnitAt(wordStart - 1))) {
    wordStart--;
  }
  if (wordStart == match.start) return true;
  final word = line.substring(wordStart, match.start);
  final lower = word.toLowerCase();
  if (lower == 'no' || lower == 'fig') {
    return _startsWithDigit.matchAsPrefix(line, match.end) == null;
  }
  if (nonTerminalAbbreviations.contains(lower)) return false;
  if (_dottedInitials.hasMatch(word) && word != 'I' && word != 'a') {
    return _sentenceOpener.matchAsPrefix(line, match.end) != null;
  }
  return true;
}

/// Words whose spelling misleads the general syllable rules.
const _syllableExceptions = {
  'argue': 2,
  'biopsied': 3,
  'business': 2,
  'cement': 2,
  'clothes': 1,
  'complement': 3,
  'element': 3,
  'evening': 2,
  'every': 2,
  'everyday': 3,
  'everyone': 3,
  'everything': 3,
  'fluid': 2,
  'fluids': 2,
  'friend': 1,
  'friendly': 2,
  'friends': 1,
  'headaches': 2,
  'hundred': 2,
  'hundreds': 2,
  'implement': 3,
  'lifetime': 2,
  'pancreas': 3,
  'rely': 2,
  'someone': 2,
  'something': 2,
  'sometimes': 2,
  'somewhat': 2,
  'supplement': 3,
  'supplements': 3,
  'therefore': 2,
};

final _vowelGroup = RegExp('[aeiouy]+');
final _notLetters = RegExp("[^a-z']");
final _silentEnding = RegExp(
  r'(?:[^aeiouy]e|[^aeiouytd]ed|[^aeiouyszcgx]es|(?:gu|qu)e)$',
);
final _voicedEnding = RegExp(r'(?:[^aeiouyl]le|[^aeiouyl]les|[cs]hes)$');
final _silentInside = RegExp(r'[^aeiouy]e(?:ly|ment|ments|ful|less|ness)$');
final _quietEty = RegExp(r'[^aeiouy]ety$');
final _splitVowels = [
  // Two spoken vowels in one written group.
  RegExp(r'(?<![tcsgx])ia'),
  RegExp(r'(?<![tcsgxln])io'),
  RegExp('iu'),
  RegExp('(?<![qg])ua'),
  RegExp('(?<![tc])ien'),
  RegExp('scien'),
  RegExp('iet'),
  RegExp('[eoy]ing'),
  RegExp('crea(?=t)'),
  RegExp('react'),
  RegExp(r'(?<=[aeiouy].*[^aeiouy])ea$'),
];
final _contraction = RegExp(r"[dst]n't$");
final _outerApostrophes = RegExp(r"^'+|'+$");

/// An estimate of how many syllables [word] has when spoken.
///
/// Hyphenated words are counted part by part. A number counts as one.
int countSyllables(String word) {
  var total = 0;
  for (final part in word.toLowerCase().split('-')) {
    final letters = part
        .replaceAll('\u2019', "'")
        .replaceAll(_notLetters, '')
        .replaceAll(_outerApostrophes, '');
    if (letters.isNotEmpty) total += _syllablesInPart(letters);
  }
  return math.max(1, total);
}

int _syllablesInPart(String word) {
  if (_syllableExceptions[word] case final known?) return known;
  var count = _vowelGroup.allMatches(word).length;
  if (count > 1 &&
      _silentEnding.hasMatch(word) &&
      !_voicedEnding.hasMatch(word)) {
    count--;
  }
  if (word.length > 4 && _silentInside.hasMatch(word)) count--;
  if (word.length > 4 && _quietEty.hasMatch(word)) count--;
  for (final pattern in _splitVowels) {
    count += pattern.allMatches(word).length;
  }
  if (_contraction.hasMatch(word)) count++;
  return math.max(1, count);
}

/// The Flesch-Kincaid grade level of [passages], taken together.
///
/// The formula is `0.39 * words / sentences + 11.8 * syllables / words -
/// 15.59`. Words for which [isExempt] returns true are left out entirely.
double fleschKincaidGrade(
  List<String> passages, {
  bool Function(String word)? isExempt,
}) {
  var sentences = 0;
  var words = 0;
  var syllables = 0;
  for (final passage in passages) {
    sentences += splitSentences(passage).length;
    for (final token in wordsIn(passage)) {
      if (isExempt != null && isExempt(bareWord(token))) continue;
      words++;
      syllables += countSyllables(token);
    }
  }
  if (sentences == 0 || words == 0) return 0;
  return 0.39 * words / sentences + 11.8 * syllables / words - 15.59;
}

/// [token] without the punctuation around it.
String bareWord(String token) => token.replaceAll(_outerPunctuation, '');

final _outerPunctuation = RegExp(
  '^[^A-Za-z0-9\u00c0-\u024f]+|[^A-Za-z0-9\u00c0-\u024f]+\$',
);

/// Invisible Unicode filler marks and variation selectors outside category `C`.
///
/// These code points (combining grapheme joiner, Hangul fillers, Mongolian
/// free variation selectors, and Unicode variation selectors) render invisibly
/// without being classified as `\p{C}` control or format characters.
final invisibleFillerMarks = RegExp(
  r'[\u034f\u115f\u1160\u180b-\u180e\u3164\ufe00-\ufe0f\uffa0]|'
  r'[\u{e0100}-\u{e01ef}]',
  unicode: true,
);

/// Returns [text] without characters that nobody can see.
///
/// Control codes, zero-width characters, direction marks, and Unicode variation
/// selectors can hide words from a person and still reach a model.
String visibleText(String text) => text.replaceAll(_invisible, '');

final _invisible = RegExp(
  r'[^\P{C}\n\t]|'
  '${invisibleFillerMarks.pattern}',
  unicode: true,
);

/// Unifies whitespace, decimal dots, dashes, and quotation marks in [text].
///
/// Replaces runs of whitespace with a single ASCII space, middle-dot decimal
/// separators between digits with `.`, Unicode dashes and minus signs with `-`,
/// and curly or prime quotation marks with `'` or `"`.
String normalizeGlyphs(String text) {
  var result = text;
  for (final (pattern, replacement) in _glyphs) {
    result = result.replaceAll(pattern, replacement);
  }
  return result;
}

final _glyphs = [
  (RegExp(r'\s+'), ' '),
  (RegExp('(?<=\\d)[\u00b7\u2027\u2219](?=\\d)'), '.'),
  (RegExp('[\u2010-\u2015\u2212]'), '-'),
  (RegExp('[\u2018-\u201b\u2032]'), "'"),
  (RegExp('[\u201c-\u201f\u2033]'), '"'),
];

// Digit groups written with thin or non-breaking spaces.
final _digitGroupSpace = RegExp(
  '(?<=\\d)[\u2009\u202f\u00a0](?=\\d{3}(?!\\d))',
);

/// Rewrites typography so that the same fact always has the same spelling.
///
/// Journals print decimals as `0.49`, `0·49`, or `.49`, group digits with
/// commas or thin spaces, and use several dashes and quotation marks. Stories
/// write `74 percent` where a journal prints `74%`. After this step all of
/// them compare as plain text.
String normalizeClinicalText(String raw) {
  var text = normalizeGlyphs(visibleText(raw).replaceAll(_digitGroupSpace, ''));
  for (final (pattern, replacement) in _typography) {
    text = text.replaceAllMapped(pattern, replacement);
  }
  return text.trim();
}

final _typography = <(RegExp, String Function(Match))>[
  // The signs for the Roman numerals one to four.
  (RegExp('\u2160'), (_) => 'I'),
  (RegExp('\u2161'), (_) => 'II'),
  (RegExp('\u2162'), (_) => 'III'),
  (RegExp('\u2163'), (_) => 'IV'),
  (
    RegExp(r'(?<![\d.,])\d{1,3}(?:,\d{3})+(?![\d,])'),
    (match) => match[0]!.replaceAll(',', ''),
  ),
  (RegExp(r'(?<![\d.])\.(?=\d)'), (_) => '0.'),
  (RegExp(r'(?<=\d) ?(?:percent|per cent|pct)\b'), (_) => '%'),
  (RegExp(r'(?<=\d) %'), (_) => '%'),
];
