import 'doubt.dart';
import 'findings.dart';
import 'limits.dart';
import 'quantities.dart';

/// Checks [text] for direct medical advice, banned hype, and punctuation
/// outside house style.
///
/// [field] names where the text came from.
List<Finding> checkLanguage(String text, {required String field}) =>
    checkLanguageWithSentences(
      text,
      field: field,
      sentences: clinicalSentences(text),
    );

/// Checks [text] for language rules, reusing pre-split normalized [sentences].
List<Finding> checkLanguageWithSentences(
  String text, {
  required String field,
  required List<String> sentences,
}) => [
  for (final rule in _languageRules)
    for (final match in rule.pattern.allMatches(text))
      Finding(rule.id, rule.message, field: field, excerpt: match[0]),
  for (final sentence in sentences) ...[
    if (_medicalAdviceMatch(sentence) case final excerpt?)
      Finding(
        RuleId.directMedicalAdvice,
        'Do not give treatment or dosing instructions to readers. Report what '
        'happened in the study, or suggest asking the care team.',
        field: field,
        excerpt: excerpt,
      ),
    if (_neverReturns.firstMatch(sentence) case final match?
        when !isDoubted(sentence, match.start))
      Finding(
        RuleId.hypeCure,
        'Never promise that cancer will not return or is gone for good. Name '
        'the measured outcome.',
        field: field,
        excerpt: match[0],
      ),
  ],
];

String? _medicalAdviceMatch(String sentence) {
  final isSubjectDose = _subjectDosePhrase.hasMatch(sentence);
  for (final (index, pattern) in _medicalAdvicePatterns.indexed) {
    if (index == 0 && isSubjectDose) continue;
    if (pattern.firstMatch(sentence) case final match?) return match[0];
  }
  for (final match in _dosingVerbWord.allMatches(sentence)) {
    final target = match[1]!;
    if (isMedicineName(target)) return match[0];
  }
  return null;
}

final _subjectDosePhrase = _anyCase(
  r'^(?:lower|cut|double) (?:[\w-]+ ){0,2}?'
  r'(?:doses?|dosages?|amounts?|treatments?|therap(?:y|ies))'
  r'(?: (?:of|in|for|with)(?: [\w-]+){1,4}?)? '
  r'(?:was|were|is|are|worked|performed|did|had|has|have|showed|helped|kept|'
  r'caused|led|gave|reduced|lowered|cut|improved|remained|stayed|can|could|'
  r'may|might)\b',
);

const _dosingVerbs =
    r'(?:stop|pause|hold|withhold|skip|lower|reduce|cut|halve|double|increase|'
    r'raise|adjust|change|switch|restart|resume|start|begin|take|avoid|'
    r'discontinue)';

final _medicalAdvicePatterns = [
  _anyCase(
    '^(?:(?:if|when|once|whenever) [^,;]{1,90}, )?'
    r"(?:please )?(?:then )?(?:do not |don't |never )?"
    '$_dosingVerbs '
    r'(?:(?:[\w-]+ ){0,3}?(?:pills?|tablets?|capsules?|doses?|dosages?|'
    r'medicines?|medications?|drugs?|treatments?|therap(?:y|ies)|infusions?|'
    r'injections?|shots?)\b|'
    r'for \d+ (?:days?|weeks?|hours?|months?|cycles?)\b|'
    r'(?:again )?at a (?:lower|higher|smaller|reduced) (?:amount|dose)\b|'
    r'taking (?:it|the|this|your)\b|'
    r'it (?:with|without|on|until|every|once|twice|daily)\b)',
  ),
  _anyCase(
    r'(?:^|, (?:then )?)(?:take|start|resume|restart|use) '
    r'\d+(?:\.\d+)? ?(?:mg|mcg|g|ml|pills?|tablets?|capsules?|doses?)\b',
  ),
  _anyCase(
    '\\b$_dosingVerbs your (?:[\\w-]+ ){0,2}?(?:pills?|tablets?|capsules?|'
    r'doses?|dosages?|medicines?|medications?|drugs?|treatments?|'
    r'therap(?:y|ies))\b',
  ),
  _anyCase(
    r'\byou (?:should|must|need to|ought to|have to)\b|'
    r'\b(?:anyone|people|patients|adults|women|men|readers|those) '
    r'(?:who [^,;]{1,60}? )?(?:should|must|need to|ought to|have to) '
    '(?:not )?$_dosingVerbs\\b|'
    r'\b(?:ask|tell) your (?:doctor|oncologist|nurse|care team|clinician|'
    r'pharmacist) to (?:prescribe|switch|lower|raise|stop|start|change|give)\b',
  ),
];

final _dosingVerbWord = RegExp(
  r'(?:^|(?:if|when|once|whenever) [^,;]{1,90}, |\b(?:should|must|need to|'
  r'ought to|have to) (?:not )?|\bthen )'
  r'(?:stop|pause|hold|withhold|skip|lower|reduce|cut|halve|double|increase|'
  r'raise|adjust|change|switch|restart|resume|start|begin|take|avoid|'
  r'discontinue) ([A-Za-z][A-Za-z-]{4,})',
  caseSensitive: false,
);

final _neverReturns = _anyCase(
  r'\b(?:the )?(?:cancers?|disease|tumou?rs?|leuka?emia|lymphoma|myeloma|'
  r'melanoma) (?:(?:will (?:not|never)|won\x27t|cannot|can\x27t) '
  r'(?:come back|return|recur|relapse)|'
  r'never (?:comes? back|returns?|recurs?|relapses?)|'
  r'is gone (?:for good|forever))\b|'
  r'\bfree of (?:cancers?|disease|tumou?rs?) (?:for good|forever|for life)\b',
);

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
