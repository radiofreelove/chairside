import 'findings.dart';

/// Checks [text] for banned hype and for punctuation outside house style.
///
/// [field] names where the text came from.
List<Finding> checkLanguage(String text, {required String field}) => [
  for (final rule in _languageRules)
    for (final match in rule.pattern.allMatches(text))
      Finding(rule.id, rule.message, field: field, excerpt: match[0]),
];

/// Checks that a headline states one finding.
List<Finding> checkHeadlineShape(String headline) {
  for (final pattern in _omnibusPatterns) {
    if (pattern.firstMatch(headline) case final match?) {
      return [
        Finding(
          RuleId.formOmnibusHeadline,
          'State one finding from one study or decision.',
          field: 'headline',
          excerpt: match[0],
        ),
      ];
    }
  }
  return const [];
}

const _symptoms =
    '(?:cancer )?(?:pain|nausea|emesis|vomiting|seizures?|bleeding|infections?|'
    'ha?emolysis)';
const _immuneCells =
    '(?:white (?:blood )?cells?|blood cells?|cells?|neutrophils?)';

// Two words are a thing only after an article or an adjective. Cells that
// break through a wall are fine.
const _breakthrough =
    r'\b(?:break-?throughs?|break throughs|(?:an?|the|this|another|big(?:gest)?|'
    r'great(?:est)?|huge|major|medical|new|real|true) break through)\b';

// "Beat chemotherapy for lung cancer" compares two treatments, so no small
// word may stand between the verb and the illness.
const _beatingAnIllness =
    r'\b(?:beat(?:s|en|ing)?|conquer(?:s|ed|ing)?|defeat(?:s|ed|ing)?) '
    r'(?:(?!(?:and|as|at|by|for|in|of|on|or|than|to|when|with)\b)'
    r'[\w-]+,? ){0,4}'
    r'(?:cancers?|carcinomas?|disease|illness|leuka?emias?|lymphomas?|'
    r'melanomas?|myelomas?|sarcomas?|tumou?rs?)\b';

final _languageRules = <({RuleId id, RegExp pattern, String message})>[
  (
    id: RuleId.hypeCure,
    pattern: _anyCase(r'\b(?:cures?|cured|curing|curatives?|(?:in)?curable)\b'),
    message: 'Never write cure in any form. Name the measured outcome.',
  ),
  (
    id: RuleId.hypeMiracle,
    pattern: _anyCase(r'\bmirac(?:le|ulous)\w*'),
    message: 'Describe the result without calling it a miracle.',
  ),
  (
    id: RuleId.hypeBreakthrough,
    pattern: _anyCase(
      '$_breakthrough(?! $_symptoms\\b)(?! therapy designation)',
    ),
    message:
        'Breakthrough is allowed only for symptoms such as breakthrough pain '
        'and for the FDA Breakthrough Therapy designation.',
  ),
  (
    id: RuleId.hypeGameChanger,
    pattern: _anyCase(r'\bgame[- ]?chang\w*'),
    message: 'Say what changed instead of using this slogan.',
  ),
  (
    id: RuleId.hypeMagicBullet,
    pattern: _anyCase(r'\bmagic[- ]bullets?\b'),
    message: 'Remove this slogan.',
  ),
  (
    id: RuleId.hypeSilverBullet,
    pattern: _anyCase(r'\bsilver[- ]bullets?\b'),
    message: 'Remove this slogan.',
  ),
  (
    id: RuleId.hypeWarOnCancer,
    pattern: _anyCase(r'\bwar (?:on|against|with)\b'),
    message: 'Do not use war language.',
  ),
  (
    id: RuleId.hypeFighting,
    pattern: _anyCase(
      '\\b(?:fight(?:s|ers?)?|fought|'
      '(?<!infection-)fighting|fighting(?! $_immuneCells\\b))\\b',
    ),
    message:
        'Do not use fighting language about people. Infection-fighting white '
        'blood cells are fine.',
  ),
  (
    id: RuleId.hypeBattling,
    pattern: _anyCase('\\bbattl(?:es?|ed|ing)\\b|$_beatingAnIllness'),
    message:
        'Nobody battles or beats an illness. Say living with, treated for, or '
        'what the treatment did.',
  ),
  (
    id: RuleId.hypeWarrior,
    pattern: _anyCase(r'\bwarriors?\b'),
    message: 'Say person or patient.',
  ),
  (
    id: RuleId.hypeLoseTheBattle,
    pattern: _anyCase(
      r'\b(?:los(?:es?|ing)|lost) (?:the|an?|his|her|their|our|my|your) '
      r'(?:\w+ ){0,2}(?:battle|fight)\b',
    ),
    message: 'Say that a person died.',
  ),
  (
    id: RuleId.hypeRevolutionary,
    pattern: _anyCase(
      r'\brevolution(?:s|ary|aries|i[sz]\w*)?\b(?! medicines\b)',
    ),
    message: 'Say what is new instead.',
  ),
  (
    id: RuleId.formExclamationMark,
    pattern: RegExp('[!\u00a1\uff01\u203c\u2049]'),
    message: 'End the sentence with a period.',
  ),
  (
    id: RuleId.formLongDash,
    pattern: RegExp('[\u2012-\u2015\u2e3a\u2e3b]'),
    message: 'Use a comma, a colon, parentheses, or a new sentence.',
  ),
  (
    id: RuleId.formCurlyQuote,
    pattern: RegExp('[\u2018-\u201f\u2032-\u2037]'),
    message: 'Use straight quotation marks and apostrophes.',
  ),
  (
    id: RuleId.formPlaceholder,
    pattern: RegExp(
      r'[\[\]{}]|\b(?:TODO|TBD|TBC|FIXME|XXX+)\b|[Ll]orem [Ii]psum',
    ),
    message: 'Replace the placeholder with a fact, or remove it.',
  ),
];

final _omnibusPatterns = [
  _anyCase(
    r'^(?:\d+|two|three|four|five|six|seven|eight|nine|ten|several|many|'
    r'multiple|a few|a handful of) (?:[\w-]+ ){0,3}(?:treatments|drugs|studies|'
    r'trials|advances|therapies|medicines|findings|updates|approvals|stories|'
    r'tests|discoveries|developments|ways|things|options)\b'
    r'(?! (?:together|combined|in combination|given|taken|used))',
  ),
  _anyCase(
    r'\b(?:round-?up|this week|weekly|monthly|news in brief|at a glance|'
    r'top \d+|digest|highlights)\b',
  ),
  RegExp(';'),
  _anyCase(
    r'\b(?:and|plus) (?:other|more) (?:news|studies|stories|updates|findings|'
    r'research)\b',
  ),
];

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);
