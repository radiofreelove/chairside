import 'doubt.dart';
import 'endpoints.dart';
import 'findings.dart';
import 'numbers.dart';
import 'parsed_context.dart';
import 'quantities.dart';
import 'source_record.dart';
import 'story_draft.dart';
import 'text.dart';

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

/// Checks survival claims using pre-parsed call-scoped [context].
Iterable<Finding> checkSurvivalClaimsWithContext(
  SourceRecord source,
  ParsedDraftContext context,
) sync* {
  bool? isProven;
  for (final MapEntry(key: field, value: sentences)
      in context.claimSentences.entries) {
    for (final parsed in sentences) {
      final claim = _survivalClaimIn(
        parsed.text,
        attributedEndpoints: parsed.attributedEndpoints,
      );
      if (claim == null) continue;
      if (isProven ??= provesLongerSurvivalWithContext(context)) return;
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

// ---------------------------------------------------------------------------
// What the story says

/// The words in a normalized [sentence] that claim longer survival, or null
/// when there are none.
///
/// A sentence that calls it unknown, or says that it did not happen, claims
/// nothing.
String? survivalClaimIn(String sentence) => _survivalClaimIn(sentence);

String? _survivalClaimIn(
  String sentence, {
  List<AttributedQuantity>? attributedEndpoints,
}) {
  for (final pattern in _claims) {
    for (final match in pattern.allMatches(sentence)) {
      final isDenied = _deniedAfter.hasMatch(sentence.substring(match.end));
      if (!isDenied && !isDoubted(sentence, match.start)) return match[0];
    }
  }
  return _implicitSurvivalClaim(
    sentence,
    attributedEndpoints: attributedEndpoints,
  );
}

/// As in `living longer has not been proven`.
final _deniedAfter = anyCase(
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
  anyCase(
    "\\b(?:$_live|$_survive|alive)(?:, [\\w' -]{1,40},)? "
    '(?:(?:(?!with(?:out)?\\b)\\w+ ){0,3}?|(?:$_amount )+)'
    r'(?:longer|longest)\b(?! without\b)',
  ),
  anyCase('\\b(?:$_live|$_survive) (?:$_amount )*?(?:twice|times) as long\\b'),
  anyCase(r'\boutliv(?:e|es|ed|ing)\b'),
  // The time until death was longer. It lengthened the time people lived.
  anyCase(
    r'\btime (?:to|until|before) (?:\w+ )?death\b '
    '${_gap(8, _research)}(?:$_more|later)\\b',
  ),
  anyCase(
    '\\b(?:$_more) (?:\\w+ ){0,3}?(?:time|long) (?:\\w+ ){0,3}?'
    '(?:$_live\\b$_notInSomeWay|(?:$_survive|alive)\\b)$_notFreeOfCancer',
  ),
  anyCase(
    '\\b(?:longer|extend\\w*|prolong\\w*|lengthen\\w*) (?:[\\w-]+ ){0,3}?'
    r'(?:life|lives)\b',
  ),
  // Survival was longer.
  anyCase(
    '$_survival '
    '${_gap(8, 'takes?|taking|needs?|needed|requires?|waits?|$_research')}'
    '(?:$_more|$_rose)\\b',
  ),
  // It improved survival. A survival with its own verb is judged above.
  anyCase(
    '\\b(?:$_more) ${_gap(6, 'to|quality|$_research')}$_survival'
    r'(?! (?:\w+ )?(?:is|was|were|are|did|has|had|remains?|stayed)\b)',
  ),
  anyCase(
    r'\b(?:gains?|increases?|improvements?|rise|jump|benefits?) (?:in|for) '
    '(?:\\w+ ){0,2}?$_survival'
    r"(?![^.;]*\b(?:not|no|never|\w+n't)\b)",
  ),
  // The risk of death fell.
  anyCase(
    '$_death(?: and \\w+)? ${_gap(8, 'and|more|$_more|$_rose')}'
    '(?:$_less|$_fell)\\b',
  ),
  // It lowered the risk of death. Fewer people died.
  anyCase(
    '\\b(?:$_less) '
    '${_gap(7, 'and|more|$_more|$_rose|doses?|led|leads?|caus\\w*|effects?|'
    'includ\\w*|known')}'
    '(?:$_death|\\bdied?\\b(?!,? or\\b))',
  ),
  anyCase(r'\bdied? (?:\w+ )?(?:less often|later)\b'),
  anyCase(r'\bsav(?:e|es|ed|ing) (?:\w+ ){0,3}?lives\b'),
  // More people were alive.
  anyCase(
    r'\bmore likely to (?:still )?(?:be (?:still )?(?:alive|living)|'
    'survived?|live)\\b$_notInSomeWay$_notFreeOfCancer',
  ),
  anyCase(
    '\\b(?:more|$_more) '
    '${_gap(9, 'and|time|need\\w*|learn|know|see|how|$_research')}'
    '(?:alive|(?<!\\b(?:who|that) )survived?|still living\\b$_notInSomeWay|'
    '$_live (?:at least|past|beyond|more than|'
    r'for (?=[\w ]{0,12}(?:\d|years|decades)))|'
    'reach(?:ed)? (?:the )?(?:[\\w-]+ ){0,2}?years?)(?!\\w)$_notFreeOfCancer',
  ),
  anyCase(
    r'\b(?:share|number|percentage|proportion|chances?|odds) of '
    '[^.;]{0,60}?\\b(?:alive|surviving|living)\\b '
    '${_gap(8, 'and|$_research')}(?:$_more|$_rose)\\b',
  ),
  anyCase(
    '\\b(?:kept|keeps?|keeping) (?:\\w+ ){1,4}?alive\\b$_notFreeOfCancer',
  ),
  // It gave people more time.
  anyCase(
    r'\b(?:weeks|months|years) (?:to|of) (?:\w+ ){0,2}?(?:life|lives)\b|'
    r'\b(?:weeks|months|years|time) to live\b(?! with\b)|'
    r'\badd(?:s|ed|ing)? (?:[\w.-]+ ){1,6}?to (?:\w+ ){0,3}?'
    r'(?:survival|life|lives|lifespans?)\b|'
    r'\bb(?:ought|uys?|uying) (?:\w+ ){0,4}?time\b',
  ),
  anyCase(
    r'\b(?:gave|gives?|giving|gain(?:s|ed|ing)?) '
    r"(?:(?!for\b)[\w'-]+,? ){0,4}?"
    r'(?:(?:extra|additional|more) (?:[\w.]+ ){0,4}?|'
    r'(?:[\w.]+ ){1,4}?(?:extra|additional|more) )'
    r'(?:weeks|months|years|birthdays?|anniversaries|holidays?|milestones?)\b'
    r'(?! (?:of|before|until|without|between|free|in|on)\b)',
  ),
];

final _survivalCaveat = anyCase(
  r'\b(?:not (?:yet )?(?:known|clear|proven|shown|powered|tested)|too early|'
  r'unknown|unclear|uncertain|immature|did not (?:differ|show|improve)'
  r'(?! in (?:[\w-]+ ){0,3}?(?:side effects?|adverse|toxicit\w*|harms?|'
  r'symptoms?|nausea|pain|fatigue|quality of life|responses?)\b)|'
  r'no (?:clear |significant )?(?:difference|benefit|survival)'
  r'(?! in (?:[\w-]+ ){0,3}?(?:side effects?|adverse|toxicit\w*|harms?|'
  r'symptoms?|nausea|pain|fatigue|quality of life|responses?)\b))\b',
);
final _aliveWord = anyCase(
  r'\b(?:alive|surviving|still living|overall survival)\b',
);
final _deathWord = anyCase(
  r'(?<!\bor (?:of |from )?)\b(?:died|deaths?|mortality)\b(?!,? or\b)',
);
final _deathPieceSplit = anyCase(
  r'[;,]|\band\b|\bversus\b|\bvs\.?\b|\bcompared (?:with|to)\b',
);
final _controlGroup = anyCase(
  r'\b(?:on|with|in|for|given|taking|receiving) (?:the )?'
  r'(?:placebo|dummy|sham|control|standard|usual)\b',
);

/// Detects bare landmark survival comparisons (`82% alive vs 71%`) or fewer
/// raw deaths on the study drug than on control without a caveat.
String? _implicitSurvivalClaim(
  String sentence, {
  List<AttributedQuantity>? attributedEndpoints,
}) {
  if (_survivalCaveat.hasMatch(sentence)) return null;
  if (_aliveWord.hasMatch(sentence) && !_deathWord.hasMatch(sentence)) {
    final attributed = attributedEndpoints ?? attributeEndpoints(sentence);
    final alivePercents = [
      for (final (:quantity, :endpoints) in attributed)
        if (quantity.unit == QuantityUnit.percent &&
            endpoints.length == 1 &&
            endpoints.contains(Endpoint.overallSurvival) &&
            !isDoubted(sentence, quantity.start))
          quantity,
    ];
    if ({for (final it in alivePercents) it.value}.length >= 2) {
      return alivePercents.first.text;
    }
  }
  if (_deathWord.hasMatch(sentence)) {
    final counts =
        <
          ({double value, bool isRate, bool isControl, String text, int start})
        >[];
    var offset = 0;
    var sawDeath = false;
    for (final match in _deathPieceSplit.allMatches(sentence)) {
      final piece = sentence.substring(offset, match.start);
      final matched = _collectDeathCount(
        piece,
        offset,
        sentence,
        counts,
        afterDeath: sawDeath,
      );
      if (matched) sawDeath = true;
      offset = match.end;
    }
    _collectDeathCount(
      sentence.substring(offset),
      offset,
      sentence,
      counts,
      afterDeath: sawDeath,
    );
    final controls = counts.where((it) => it.isControl).toList();
    final actives = counts.where((it) => !it.isControl).toList();
    for (final active in actives) {
      if (controls.any(
        (control) =>
            active.isRate == control.isRate && active.value < control.value,
      )) {
        return active.text;
      }
    }
  }
  return null;
}

final _nonDeathEvent = anyCase(
  r'\b(?:side effects?|adverse|toxicit\w*|harms?|symptoms?|nausea|pain|'
  r'fatigue|rash|diarrhea|quality of life|responses?|stopped|discontinued|'
  r'withdrew)\b',
);

bool _collectDeathCount(
  String piece,
  int offset,
  String sentence,
  List<({double value, bool isRate, bool isControl, String text, int start})>
  out, {
  required bool afterDeath,
}) {
  final hasDeath = _deathWord.hasMatch(piece);
  final inheritedControl =
      afterDeath &&
      _controlGroup.hasMatch(piece) &&
      !_nonDeathEvent.hasMatch(piece);
  if (!hasDeath && !inheritedControl) return false;
  for (final quantity in parseQuantities(piece)) {
    double? value;
    var isRate = false;
    if (quantity.unit == QuantityUnit.pair) {
      final parts = quantity.value.split('/');
      if (parts.length == 2) {
        final part = double.tryParse(parts[0]);
        final whole = double.tryParse(parts[1]);
        if (part != null && whole != null && whole > 0) {
          value = part / whole;
          isRate = true;
        }
      }
    } else if (quantity.unit == QuantityUnit.percent) {
      final raw = double.tryParse(quantity.value);
      if (raw != null) {
        value = raw / 100;
        isRate = true;
      }
    } else if (quantity.unit == QuantityUnit.none) {
      value = double.tryParse(quantity.value);
    }
    if (value == null) continue;
    final start = offset + quantity.start;
    if (isDoubted(sentence, start)) return hasDeath;
    out.add((
      value: value,
      isRate: isRate,
      isControl: _controlGroup.hasMatch(piece),
      text: quantity.text,
      start: start,
    ));
    return hasDeath;
  }
  return hasDeath;
}

// ---------------------------------------------------------------------------
// What the source proves

final _weak = anyCase(
  r'\bimmatur\w*|\bnot (?:yet )?mature\b|\bpreliminary\b|\btrend\w*|'
  r'\bexplorator\w*|\bsubgroups?\b|\bsubsets?\b|\bpost[- ]hoc\b|'
  r'\bnon-?inferior\w*|'
  r'\bconsistent with\b|\bsuggest\w*|\bsupport(?:s|ed|ing)?\b|\bmay\b|\bmight\b|'
  r'\bcould\b|\bappear\w*|\bnumerical\w*|\bnot (?:yet )?reached\b|'
  r'\bnot (?:formally |statistically |yet )?tested\b|\bnot powered\b|'
  r'\bnon-?significant\w*|\bnot (?:\w+ ){0,2}?(?:significant\w*|differ\w*|'
  r'improv\w*|longer|better|prolong\w*)|\bdid not\b|\bno (?:\w+ ){0,3}?'
  r'(?:differences?|improvements?|benefit|gain)\b|\bshorter\b|\bworse\b|'
  r'\binferior\b|\bbut not\b|\bsimilar (?:overall )?survival\b|'
  r'\bsurvival (?:was|were) (?:similar|comparable)\b',
);
final _explicitNoGain = anyCase(
  r'\bdid not (?:differ|improve|prolong|extend)\b|'
  r'\bno (?:significant )?(?:difference|improvement|benefit|gain)\b|'
  r'\bnot (?:statistically )?significant\b|'
  r'\bnon-?significant\b',
);
final _immature = anyCase(r'\bimmatur\w*|\bnot (?:yet )?mature\b');
final _historicalLook = anyCase(
  r'\bat the (?:first|earlier|prior|previous|interim|initial) '
  r'(?:planned )?(?:look|analysis|cutoff)\b',
);
final _finalAnalysis = anyCase(
  r'\bat the final (?:overall survival )?analysis\b',
);
final _notTested = anyCase(r'\bnot (?:formally |statistically )?tested\b');
final _subgroupIntro = anyCase(
  r'\b(?:subgroups?|subsets?|explorator\w*|post[- ]hoc)\b',
);
final _overallPopulation = anyCase(
  r'\b(?:full|overall|entire|total|all|intention-to-treat|ITT|primary) '
  r'(?:trial |study )?(?:population|cohort|analysis|patients|group)\b',
);
final _restrictedGroup = anyCase(
  r'\b(?:among|in|for) (?:the )?(?:\d+ )?'
  r'(?:patients|people|adults|women|men|participants) '
  r'(?:whose|with|carrying|harbou?ring|expressing|positive for)\b',
);
final _backGroupRef = anyCase(
  r'\b(?:in|among|for) (?:that|this|these|those) '
  r'(?:groups?|patients?|adults|women|men|participants?|population|cohort)\b',
);
final _introducesNext = anyCase(r'(?:as follows|below)\.?$|:$');
final _gain = anyCase(
  r'\bimprov\w*|\blonger\b|\bprolong\w*|\bextend\w*|\bincreas\w*|\bbetter\b|'
  r'\bsuperior\w*|\bbenefit\b|\breduc\w*|\blower\w*|\bhigher\b|\bfewer\b',
);
final _deathOutcome = anyCase(
  r'\b(?:hazard ratio|relative risk|risk|rate) (?:for|of) '
  r'(?:death|dying|mortality)\b|\b(?:deaths?|mortality|died)\b',
);
final _survivalOutcome = anyCase(
  r'\b(?:overall )?survival\b|\balive\b|\blived\b',
);
final _worseForSurvival = anyCase(
  r'\b(?:significantly )?(?:lower\w*|reduc\w*|decreas\w*|shorter|worse|'
  r'poorer|fell|dropped)\b',
);
final _worseForDeath = anyCase(
  r'\b(?:significantly )?(?:higher|greater|increas\w*|more|rose)\b',
);
final _significant = anyCase(r'(?<!non)(?<!non-)\bsignifican(?:t|tly|ce)\b');
final _significantInterval = anyCase(
  r'\b9[5-9](?:\.\d+)?% ?(?:confidence intervals?|credible intervals?|CIs?|CrIs?)'
  r'[\s,:;=(\[]*(?:(?:of|from|was|is) )?(\d+\.\d+) ?(?:to|-|,|and|;) ?'
  r'(\d+\.\d+)',
);

bool _hasSignificantRatioInterval(String clause) {
  final matches = _significantInterval.allMatches(clause).toList();
  if (matches.isEmpty) return false;
  return matches.every((match) {
    final low = double.tryParse(match[1]!);
    final high = double.tryParse(match[2]!);
    return low != null && high != null && low > 0 && low < high && high < 1;
  });
}

bool _hasCrossingRatioInterval(String clause) =>
    _significantInterval.allMatches(clause).any((match) {
      final low = double.tryParse(match[1]!);
      final high = double.tryParse(match[2]!);
      return low != null && high != null && low > 0 && low <= 1 && high >= 1;
    });

bool _namesWorseSurvival(String clause) {
  final hasDeath = _deathOutcome.hasMatch(clause);
  final hasSurvival = _survivalOutcome.hasMatch(clause);
  if (hasSurvival && !hasDeath && _worseForSurvival.hasMatch(clause)) {
    return true;
  }
  if (hasDeath && !hasSurvival && _worseForDeath.hasMatch(clause)) {
    return true;
  }
  return false;
}

/// Whether [source] proves that people lived longer.
///
/// One clause must name overall survival, report a gain, and be statistically
/// significant (by probability value, wording, or a 95 percent or wider
/// confidence interval below 1), with no sign that the result is early,
/// exploratory, limited to a subgroup, or in doubt. A key secondary outcome
/// counts when it meets the same bar.
bool provesLongerSurvival(SourceRecord source) =>
    _provesLongerSurvivalFromSentences(
      clinicalSentences('${source.title}\n${source.text}'),
    );

/// Whether the source body in [context] proves that people lived longer.
bool provesLongerSurvivalWithContext(ParsedDraftContext context) =>
    _provesLongerSurvivalFromSentences(
      context.sourceBodySentences,
      sentenceMentions: context.sourceBodyMentions,
    );

bool _provesLongerSurvivalFromSentences(
  List<String> sentences, {
  List<List<EndpointMention>?>? sentenceMentions,
}) {
  final hasOverallPopulation = sentences.any(_overallPopulation.hasMatch);
  final clauses = <({String text, bool inSubgroup})>[];
  for (final (index, sentence) in sentences.indexed) {
    final prev = index > 0 ? sentences[index - 1] : null;
    final inheritsSubgroup =
        prev != null &&
        _subgroupIntro.hasMatch(prev) &&
        (_backGroupRef.hasMatch(sentence) || _introducesNext.hasMatch(prev));
    final isRestricted =
        hasOverallPopulation &&
        _restrictedGroup.hasMatch(sentence) &&
        !_overallPopulation.hasMatch(sentence);
    final precomputed =
        sentenceMentions != null && index < sentenceMentions.length
        ? sentenceMentions[index]
        : null;
    final mentions = precomputed ?? endpointMentions(sentence);
    final hasOverallSurvival = _hasOverallSurvivalMention(sentence, mentions);
    if (hasOverallSurvival && _notTested.hasMatch(sentence)) {
      return false;
    }
    if (!hasOverallSurvival) continue;
    for (final clause in _clausesWithMentions(sentence, mentions)) {
      if (_hasOverallSurvivalMention(sentence, clause.mentions)) {
        clauses.add((
          text: clause.text,
          inSubgroup: inheritsSubgroup || isRestricted,
        ));
      }
    }
  }
  var lastHistoricalImmature = -1;
  for (final (index, clause) in clauses.indexed) {
    if (!_immature.hasMatch(clause.text)) continue;
    if (!_historicalLook.hasMatch(clause.text)) return false;
    lastHistoricalImmature = index;
  }
  for (final clause in clauses) {
    if (clause.inSubgroup ||
        _historicalLook.hasMatch(clause.text) ||
        _subgroupIntro.hasMatch(clause.text)) {
      continue;
    }
    final ratios = relativeRatiosIn(clause.text);
    final failed =
        _explicitNoGain.hasMatch(clause.text) ||
        (givesProbability(clause.text) && !hasLowProbability(clause.text)) ||
        ratios.any((ratio) => ratio >= 1) ||
        _hasCrossingRatioInterval(clause.text);
    if (failed) return false;
  }
  for (final (index, clause) in clauses.indexed) {
    if (clause.inSubgroup || _weak.hasMatch(clause.text)) continue;
    if (lastHistoricalImmature >= 0 &&
        (index <= lastHistoricalImmature ||
            !_finalAnalysis.hasMatch(clause.text))) {
      continue;
    }
    if (_namesWorseSurvival(clause.text)) continue;
    if (_hasCrossingRatioInterval(clause.text)) continue;
    final ratios = relativeRatiosIn(clause.text);
    if (ratios.any((ratio) => ratio >= 1)) continue;
    final hasGain = _gain.hasMatch(clause.text) || ratios.isNotEmpty;
    final isSignificant = givesProbability(clause.text)
        ? hasLowProbability(clause.text)
        : _significant.hasMatch(clause.text) ||
              (ratios.isNotEmpty && _hasSignificantRatioInterval(clause.text));
    if (hasGain && isSignificant) return true;
  }
  return false;
}

/// Whether [mentions] in [sentence] name overall survival or death.
///
/// The word `survival` alone is not enough, because it could stand for any
/// kind of survival that the article named before.
bool _hasOverallSurvivalMention(
  String sentence,
  List<EndpointMention> mentions,
) => mentions.any(
  (mention) =>
      mention.endpoint == Endpoint.overallSurvival &&
      sentence.substring(mention.start, mention.end).toLowerCase() !=
          'survival',
);

/// Splits a sentence at semicolons, contrasting words, and coordinate `and`
/// clauses that introduce a second endpoint with its own verb or value,
/// outside parentheses, carrying forward sliced [mentions] in sentence
/// coordinates.
List<({String text, List<EndpointMention> mentions})> _clausesWithMentions(
  String sentence,
  List<EndpointMention> mentions,
) {
  final rough = <({int start, int end})>[];
  var start = 0;
  var cursor = 0;
  var depth = 0;
  for (final match in _clauseBreak.allMatches(sentence)) {
    depth += _parenDelta(sentence, cursor, match.start);
    cursor = match.start;
    if (depth > 0) continue;
    rough.add((start: start, end: match.start));
    start = match.start;
  }
  rough.add((start: start, end: sentence.length));
  return [
    for (final span in rough)
      ..._splitEndpointAnd(sentence, span.start, span.end, [
        for (final mention in mentions)
          if (mention.start >= span.start && mention.end <= span.end) mention,
      ]),
  ];
}

List<({String text, List<EndpointMention> mentions})> _splitEndpointAnd(
  String sentence,
  int spanStart,
  int spanEnd,
  List<EndpointMention> mentions,
) {
  final clause = sentence.substring(spanStart, spanEnd);
  if (mentions.length < 2) return [(text: clause, mentions: mentions)];
  final pieces = <({String text, List<EndpointMention> mentions})>[];
  var start = 0;
  var cursor = 0;
  var depth = 0;
  for (final match in _coordinateAnd.allMatches(clause)) {
    depth += _parenDelta(clause, cursor, match.start);
    cursor = match.start;
    if (depth > 0) continue;
    final absStart = spanStart + start;
    final absMatchStart = spanStart + match.start;
    final absMatchEnd = spanStart + match.end;
    final beforeMentions = [
      for (final mention in mentions)
        if (mention.start >= absStart && mention.end <= absMatchStart) mention,
    ];
    final afterMentions = [
      for (final mention in mentions)
        if (mention.start >= absMatchEnd) mention,
    ];
    if (beforeMentions.isEmpty || afterMentions.isEmpty) continue;
    final before = clause.substring(start, match.start);
    final after = clause.substring(match.end);
    final bothHaveVerbs =
        _finiteVerb.hasMatch(before) && _finiteVerb.hasMatch(after);
    final beforeEnds = {for (final mention in beforeMentions) mention.endpoint};
    final afterEnds = {for (final mention in afterMentions) mention.endpoint};
    final afterLastEndpoint = beforeMentions.last.end - absStart;
    final hasValueAfterEndpoint =
        afterLastEndpoint < before.length &&
        _valueAfterEndpoint.hasMatch(before.substring(afterLastEndpoint));
    final distinctWithValues =
        !beforeEnds.any(afterEnds.contains) && hasValueAfterEndpoint;
    if (!bothHaveVerbs && !distinctWithValues) continue;
    pieces.add((text: before, mentions: beforeMentions));
    start = match.end;
  }
  final absStart = spanStart + start;
  final remainingMentions = [
    for (final mention in mentions)
      if (mention.start >= absStart) mention,
  ];
  return [
    ...pieces,
    (text: clause.substring(start), mentions: remainingMentions),
  ];
}

int _parenDelta(String text, int from, int to) {
  var delta = 0;
  for (var i = from; i < to; i++) {
    switch (text.codeUnitAt(i)) {
      case 0x28 || 0x5b: // ( [
        delta++;
      case 0x29 || 0x5d: // ) ]
        delta--;
    }
  }
  return delta;
}

final _valueAfterEndpoint = RegExp(r'[\d)]');
final _clauseBreak = RegExp(r';|, (?:but|though|whereas|while|although)\b');
final _coordinateAnd = RegExp(r',? and\b', caseSensitive: false);
final _finiteVerb = anyCase(
  r'\b(?:was|were|is|are|improved|increased|decreased|fell|rose|remained|'
  r'did|had|showed|favou?red|reached|prolonged|extended|lowered|reduced)\b',
);
