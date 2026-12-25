/// Matches Unicode long dashes that Chairside house style forbids.
final longDashPattern = RegExp('[\u2012-\u2015\u2e3a\u2e3b]');

/// Matches curly quotation marks, apostrophes, and primes that Chairside house
/// style forbids.
final curlyQuotePattern = RegExp('[\u2018-\u201f\u2032-\u2037]');

final _problems = <(String, RegExp)>[
  ('long dash', longDashPattern),
  ('curly quote', curlyQuotePattern),
  // An operator, a Markdown image, and an HTML declaration are not shouting.
  ('exclamation mark', RegExp(r'(?<!<)!(?![=\[])|[\u00a1\uff01\u203c\u2049]')),
  (
    'emoji',
    RegExp(
      '[\u{1F000}-\u{1FAFF}\u2600-\u27bf\u2b00-\u2bff\ufe0f]+',
      unicode: true,
    ),
  ),
];

/// The ways [text] breaks Chairside house style, each named once.
///
/// House style asks for straight quotes, no long dashes, no exclamation marks,
/// and no emoji. The same check covers app copy, the website, and the docs.
List<String> houseStyleProblems(String text) {
  if (text.isEmpty) return const [];
  return [
    for (final (name, pattern) in _problems)
      if (pattern.hasMatch(text)) name,
  ];
}
