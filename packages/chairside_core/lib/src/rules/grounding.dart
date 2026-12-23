import 'endpoints.dart';
import 'findings.dart';
import 'limits.dart';
import 'numbers.dart';
import 'quantities.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// Checks how the story words its results against the source: hazard ratio
/// arithmetic, absolute numbers, comparators, direction, and survival claims.
List<Finding> checkGrounding(StoryDraft draft, SourceRecord source) => [
  ..._checkRatioFraming(draft, source),
  ..._checkAbsoluteMeasures(draft, source),
  ..._checkComparators(draft, source),
  ..._checkDirection(draft, source),
  ..._checkSurvivalClaims(draft, source),
];

Iterable<({String field, String sentence})> _sentences(StoryDraft draft) sync* {
  for (final MapEntry(key: field, value: text) in draft.claimFields.entries) {
    for (final sentence in clinicalSentences(text)) {
      yield (field: field, sentence: sentence);
    }
  }
}

RegExp _anyCase(String pattern) => RegExp(pattern, caseSensitive: false);

// ---------------------------------------------------------------------------
// Hazard ratio arithmetic

final _riskWord = _anyCase(
  r'\b(?:hazard ratio|relative risk|risks?|hazards?|odds)\b',
);
final _shareOfPeople = _anyCase(
  r'^ (?:of )?(?:the |all |those )?(?:people|patients|adults|women|men|'
  r'participants|children|survivors|them|those)\b',
);
final _lowered = _anyCase(
  r'\b(?:lower(?:ed|s|ing)?|reduc\w*|cut(?:s|ting)?|decreas\w*|drop\w*|less|'
  r'fewer|smaller|fell)\b',
);
final _raised = _anyCase(
  r'\b(?:rais(?:ed|es|ing)|higher|increas\w*|greater|more|rose)\b',
);

Iterable<Finding> _checkRatioFraming(
  StoryDraft draft,
  SourceRecord source,
) sync* {
  final numbers = SourceNumbers.of(source);
  for (final (:field, :sentence) in _sentences(draft)) {
    for (final quantity in parseQuantities(sentence)) {
      if (numbers.contains(quantity, sentence)) continue;
      final ratio = numbers.ratioBehind(quantity);
      if (ratio == null) continue;
      final isShare = _shareOfPeople.hasMatch(
        textAfter(sentence, quantity.end),
      );
      final direction = ratio < 1 ? _lowered : _raised;
      if (!isShare &&
          _riskWord.hasMatch(sentence) &&
          direction.hasMatch(sentence)) {
        continue;
      }
      yield Finding(
        RuleId.hrComplementFraming,
        'This percentage comes from a hazard ratio of $ratio. It is a change '
        'in relative risk, not a share of people. Give the plain group '
        'numbers, or say that it is a relative risk.',
        field: field,
        excerpt: quantity.text,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// Absolute numbers beside relative ones

final _relativeWords = RegExp(
  r'\b(?:[Hh]azard ratio|[Rr]elative risk|[Rr]isk ratio|[Oo]dds ratio|HR)\b|'
  r'\b(?:in|by) half\b|\b[Hh]alv(?:ed|es|ing)\b|'
  r'\b(?:[Tt]wice|[Dd]ouble|[Tt]riple) (?:as|the)\b|'
  r'\b(?:[Dd]oubled|[Tt]ripled)\b|'
  r'\d(?: times (?:as|more|less|higher|lower|the)|-fold)\b',
);
final _relativeAfter = _anyCase(
  r'^ (?:lower|higher|fewer|less|more|greater|better|longer|shorter|'
  r'reductions?|increases?|decreases?|improvements?|drops?|relative)\b',
);
final _riskBefore = _anyCase(
  r'\b(?:risks?|chances?|odds|likelihood|rates?|deaths?)\b[^.;]*\bby '
  r'(?:about |nearly |almost |roughly |up to |more than )?$',
);

bool _isRelative(Quantity quantity, String sentence) =>
    quantity.unit == QuantityUnit.percent &&
    (_relativeAfter.hasMatch(textAfter(sentence, quantity.end)) ||
        _riskBefore.hasMatch(textBefore(sentence, quantity.start)));

/// Whether [text] describes a result only in relative terms somewhere.
bool usesRelativeFraming(String text) => clinicalSentences(text).any(
  (sentence) =>
      _relativeWords.hasMatch(sentence) ||
      parseQuantities(sentence)
          .any((quantity) => _isRelative(quantity, sentence)),
);

/// Whether [text] gives a plain group rate, a difference between groups, or a
/// length of time for an outcome.
bool givesAbsoluteMeasure(String text, SourceNumbers numbers) {
  for (final sentence in clinicalSentences(text)) {
    for (final (:quantity, :endpoints) in attributeEndpoints(sentence)) {
      final isAbsolute = switch (quantity.unit) {
        QuantityUnit.percentagePoint || QuantityUnit.pair => true,
        QuantityUnit.percent =>
          !_isRelative(quantity, sentence) &&
              numbers.contains(quantity, sentence),
        final unit when QuantityUnit.time.contains(unit) =>
          endpoints.any((endpoint) => endpoint.isTimeToEvent) &&
              !isTimeOrTreatmentMarker(quantity, sentence),
        _ => false,
      };
      if (isAbsolute) return true;
    }
  }
  return false;
}

Iterable<Finding> _checkAbsoluteMeasures(
  StoryDraft draft,
  SourceRecord source,
) sync* {
  final numbers = SourceNumbers.of(source);
  final takeaways = [for (final item in draft.keyTakeaways) item.text];
  final layerOne = [draft.headline, draft.whyItMatters, ...takeaways];
  final everything = [...layerOne, draft.howItWorks, draft.whatsMissing];

  final scopes = {
    'headline': (draft.headline, layerOne),
    'why_it_matters': (draft.whyItMatters, [draft.whyItMatters]),
    for (final (index, text) in takeaways.indexed)
      'key_takeaways[$index].text': (text, layerOne),
    'how_it_works': (draft.howItWorks, everything),
    'whats_missing': (draft.whatsMissing, everything),
  };
  for (final MapEntry(key: field, value: (text, scope)) in scopes.entries) {
    if (!usesRelativeFraming(text)) continue;
    if (scope.any((other) => givesAbsoluteMeasure(other, numbers))) continue;
    yield Finding(
      RuleId.absoluteMeasureMissing,
      field == 'why_it_matters'
          ? 'Give the plain group numbers in this same field, or remove the '
                'relative number.'
          : 'Give the plain group numbers near this relative number, or remove '
                'it.',
      field: field,
    );
  }
}

// ---------------------------------------------------------------------------
// Comparators

final _comparison = _anyCase(
  r'\b(?:versus|vs\.?|compared (?:with|to)|instead of|rather than|'
  r'than(?: with| for| on| in)?)\b ([^.;:()]*)',
);
final _phraseEnd = _anyCase(
  r',|\b(?:and|but|while|when|after|before|because|was|were|is|are|did|does|'
  r'had|has|during|at)\b',
);
final _notAComparator = _anyCase(
  r'^(?:expected|before|usual|ever|half|\d|one|two|three|a (?:year|month|week|'
  r'day)|that\b|it\b|they\b|we\b|other people)',
);
final _word = RegExp('[A-Za-z][A-Za-z-]+');

/// Words that describe any group or treatment without naming one.
final _plainWords =
    '''
a about added adding adults all alone an another any approach arm arms as both
by combination combined compared currently day days did drug drugs each either
every fewer for from gave getting given got group groups had having in its just
less level levels medicine medicines men mg month months more most no not now of
on one only option other others participants patients people percent person plan
plus rate rates received receiving same some taking the their them therapy this
those to today took treated treatment treatments use used using week weeks who
with without women year years
'''
        .trim()
        .split(RegExp(r'\s+'))
        .toSet();

/// Plain words and clinical words for the same comparator.
const _synonyms = [
  {'placebo', 'dummy', 'sham', 'inactive', 'sugar'},
  {
    'standard',
    'usual',
    'routine',
    'conventional',
    'regular',
    'control',
    'controls',
    'standard-of-care',
  },
  {'care', 'treatment', 'therapy', 'control', 'controls'},
  {
    'pill',
    'pills',
    'tablet',
    'tablets',
    'capsule',
    'capsules',
    'placebo',
    'oral',
    'daily',
  },
  {'chemo', 'chemotherapy'},
  {'radiation', 'radiotherapy', 'irradiation'},
  {'surgery', 'surgical', 'operation', 'resection'},
  {'exercise', 'exercising', 'activity', 'training'},
  {
    'education',
    'educational',
    'information',
    'materials',
    'booklet',
    'pamphlet',
    'health-education',
  },
  {'waiting', 'watchful', 'observation', 'surveillance', 'monitoring'},
  {'shot', 'shots', 'injection', 'injections', 'subcutaneous'},
  {'infusion', 'infusions', 'intravenous'},
  {'hormone', 'hormonal', 'endocrine'},
  {'counseling', 'counselling'},
];

Iterable<Finding> _checkComparators(
  StoryDraft draft,
  SourceRecord source,
) sync* {
  final sourceWords = {
    for (final match in _word.allMatches(source.groundingText.toLowerCase()))
      match[0]!,
  };
  for (final (:field, :sentence) in _sentences(draft)) {
    final comparisons = _comparison.allMatches(sentence).toList();
    if (comparisons.isEmpty) continue;
    final missing = <String>{
      for (final match in comparisons)
        ..._comparatorWords(match[1]!)
            .where((word) => !_isKnown(word, sourceWords)),
      // Medicines named anywhere in a comparison must be the ones studied.
      for (final match in _word.allMatches(sentence))
        if (isMedicineName(match[0]!) &&
            !_isKnown(match[0]!.toLowerCase(), sourceWords))
          match[0]!.toLowerCase(),
    };
    for (final word in missing) {
      yield Finding(
        RuleId.comparatorNotInSource,
        'The source does not make this comparison. Name the groups that the '
        'source compared, in its own words.',
        field: field,
        excerpt: word,
      );
    }
  }
}

Iterable<String> _comparatorWords(String phrase) {
  final trimmed = phrase.trim();
  if (_notAComparator.hasMatch(trimmed) && !trimmed.contains('%')) {
    return const [];
  }
  final end = _phraseEnd.firstMatch(trimmed)?.start ?? trimmed.length;
  return [
    for (final match
        in _word.allMatches(trimmed.substring(0, end).toLowerCase()).take(8))
      if (match[0]!.length > 2 && !_plainWords.contains(match[0])) match[0]!,
  ];
}

bool _isKnown(String word, Set<String> sourceWords) {
  if (sourceWords.contains(word) ||
      sourceWords.any((other) => _sameStem(word, other))) {
    return true;
  }
  return _synonyms.any(
    (group) => group.contains(word) && group.any(sourceWords.contains),
  );
}

/// Whether two words differ only in their ending, as in `exercise` and
/// `exercising`.
bool _sameStem(String a, String b) {
  final shorter = a.length < b.length ? a : b;
  final longer = a.length < b.length ? b : a;
  if (shorter.length < 4 || longer.length - shorter.length > 3) return false;
  final stem = shorter.length > 5 && RegExp(r'[ey]$').hasMatch(shorter)
      ? shorter.substring(0, shorter.length - 1)
      : shorter;
  return longer.startsWith(stem);
}

// ---------------------------------------------------------------------------
// Direction

enum _Direction {
  better('better'),
  worse('worse'),
  similar('about the same');

  const _Direction(this.words);

  final String words;
}

final _claimsSimilar = _anyCase(
  r'\b(?:not|no|never) (?:any )?(?:worse|less effective|inferior)(?: than| to)?\b|'
  r'\bnon-?inferior(?:ity)?\b|'
  r'\b(?:work\w*|did|do|does|perform\w*|just|about|help\w*) (?:just |about )?'
  r'as well as\b|\bas (?:effective|good|safe) as\b|\bno better than\b|'
  r'\bequivalent to\b|\babout the same as\b',
);
final _claimsBetter = _anyCase(
  r'\bsuperior to\b|\bbetter than\b|\boutperform\w*\b|\bmore effective\b|'
  r'\bbeats? (?=(?:the |an? )?(?:standard|usual|routine|current|older|chemo|'
  r'placebo|dummy))',
);
final _claimsWorse = _anyCase(
  r'\b(?:worse|less effective) than\b|\binferior to\b',
);

final _saysSimilar = _anyCase(
  r'\bnon-?inferior(?:ity)?\b|\bnot inferior\b|\bsimilar\b|\bcomparable\b|'
  r'\bequivalent\b|\bno (?:\w+ ){0,3}?differences?\b|\bdid not differ\b|'
  r'\bnot (?:statistically )?significant(?:ly)?\b|\bnot superior\b|'
  r'\bno (?:\w+ )?benefit\b|\bdid not (?:\w+ )?improve\b',
);
final _saysNoninferior = _anyCase(
  r'\bnon-?inferior(?:ity)?\b|\bnot inferior\b',
);
final _saysSuperior = _anyCase(
  r'(?<!\bnot )(?<!\bnor )\bsuperior(?:ity)?\b(?! was not)',
);
final _saysImproved = _anyCase(
  r'\bimprov\w*|\bbetter\b|\blonger\b|\bprolong\w*|\bhigher\b|\bgreater\b|'
  r'\breduc\w*|\blower\w*|\bfewer\b|\bmore effective\b|\boutperform\w*',
);

/// Words that show a result was compared with another group.
final _compares = _anyCase(
  r'\b(?:than|versus|vs|compared|control|placebo)\b|'
  r'(?<!non)(?<!non-)\bsignificantly\b',
);
final _saysWorse = _anyCase(
  r'(?<!non)(?<!non-)(?<!not )\binferior\b|\bworse(?:ned)?\b|\bpoorer\b|'
  r'\bless effective\b|\bshorter\b|\bsignificantly lower\b',
);
final _negatedImprovement = _anyCase(
  r'\b(?:not|no|without|neither|failed to)\b(?: \w+){0,4}? (?:improv\w*|'
  r'better|longer|prolong\w*|higher|greater|reduc\w*|lower\w*|fewer|superior|'
  r'significant\w*|differ\w*|benefit)\b',
);

/// A trial that gave everyone the same treatment.
final _singleArm = _anyCase(
  r'\bsingle-(?:arm|group)\b|\bnon-?randomi[sz]ed\b|'
  r'\b(?:no|without a) (?:control|comparison) group\b',
);
final _randomized = _anyCase(r'(?<!non)(?<!non-)\brandomi[sz](?:ed|ation)\b');

Set<_Direction> _sourceDirections(SourceRecord source) {
  final text = [source.title, source.text].join('\n');
  if (_singleArm.hasMatch(text) && !_randomized.hasMatch(text)) return {};
  final directions = <_Direction>{};
  var isNoninferiority = false;
  var isSuperior = false;
  for (final sentence in clinicalSentences(text)) {
    if (_saysSimilar.hasMatch(sentence)) directions.add(_Direction.similar);
    isNoninferiority |= _saysNoninferior.hasMatch(sentence);
    if (_saysWorse.hasMatch(sentence)) directions.add(_Direction.worse);
    if (_negatedImprovement.hasMatch(sentence)) continue;
    isSuperior |= _saysSuperior.hasMatch(sentence);
    final isBetter =
        _saysImproved.hasMatch(sentence) && _compares.hasMatch(sentence);
    if (isBetter || _isSignificantGain(sentence)) {
      directions.add(_Direction.better);
    }
  }
  // A trial that set out to show "not worse" proves "better" only when it
  // says so.
  if (isNoninferiority && !isSuperior) directions.remove(_Direction.better);
  if (isSuperior) directions.add(_Direction.better);
  return directions;
}

Iterable<Finding> _checkDirection(StoryDraft draft, SourceRecord source) sync* {
  final directions = _sourceDirections(source);
  for (final (:field, :sentence) in _sentences(draft)) {
    final similar = _claimsSimilar.firstMatch(sentence);
    final claim = similar != null
        ? (_Direction.similar, similar[0]!)
        : switch ((
            _claimsBetter.firstMatch(sentence),
            _claimsWorse.firstMatch(sentence),
          )) {
            (final better?, _) when !_isDoubted(sentence, better.start) => (
              _Direction.better,
              better[0]!,
            ),
            (_, final worse?) when !_isDoubted(sentence, worse.start) => (
              _Direction.worse,
              worse[0]!,
            ),
            _ => null,
          };
    if (claim == null) continue;
    final (direction, excerpt) = claim;
    if (directions.contains(direction)) continue;
    if (_comparesWithExpectation.hasMatch(sentence)) continue;
    yield Finding(
      RuleId.superiorityDirection,
      'The source does not say that one treatment was ${direction.words}. Use '
      'the direction that the source reports.',
      field: field,
      excerpt: excerpt,
    );
  }
}

final _comparesWithExpectation = _anyCase(
  r'\b(?:better|worse) than (?:expected|before|usual|ever)\b',
);

/// Whether the words before [position] say that the claim is unknown or did
/// not happen.
///
/// Doubt about the whole sentence, such as `it is not clear whether`, reaches
/// across a list. A plain `not` reaches only to the end of its own clause.
bool _isDoubted(String sentence, int position) {
  final before = sentence
      .substring(0, position)
      .replaceAll(_descriptiveClause, '');
  final contrast = _contrast.allMatches(before).lastOrNull?.end ?? 0;
  if (_openQuestion.hasMatch(before.substring(contrast))) return true;
  final clause = _newClause.allMatches(before).lastOrNull?.end ?? 0;
  return _negation.hasMatch(before.substring(clause));
}

/// Words that describe a group and not a result, as in `who did not take it`.
final _descriptiveClause = _anyCase(
  r"\b(?:who|that) (?:did|do|were|are|had|have|was)(?: not|n't)[^,;]*",
);
final _contrast = _anyCase(r'[;:]|\b(?:but|although|though|while|yet it)\b');
final _newClause = _anyCase(
  r'[;:]|\b(?:but|although|though|while|because|so)\b|, and\b|'
  r'\band (?:people|patients|women|men|adults|they|it|those|the|some|many)\b',
);
final _openQuestion = _anyCase(
  r'\b(?:whether|if|unknown|unclear|uncertain|too (?:early|soon)|'
  r'not (?:yet )?(?:known|clear|certain|proven|shown|sure)|'
  r'(?:no|little|not enough) (?:\w+ )?(?:evidence|proof|signs?|data|'
  r'information))\b',
);
final _negation = _anyCase(
  r"\b(?:not|never|cannot|neither|nor|\w+n't)\b(?:,? [\w'-]+){0,9},? ?$|"
  r'\b(?:no|without)(?: [\w-]+){0,2} $',
);

// ---------------------------------------------------------------------------
// Survival claims

final _survivalClaim = RegExp(
  r'\b(?:[Ll]iv(?:e|es|ed|ing)|[Ss]urviv(?:e|es|ed|ing)) (?:\w+ ){0,3}?longer\b'
  r'(?! without\b)|'
  r'\b[Ll]onger (?:overall )?survival\b|\b[Ll]onger (?:life|lives)\b|'
  r'\b(?:[Mm]onths|[Yy]ears|[Tt]ime) (?:to|of) (?:\w+ )?(?:life|lives)\b|'
  r'\b[Mm]ore (?:people |patients |women |men |adults |of them )?'
  r'(?:were |are )?(?:likely to be )?(?:still )?alive\b|'
  r'\b[Ii]mprov\w* (?:in )?(?:their |the )?(?:overall )?survival\b|'
  r'\b(?:[Ee]xtend|[Pp]rolong|[Ll]engthen|[Bb]oost|[Ii]ncreas)\w* '
  r'(?:in )?(?:their |the |overall )*(?:survival|life|lives|lifespan)\b|'
  r'\b[Bb]etter (?:overall )?survival\b|'
  r'\b(?:[Oo]verall )?[Ss]urvival (?:benefit|advantage|gain|improvement)\b|'
  r'\b[Ff]ewer (?:people |patients |women |men |adults |of them )?(?:died|'
  r'deaths)\b|'
  r'\b(?:[Ll]ower|[Rr]educ|[Cc]ut|[Dd]ecreas|[Ss]maller|[Ll]ess)\w* '
  r'(?:the |their |a )?(?:risk|chance|odds|rate) of (?:death|dying)\b|'
  r'\b[Ss]av(?:e|es|ed|ing) (?:\w+ )?lives\b|'
  r'\b(?:[Oo]verall survival|OS) (?:was|were|is) (?:\w+ )?(?:longer|better|'
  r'improved|higher|extended|prolonged)\b',
);

Iterable<Finding> _checkSurvivalClaims(
  StoryDraft draft,
  SourceRecord source,
) sync* {
  bool? isSupported;
  for (final (:field, :sentence) in _sentences(draft)) {
    for (final claim in _survivalClaim.allMatches(sentence)) {
      if (_isDoubted(sentence, claim.start)) continue;
      if (isSupported ??= provesLongerSurvival(source)) return;
      yield Finding(
        RuleId.survivalClaimUnsupported,
        'Say that people lived longer only when the source reports a mature, '
        'statistically significant gain in overall survival. Otherwise say '
        'that it is not yet known.',
        field: field,
        excerpt: claim[0],
      );
      break;
    }
  }
}

final _weakSurvival = _anyCase(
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
final _probability = RegExp(
  r'(?<![A-Za-z])[Pp](?:[- ]?values?)?(?: (?:of|was|is))?[ ,:]*'
  '(?:[<=:\u2264 ]| )*(\\d*\\.\\d+)',
);

bool _hasLowProbability(String text) => _probability
    .allMatches(text)
    .any((match) => double.parse(match[1]!) < 0.05);

bool _isSignificantGain(String text) =>
    _hasLowProbability(text) && relativeRatiosIn(text).any((r) => r < 1);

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
        if (endpointMentions(clause)
            .any((mention) => mention.endpoint == Endpoint.overallSurvival))
          clause,
  ];
  if (clauses.any(_immature.hasMatch)) return false;
  return clauses.any((clause) {
    if (_weakSurvival.hasMatch(clause)) return false;
    final ratios = relativeRatiosIn(clause);
    if (ratios.any((ratio) => ratio >= 1)) return false;
    final hasGain = _gain.hasMatch(clause) || ratios.isNotEmpty;
    final probabilities = _probability.allMatches(clause);
    final isSignificant = probabilities.isEmpty
        ? _significant.hasMatch(clause)
        : _hasLowProbability(clause);
    return hasGain && isSignificant;
  });
}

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
