/// Matches Unicode long dashes that Chairside house style forbids.
final longDashPattern = RegExp('[\u2012-\u2015\u2e3a\u2e3b]');

/// Matches curly quotation marks, apostrophes, and primes that Chairside house
/// style forbids.
final curlyQuotePattern = RegExp('[\u2018-\u201f\u2032-\u2037]');

final _emojiPattern = RegExp(
  '[\u{1F000}-\u{1FAFF}\u2600-\u27bf\u2b00-\u2bff\ufe0f]+',
  unicode: true,
);

// An operator, a Markdown image, and an HTML declaration are not shouting.
bool _hasExclamationMark(String text) {
  final length = text.length;
  for (var i = 0; i < length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit == 0x21) {
      final afterLessThan = i > 0 && text.codeUnitAt(i - 1) == 0x3C;
      final beforeOperatorOrImage =
          i + 1 < length &&
          (text.codeUnitAt(i + 1) == 0x3D || text.codeUnitAt(i + 1) == 0x5B);
      if (!afterLessThan && !beforeOperatorOrImage) return true;
    } else if (unit == 0x00A1 ||
        unit == 0xFF01 ||
        unit == 0x203C ||
        unit == 0x2049) {
      return true;
    }
  }
  return false;
}

/// The ways [text] breaks Chairside house style, each named once.
///
/// House style asks for straight quotes, no long dashes, no exclamation marks,
/// and no emoji. The same check covers app copy, the website, and the docs.
List<String> houseStyleProblems(String text) {
  if (text.isEmpty) return const [];
  return [
    if (longDashPattern.hasMatch(text)) 'long dash',
    if (curlyQuotePattern.hasMatch(text)) 'curly quote',
    if (_hasExclamationMark(text)) 'exclamation mark',
    if (_emojiPattern.hasMatch(text)) 'emoji',
  ];
}
