import '../check.dart';
import '../repo.dart';

/// Repository text uses straight quotes, no em or en dashes, no emoji, and
/// describes Chairside as itself rather than as a replacement for anything.
final class HouseStyleCheck implements Check {
  /// Third-party license texts are kept exactly as published.
  static const exemptPrefixes = ['assets/fonts/'];

  static final _rules = <(RegExp, String)>[
    (
      RegExp('[\u2013\u2014]'),
      'En or em dash; use a comma, colon, parentheses or a new sentence',
    ),
    (RegExp('[\u2018\u2019\u201C\u201D]'), 'Curly quote; use straight quotes'),
    (
      RegExp('[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\uFE0F]', unicode: true),
      'Emoji or pictograph; use words',
    ),
    (
      RegExp(r'\b(?:re-?build(?:s|ing)?|re-?built)\b', caseSensitive: false),
      'Describe Chairside as itself, not as a replacement for something earlier',
    ),
  ];

  @override
  String get name => 'house_style';

  @override
  String get description =>
      'No curly quotes, dashes, emoji or replacement framing in repository text.';

  @override
  List<Finding> run(Repo repo) {
    final findings = <Finding>[];
    for (final file in repo.files) {
      if (exemptPrefixes.any(file.startsWith)) {
        continue;
      }
      final text = repo.text(file);
      if (text == null) {
        continue;
      }
      for (final (pattern, message) in _rules) {
        for (final match in pattern.allMatches(text)) {
          findings.add(
            Finding(name, file, message, line: lineOf(text, match.start)),
          );
        }
      }
    }
    return findings;
  }
}
