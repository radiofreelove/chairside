/// Word, sentence and character counting used by every limit, and the cap
/// on stored source text.
library;

/// The most public text kept for one item. Long pages are cut at a
/// paragraph boundary so model costs stay predictable. The pipeline cuts
/// text to this when it stores it and again when it sends it to a model,
/// and the rules check drafts against the same cut text.
const int maxPublicTextCharacters = 12000;

/// Cuts [text] to [limit] characters, at the last paragraph or sentence
/// break before the limit when there is one.
String capText(String text, {int limit = maxPublicTextCharacters}) {
  if (text.length <= limit) return text;
  final head = text.substring(0, limit);
  final paragraph = head.lastIndexOf('\n');
  if (paragraph > limit ~/ 2) return head.substring(0, paragraph).trimRight();
  final sentence = head.lastIndexOf('. ');
  if (sentence > limit ~/ 2) return head.substring(0, sentence + 1);
  return head.trimRight();
}

final _wordCharacter = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _whitespace = RegExp(r'\s+');

/// Words are runs of non-space characters that hold at least one letter or
/// digit. "5,100", "non-small" and "U.S." are one word each; "&" is none.
int countWords(String text) =>
    text.split(_whitespace).where(_wordCharacter.hasMatch).length;

/// Characters as a reader would count them: Unicode code points.
int countCharacters(String text) => text.runes.length;

/// Abbreviations whose full stop does not end a sentence. Lowercase, with
/// inner dots and without the final one.
const _abbreviations = {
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
  'co',
  'jr',
  'sr',
  'u.s',
  'u.k',
  'e.u',
  'a.m',
  'p.m',
};

final _closers = RegExp('["\')\\]]');
final _wordBefore = RegExp(r'([\p{L}.]+)$', unicode: true);
final _lowercase = RegExp(r'\p{Ll}', unicode: true);
final _singleInitial = RegExp(r'^\p{Lu}$', unicode: true);

/// Splits [text] into sentences.
///
/// A sentence ends at `.`, `?` or `!` (and any closing quote or bracket)
/// followed by a space and a word that does not start in lowercase, or by
/// the end of the text. Decimal points, common abbreviations ("vs.",
/// "e.g.", "U.S.") and single initials do not end a sentence. Text with no
/// end mark is one sentence.
List<String> splitSentences(String text) {
  final sentences = <String>[];
  var start = 0;
  var i = 0;
  while (i < text.length) {
    final char = text[i];
    if (char == '.' || char == '?' || char == '!') {
      var end = i + 1;
      while (end < text.length && _closers.hasMatch(text[end])) {
        end++;
      }
      final atEnd = end >= text.length;
      final spaced = !atEnd && _whitespace.hasMatch(text[end]);
      if (atEnd || (spaced && _endsSentence(text, i, end))) {
        final sentence = text.substring(start, end).trim();
        if (sentence.isNotEmpty) sentences.add(sentence);
        start = end;
      }
      i = end;
    } else {
      i++;
    }
  }
  final rest = text.substring(start).trim();
  if (rest.isNotEmpty) sentences.add(rest);
  return sentences;
}

bool _endsSentence(String text, int markIndex, int afterClosers) {
  final next = text.substring(afterClosers).trimLeft();
  if (next.isEmpty) return true;
  if (_lowercase.hasMatch(next[0])) return false;
  if (text[markIndex] != '.') return true;
  final before = _wordBefore.firstMatch(text.substring(0, markIndex));
  if (before == null) return true;
  final word = before[1]!;
  if (_abbreviations.contains(word.toLowerCase())) return false;
  return !_singleInitial.hasMatch(word);
}

/// [text] with each match of [pattern] replaced by spaces of the same
/// length, so positions in the text stay the same.
String blankOut(String text, RegExp pattern) =>
    text.replaceAllMapped(pattern, (m) => ' ' * m[0]!.length);
