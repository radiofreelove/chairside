import '../check.dart';
import '../repo.dart';

/// Repository text uses straight quotes, no en or em dashes and no emoji.
final class HouseStyleCheck implements Check {
  /// Third-party license texts are kept exactly as published.
  static const exemptPrefixes = ['assets/fonts/'];

  static final _rules = <(RegExp, String)>[
    (
      RegExp('[\u2012-\u2015]'),
      'En or em dash; use a comma, colon, parentheses or a new sentence',
    ),
    (RegExp('[\u2018-\u201F]'), 'Curly quote; use straight quotes'),
    (
      RegExp('[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\uFE0F]', unicode: true),
      'Emoji or pictograph; use words',
    ),
  ];

  @override
  String get name => 'house_style';

  @override
  String get description =>
      'No curly quotes, en or em dashes or emoji in repository text.';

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
