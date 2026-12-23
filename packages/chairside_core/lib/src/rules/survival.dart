import 'doubt.dart';
import 'endpoints.dart';
import 'findings.dart';
import 'numbers.dart';
import 'quantities.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// Checks that the story says people lived longer only when the source proves
/// it.
Iterable<Finding> checkSurvivalClaims(
  StoryDraft draft,
  SourceRecord source,
) sync* {
  bool? isProven;
  for (final MapEntry(key: field, value: text) in draft.claimFields.entries) {
    for (final sentence in clinicalSentences(text)) {
      final claim = survivalClaimIn(sentence);
      if (claim == null) continue;
      if (isProven ??= provesLongerSurvival(source)) return;
      yield Finding(
        RuleId.survivalClaimUnsupported,
        'Say that people lived longer only when the source reports a mature, '
        'statistically significant gain in overall survival. Otherwise say '
        'that it is not yet known.',
        field: field,
        excerpt: claim,
      );
    }
  }
}

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);

// ---------------------------------------------------------------------------
// What the story says

/// The words in a normalized [sentence] that claim longer survival, or null
/// when there are none.
///
/// A sentence that calls it unknown, or says that it did not happen, claims
/// nothing.
String? survivalClaimIn(String sentence) {
  for (final pattern in _claims) {
    for (final match in pattern.allMatches(sentence)) {
      final isDenied = _deniedAfter.hasMatch(sentence.substring(match.end));
      if (!isDenied && !isDoubted(sentence, match.start)) return match[0];
    }
  }
  return null;
}

/// As in `living longer has not been proven`.
final _deniedAfter = _anyCase(
  r'^ (?:is|are|was|were|has|have|had|remains?) (?:still )?'
  r'(?:not|never|un\w+|yet to)\b',
);

const _live = 'liv(?:e|es|ed|ing)';
const _survive = 'surviv(?:e|es|ed|ing)';

/// Words for more of something, before or after its name.
const _more =
    r'longer|longest|better|higher|greater|larger|bigger|improv\w+|'
    r'increas\w+|extend\w*|prolong\w*|lengthen\w*|boost\w*|'
    'rais(?:e|es|ed|ing)|doubl(?:e|es|ed|ing)|tripl(?:e|es|ed|ing)';

/// Words for more of something, only after its name.
const _rose =
    'rose|risen|rises|grew|climbed|jumped|went up|went from|gained|gains?|'
    'benefits?|advantages?|edge|favou?r(?:s|ed)?';

/// Words for less of something, before or after its name.
const _less =
    r'lower(?:s|ed|ing)?|less|fewer|smaller|reduc\w+|cut(?:s|ting)?|'
    r'decreas\w+|drop(?:s|ped|ping)?|halv(?:e|es|ed|ing)|prevent\w*|delay\w*|'
    r'postpon\w+|avert\w*|avoid\w*';

/// Words for less of something, only after its name.
const _fell =
    r'fell|fall(?:s|en|ing)?|declin\w+|shrank|shrinks?|went down|rarer|later';

/// Words that say how much, how often, or how surely.
const _amount =
    r'(?:\d+(?:\.\d+)?%?|one|two|three|four|five|six|seven|eight|nine|ten|'
    'eleven|twelve|half|quarters?|thirds?|about|around|nearly|almost|roughly|'
    'approximately|an?|and|average|median|mean|typically|generally|usually|'
    'of|on|for|at|by|up|to|least|most|more|over|than|just|only|some|several|'
    'even|much|far|times|clearly|significantly|slightly|somewhat|little|bit|'
    'extra|additional|also|the|days?|weeks?|months?|years?)';

/// Words that turn a claim around, start another one, or call it open.
const _turns =
    'not|no|never|nor|neither|cannot|without|but|or|while|whereas|although|'
    r"though|because|if|whether|than|\w+n't|same|similar|comparable|equal|"
    'unchanged|unknown|unclear|uncertain|immature';

/// Words about research and not about its result.
const _research =
    'follow-up|study|studies|studied|trials?|research|data|measured|tracked';

/// Up to [most] words, none of which is one of [_turns] or [others].
String _gap(int most, String others) =>
    '(?:(?!(?:$_turns|$others)\\b)'
    "[\\w.,%'-]+ ){0,$most}?";

/// How long people live. Survival without the cancer growing is not meant.
const _survival =
    r'(?:(?<!-free )\bsurvival\b(?! (?:without|free)\b)|\blife expectancy\b|'
    r'\blifespans?\b)';

/// Deaths, but not `the cancer growing or death`, which says nothing on its
/// own about how long people lived.
const _death =
    r'(?:(?<!\bor (?:of |from )?)\b(?:deaths?|dying|mortality)\b(?!,? or\b))';

/// Words after `alive` that make it an outcome of the cancer.
const _notFreeOfCancer =
    r'(?!,? (?:(?:and|but) )?(?:still )?(?:[\w-]+[- ]free|free (?:of|from)|'
    r'without|with no)\b)';

/// Words after `live` that say how or where, and not how long.
const _notInSomeWay = r'(?! (?:with|in|near|alone|at home)\b)';

/// Ways to say that people live longer. Each one is a general form with room
/// for amounts and names, because a model words the same claim in many ways.
final _claims = [
  // People lived 2.5 months longer.
  _anyCase(
    "\\b(?:$_live|$_survive|alive)(?:, [\\w' -]{1,40},)? "
    '(?:(?:(?!with(?:out)?\\b)\\w+ ){0,3}?|(?:$_amount )+)'
    r'(?:longer|longest)\b(?! without\b)',
  ),
  _anyCase('\\b(?:$_live|$_survive) (?:$_amount )*?(?:twice|times) as long\\b'),
  _anyCase(r'\boutliv(?:e|es|ed|ing)\b'),
  // The time until death was longer. It lengthened the time people lived.
  _anyCase(
    r'\btime (?:to|until|before) (?:\w+ )?death\b '
    '${_gap(8, _research)}(?:$_more|later)\\b',
  ),
  _anyCase(
    '\\b(?:$_more) (?:\\w+ ){0,3}?(?:time|long) (?:\\w+ ){0,3}?'
    '(?:$_live\\b$_notInSomeWay|(?:$_survive|alive)\\b)$_notFreeOfCancer',
  ),
  _anyCase(
    '\\b(?:longer|extend\\w*|prolong\\w*|lengthen\\w*) (?:[\\w-]+ ){0,3}?'
    r'(?:life|lives)\b',
  ),
  // Survival was longer.
  _anyCase(
    '$_survival '
    '${_gap(8, 'takes?|taking|needs?|needed|requires?|waits?|$_research')}'
    '(?:$_more|$_rose)\\b',
  ),
  // It improved survival. A survival with its own verb is judged above.
  _anyCase(
    '\\b(?:$_more) ${_gap(6, 'to|quality|$_research')}$_survival'
    r'(?! (?:\w+ )?(?:is|was|were|are|did|has|had|remains?|stayed)\b)',
  ),
  _anyCase(
    r'\b(?:gains?|increases?|improvements?|rise|jump|benefits?) (?:in|for) '
    '(?:\\w+ ){0,2}?$_survival'
    r"(?![^.;]*\b(?:not|no|never|\w+n't)\b)",
  ),
  // The risk of death fell.
  _anyCase(
    '$_death(?: and \\w+)? ${_gap(8, 'and|more|$_more|$_rose')}'
    '(?:$_less|$_fell)\\b',
  ),
  // It lowered the risk of death. Fewer people died.
  _anyCase(
    '\\b(?:$_less) '
    '${_gap(7, 'and|more|$_more|$_rose|doses?|led|leads?|caus\\w*|effects?|'
    'includ\\w*|known')}'
    '(?:$_death|\\bdied?\\b(?!,? or\\b))',
  ),
  _anyCase(r'\bdied? (?:\w+ )?(?:less often|later)\b'),
  _anyCase(r'\bsav(?:e|es|ed|ing) (?:\w+ ){0,3}?lives\b'),
  // More people were alive.
  _anyCase(
    r'\bmore likely to (?:still )?(?:be (?:still )?(?:alive|living)|'
    'survived?|live)\\b$_notInSomeWay$_notFreeOfCancer',
  ),
  _anyCase(
    '\\b(?:more|$_more) '
    '${_gap(9, 'and|time|need\\w*|learn|know|see|how|$_research')}'
    '(?:alive|(?<!\\b(?:who|that) )survived?|still living\\b$_notInSomeWay|'
    '$_live (?:at least|past|beyond|more than|'
    r'for (?=[\w ]{0,12}(?:\d|years|decades)))|'
    'reach(?:ed)? (?:the )?(?:[\\w-]+ ){0,2}?years?)(?!\\w)$_notFreeOfCancer',
  ),
  _anyCase(
    r'\b(?:share|number|percentage|proportion|chances?|odds) of '
    '[^.;]{0,60}?\\b(?:alive|surviving|living)\\b '
    '${_gap(8, 'and|$_research')}(?:$_more|$_rose)\\b',
  ),
  _anyCase(
    '\\b(?:kept|keeps?|keeping) (?:\\w+ ){1,4}?alive\\b$_notFreeOfCancer',
  ),
  // It gave people more time.
  _anyCase(
    r'\b(?:weeks|months|years) (?:to|of) (?:\w+ ){0,2}?(?:life|lives)\b|'
    r'\b(?:weeks|months|years|time) to live\b(?! with\b)|'
    r'\badd(?:s|ed|ing)? (?:[\w.-]+ ){1,6}?to (?:\w+ ){0,3}?'
    r'(?:survival|life|lives|lifespans?)\b|'
    r'\bb(?:ought|uys?|uying) (?:\w+ ){0,4}?time\b',
  ),
  _anyCase(
    r'\b(?:gave|gives?|giving|gain(?:s|ed|ing)?) '
    r"(?:(?!for\b)[\w'-]+,? ){0,4}?"
    r'(?:(?:extra|additional|more) (?:[\w.]+ ){0,4}?|'
    r'(?:[\w.]+ ){1,4}?(?:extra|additional|more) )'
    r'(?:weeks|months|years)\b'
    r'(?! (?:of|before|until|without|between|free|in|on)\b)',
  ),
];

// ---------------------------------------------------------------------------
// What the source proves

final _weak = _anyCase(
  r'\bimmatur\w*|\bnot (?:yet )?mature\b|\bpreliminary\b|\btrend\w*|'
  r'\bexplorator\w*|\bsubgroups?\b|\bsubsets?\b|\bpost[- ]hoc\b|'
  r'\bconsistent with\b|\bsuggest\w*|\bsupport(?:s|ed|ing)?\b|\bmay\b|\bmight\b|'
  r'\bcould\b|\bappear\w*|\bnumerical\w*|\bnot (?:yet )?reached\b|'
  r'\bnon-?significant\w*|\bnot (?:\w+ ){0,2}?(?:significant\w*|differ\w*|'
  r'improv\w*|longer|better|prolong\w*)|\bdid not\b|\bno (?:\w+ ){0,3}?'
  r'(?:differences?|improvements?|benefit|gain)\b|\bshorter\b|\bworse\b|'
  r'\binferior\b|\bbut not\b|\bsimilar (?:overall )?survival\b|'
  r'\bsurvival (?:was|were) (?:similar|comparable)\b',
);
final _immature = _anyCase(r'\bimmatur\w*|\bnot (?:yet )?mature\b');
final _gain = _anyCase(
  r'\bimprov\w*|\blonger\b|\bprolong\w*|\bextend\w*|\bincreas\w*|\bbetter\b|'
  r'\bsuperior\w*|\bbenefit\b|\breduc\w*|\blower\w*|\bhigher\b|\bfewer\b',
);
final _significant = _anyCase(r'(?<!non)(?<!non-)\bsignifican(?:t|tly|ce)\b');

/// Whether [source] proves that people lived longer.
///
/// One clause must name overall survival, report a gain, and be statistically
/// significant, with no sign that the result is early, exploratory, limited to
/// a subgroup, or in doubt. A key secondary outcome counts when it meets the
/// same bar.
bool provesLongerSurvival(SourceRecord source) {
  final clauses = [
    for (final sentence in clinicalSentences('${source.title}\n${source.text}'))
      for (final clause in _clauses(sentence))
        if (_namesOverallSurvival(clause)) clause,
  ];
  if (clauses.any(_immature.hasMatch)) return false;
  return clauses.any((clause) {
    if (_weak.hasMatch(clause)) return false;
    final ratios = relativeRatiosIn(clause);
    if (ratios.any((ratio) => ratio >= 1)) return false;
    final hasGain = _gain.hasMatch(clause) || ratios.isNotEmpty;
    final isSignificant = givesProbability(clause)
        ? hasLowProbability(clause)
        : _significant.hasMatch(clause);
    return hasGain && isSignificant;
  });
}

/// Whether [clause] names overall survival or death.
///
/// The word `survival` alone is not enough, because it could stand for any
/// kind of survival that the article named before.
bool _namesOverallSurvival(String clause) => endpointMentions(clause).any(
  (mention) =>
      mention.endpoint == Endpoint.overallSurvival &&
      clause.substring(mention.start, mention.end).toLowerCase() != 'survival',
);

/// Splits a sentence at semicolons and contrasting words that stand outside
/// parentheses.
List<String> _clauses(String sentence) {
  final clauses = <String>[];
  var start = 0;
  for (final match in _clauseBreak.allMatches(sentence)) {
    final before = sentence.substring(0, match.start);
    final depth =
        RegExp(r'[(\[]').allMatches(before).length -
        RegExp(r'[)\]]').allMatches(before).length;
    if (depth > 0) continue;
    clauses.add(sentence.substring(start, match.start));
    start = match.start;
  }
  return [...clauses, sentence.substring(start)];
}

final _clauseBreak = RegExp(r';|, (?:but|whereas|while|although)\b');
