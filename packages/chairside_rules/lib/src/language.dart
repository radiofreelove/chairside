/// Language rules: banned stems, punctuation and form.
library;

import 'findings.dart';
import 'text.dart';

RegExp _words(String pattern) =>
    RegExp('\\b(?:$pattern)\\b', caseSensitive: false);

/// A banned stem, the words it blocks and the phrases it allows.
final class _Stem {
  _Stem(this.rule, String blocked, [String? allowed])
    : blocked = _words(blocked),
      allowed = allowed == null ? null : _words(allowed);

  final RuleId rule;
  final RegExp blocked;
  final RegExp? allowed;
}

final _stems = [
  _Stem(RuleId.cure, r'cure[sd]?|curing'),
  _Stem(RuleId.miracle, r'miracles?|miraculous(?:ly)?'),
  _Stem(
    RuleId.breakthrough,
    r'breakthroughs?',
    // Clinical terms and the FDA program name.
    r'breakthrough[\s-]+(?:cancer[\s-]+)?(?:pain|nausea|emesis|seizures?|'
        r'bleeding|infections?|hemolysis)|'
        r'breakthrough[\s-]+therapy[\s-]+designations?',
  ),
  _Stem(RuleId.gameChanger, r'game[\s-]?chang(?:er|ers|ing)'),
  _Stem(RuleId.magicBullet, r'magic[\s-]+bullets?'),
  _Stem(RuleId.silverBullet, r'silver[\s-]+bullets?'),
  _Stem(RuleId.warOnCancer, r'wars?[\s-]+(?:on|against)[\s-]+cancers?'),
  _Stem(
    RuleId.fighting,
    r'fight(?:s|ing|er|ers)?|fought',
    r'infection[\s-]+fighting[\s-]+'
        r'(?:white[\s-]+(?:blood[\s-]+)?cells?|neutrophils?)',
  ),
  _Stem(RuleId.battling, r'battl(?:e|es|ed|ing)'),
  _Stem(RuleId.warrior, r'warriors?'),
  _Stem(
    RuleId.loseTheBattle,
    r'(?:lose|loses|lost|losing)[\s-]+(?:the|their|his|her|a|my|your|our)'
    r'[\s-]+battles?',
  ),
  _Stem(
    RuleId.revolutionary,
    r'revolutionar(?:y|ies)|revolutioni[sz](?:e|es|ed|ing)',
  ),
];

final _exclamation = RegExp('!');

/// En and em dashes, and the other long dashes (U+2012 to U+2015).
final _longDash = RegExp('[\u2012-\u2015]');

/// Curly and low quotes (U+2018 to U+201F) and primes used as quotes.
final _curlyQuote = RegExp('[\u2018-\u201F\u2032\u2033]');

/// Placeholders left from manual drafting. Manual drafts mark gaps with
/// `[[ ... ]]`; any bracket or brace, the usual markers and filler text are
/// caught.
final _placeholders = [
  RegExp(r'[\[\]{}]'),
  RegExp(r'\b(?:TODO|TBD|TBC|FIXME|XXX)\b'),
  RegExp(r'\blorem\s+ipsum\b', caseSensitive: false),
];

/// Checks [text] in [field] against the banned stems and punctuation rules.
List<Finding> checkLanguage(String field, String text) {
  final findings = <Finding>[];
  for (final stem in _stems) {
    final searched = stem.allowed == null
        ? text
        : blankOut(text, stem.allowed!);
    for (final match in stem.blocked.allMatches(searched)) {
      findings.add(
        Finding(
          stem.rule,
          field,
          'uses a banned word',
          excerpt: text.substring(match.start, match.end),
        ),
      );
    }
  }
  void mark(RegExp pattern, RuleId rule, String message) {
    final match = pattern.firstMatch(text);
    if (match != null) {
      findings.add(Finding(rule, field, message, excerpt: match[0]));
    }
  }

  mark(_exclamation, RuleId.exclamationMark, 'has an exclamation mark');
  mark(_longDash, RuleId.longDash, 'has an en or em dash');
  mark(_curlyQuote, RuleId.curlyQuote, 'has a curly quote');
  for (final pattern in _placeholders) {
    mark(pattern, RuleId.placeholder, 'has a placeholder');
  }
  return findings;
}

final _roundupWords = _words(
  r'round[\s-]?ups?|highlights|recap|digest|in brief|news briefs?|'
  r'this week in|top \d+',
);

final _severalThings = RegExp(
  r'\b(?:two|three|four|five|six|seven|eight|nine|ten|several|multiple|'
  r'many|various|\d+)\s+(?:new\s+|different\s+|separate\s+)?'
  r'(?:treatments|therapies|drugs|medicines|trials|studies|approvals|'
  r'advances|findings)\b',
  caseSensitive: false,
);

/// A review or pooled analysis of many studies is one study.
final _reviewOf = RegExp(
  r'\b(?:review|analysis|meta-analysis|metaanalysis|across)(?:\s+of)?\s*$',
  caseSensitive: false,
);

/// Checks that [headline] covers one study or decision, not several.
List<Finding> checkOmnibusHeadline(String headline) {
  final roundup = _roundupWords.firstMatch(headline);
  if (roundup != null) {
    return [
      Finding(
        RuleId.omnibusHeadline,
        'headline',
        'reads as a roundup; one story covers one study or decision',
        excerpt: roundup[0],
      ),
    ];
  }
  for (final match in _severalThings.allMatches(headline)) {
    if (_reviewOf.hasMatch(headline.substring(0, match.start))) continue;
    return [
      Finding(
        RuleId.omnibusHeadline,
        'headline',
        'bundles several treatments or studies into one story',
        excerpt: match[0],
      ),
    ];
  }
  return const [];
}
