import 'doubt.dart';
import 'endpoints.dart';
import 'findings.dart';
import 'limits.dart';
import 'numbers.dart';
import 'parsed_context.dart';
import 'quantities.dart';
import 'source_record.dart';
import 'story_draft.dart';
import 'survival.dart';
import 'trial_design.dart';

/// Checks how the story words its results against the source: hazard ratio
/// arithmetic, absolute numbers, comparators, direction, and survival claims.
List<Finding> checkGrounding(StoryDraft draft, SourceRecord source) => [
  ..._checkRatioFraming(draft, source),
  ..._checkAbsoluteMeasures(draft, source),
  ..._checkComparators(draft, source),
  ..._checkDirection(draft, source),
  ...checkSurvivalClaims(draft, source),
];

/// Checks grounding rules using pre-parsed call-scoped [context].
List<Finding> checkGroundingWithContext(
  StoryDraft draft,
  SourceRecord source,
  ParsedDraftContext context,
) => [
  ..._checkRatioFramingWithContext(context),
  ..._checkAbsoluteMeasuresWithContext(draft, context),
  ..._checkComparatorsWithContext(source, context),
  ..._checkDirectionWithContext(source, context),
  ...checkSurvivalClaimsWithContext(source, context),
];

Iterable<({String field, String sentence})> _sentences(StoryDraft draft) sync* {
  for (final MapEntry(key: field, value: text) in draft.claimFields.entries) {
    for (final sentence in clinicalSentences(text)) {
      yield (field: field, sentence: sentence);
    }
  }
}

Iterable<({String field, String sentence})> _contextSentences(
  ParsedDraftContext context,
) sync* {
  for (final MapEntry(key: field, value: sentences)
      in context.claimSentences.entries) {
    for (final parsed in sentences) {
      yield (field: field, sentence: parsed.text);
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
  r'^ (?:of )?(?:the |all |those )?(?:[\w-]+ ){0,3}?'
  r'(?:people|patients|adults|women|men|participants|children|survivors|'
  r'them|those)\b',
);
final _forShareBefore = _anyCase(
  r'\b(?:for|in|among) (?:about |nearly |almost |roughly )?$',
);
final _levelBefore = _anyCase(
  r'\b(?:risks?|chances?|odds|likelihood|rates?)\b[^.;]{0,60}'
  r'\b(?:fell|dropped|went|down|reduced|lowered|cut) (?:to|down to) '
  r'(?:about |nearly |almost |roughly )?$',
);
final _levelAfter = _anyCase(
  r'^ of (?:what|that (?:rate|risk)|the (?:placebo|control|usual|standard) '
  r'(?:rate|risk))\b',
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
    yield* _ratioFramingFindings(
      field,
      sentence,
      parseQuantities(sentence),
      numbers,
    );
  }
}

Iterable<Finding> _checkRatioFramingWithContext(
  ParsedDraftContext context,
) sync* {
  final numbers = context.sourceNumbers;
  for (final MapEntry(key: field, value: sentences)
      in context.claimSentences.entries) {
    for (final parsed in sentences) {
      yield* _ratioFramingFindings(
        field,
        parsed.text,
        parsed.quantities,
        numbers,
      );
    }
  }
}

Iterable<Finding> _ratioFramingFindings(
  String field,
  String sentence,
  List<Quantity> quantities,
  SourceNumbers numbers,
) sync* {
  for (final quantity in quantities) {
    if (sourceNumbersContains(numbers, quantity, sentence, quantities)) {
      continue;
    }
    final ratio = numbers.ratioBehind(quantity);
    if (ratio == null) continue;
    final before = textBefore(sentence, quantity.start);
    final after = textAfter(sentence, quantity.end);
    final isShare =
        _shareOfPeople.hasMatch(after) &&
        (!after.startsWith(' of ') ? _forShareBefore.hasMatch(before) : true);
    final isLevel =
        _levelBefore.hasMatch(before) ||
        (_riskWord.hasMatch(before) && _levelAfter.hasMatch(after));
    final direction = ratio < 1 ? _lowered : _raised;
    if (isLevel) {
      yield Finding(
        RuleId.hrComplementFraming,
        'This percentage comes from a hazard ratio of $ratio. It is how '
        'much the relative risk changed by, not the level it fell to. Give '
        'the plain group numbers, or say it lowered relative risk by that '
        'percentage.',
        field: field,
        excerpt: quantity.text,
      );
      continue;
    }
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
  r'\b(?:risks?|chances?|odds|likelihood|rates?|deaths?)\b[^.;]*'
  r'\b(?:by|to|(?:dropped|fell|rose|decreased|increased|declined|cut|lowered|'
  r'reduced|raised)(?: by| to)?) '
  r'(?:about |nearly |almost |roughly |up to |more than )?$',
);

bool _isRelative(Quantity quantity, String sentence) {
  if (quantity.unit != QuantityUnit.percent) return false;
  final before = textBefore(sentence, quantity.start);
  final after = textAfter(sentence, quantity.end);
  return _relativeAfter.hasMatch(after) ||
      _riskBefore.hasMatch(before) ||
      _levelBefore.hasMatch(before) ||
      (_riskWord.hasMatch(before) && _levelAfter.hasMatch(after));
}

bool _sentenceUsesRelativeFraming(String sentence, List<Quantity> quantities) =>
    _relativeWords.hasMatch(sentence) ||
    quantities.any((quantity) => _isRelative(quantity, sentence));

/// Whether [text] describes a result only in relative terms somewhere.
bool usesRelativeFraming(String text) => clinicalSentences(text).any(
  (sentence) =>
      _sentenceUsesRelativeFraming(sentence, parseQuantities(sentence)),
);

Map<String, Set<Endpoint>> _sourceOutcomes(SourceRecord source) {
  final outcomes = <String, Set<Endpoint>>{};
  for (final sentence in clinicalSentences(source.groundingText)) {
    for (final (:quantity, :endpoints) in attributeEndpoints(sentence)) {
      outcomes.putIfAbsent(quantity.key, () => {}).addAll(endpoints);
      if (quantity.isInherited) {
        outcomes.putIfAbsent('${quantity.value}|', () => {}).addAll(endpoints);
      }
    }
  }
  return outcomes;
}

/// Whether [text] gives a plain group rate, a difference between groups, or a
/// length of time for an outcome.
///
/// When [wanted] is non-empty, the absolute measure must match one of those
/// outcomes (falling back to [sourceOutcomes] when the sentence leaves the
/// outcome implicit).
bool givesAbsoluteMeasure(
  String text,
  SourceNumbers numbers, {
  Set<Endpoint> wanted = const {},
  Map<String, Set<Endpoint>> sourceOutcomes = const {},
}) {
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
      if (!isAbsolute) continue;
      if (endpoints.length == 1 &&
          endpoints.contains(Endpoint.safety) &&
          !wanted.contains(Endpoint.safety)) {
        continue;
      }
      if (wanted.isNotEmpty) {
        final resolved = endpoints.isNotEmpty
            ? endpoints
            : (sourceOutcomes[quantity.key] ?? const <Endpoint>{});
        if (!resolved.any(wanted.contains)) continue;
      }
      return true;
    }
  }
  return false;
}

bool _givesAbsoluteMeasureInParsed(
  List<ParsedSentence> sentences,
  SourceNumbers numbers, {
  Set<Endpoint> wanted = const {},
  Map<String, Set<Endpoint>> sourceOutcomes = const {},
}) {
  for (final parsed in sentences) {
    final sentence = parsed.text;
    for (final (:quantity, :endpoints) in parsed.attributedEndpoints) {
      final isAbsolute = switch (quantity.unit) {
        QuantityUnit.percentagePoint || QuantityUnit.pair => true,
        QuantityUnit.percent =>
          !_isRelative(quantity, sentence) &&
              sourceNumbersContains(
                numbers,
                quantity,
                sentence,
                parsed.quantities,
              ),
        final unit when QuantityUnit.time.contains(unit) =>
          endpoints.any((endpoint) => endpoint.isTimeToEvent) &&
              !isTimeOrTreatmentMarker(quantity, sentence),
        _ => false,
      };
      if (!isAbsolute) continue;
      if (endpoints.length == 1 &&
          endpoints.contains(Endpoint.safety) &&
          !wanted.contains(Endpoint.safety)) {
        continue;
      }
      if (wanted.isNotEmpty) {
        final resolved = endpoints.isNotEmpty
            ? endpoints
            : (sourceOutcomes[quantity.key] ?? const <Endpoint>{});
        if (!resolved.any(wanted.contains)) continue;
      }
      return true;
    }
  }
  return false;
}

Iterable<Finding> _checkAbsoluteMeasuresWithContext(
  StoryDraft draft,
  ParsedDraftContext context,
) sync* {
  final numbers = context.sourceNumbers;
  final takeawayFields = [
    for (var index = 0; index < draft.keyTakeaways.length; index++)
      'key_takeaways[$index].text',
  ];
  final layerOne = ['headline', 'why_it_matters', ...takeawayFields];
  final everything = [...layerOne, 'how_it_works', 'whats_missing'];

  final scopes = {
    'headline': layerOne,
    'why_it_matters': const ['why_it_matters'],
    for (final field in takeawayFields) field: layerOne,
    'how_it_works': everything,
    'whats_missing': everything,
  };
  for (final MapEntry(key: field, value: scope) in scopes.entries) {
    final sentences = context.claimSentences[field]!;
    if (!sentences.any(
      (parsed) => _sentenceUsesRelativeFraming(parsed.text, parsed.quantities),
    )) {
      continue;
    }
    final wanted = <Endpoint>{};
    for (final parsed in sentences) {
      if (!_sentenceUsesRelativeFraming(parsed.text, parsed.quantities)) {
        continue;
      }
      final endpoints = [
        for (final mention in endpointMentions(parsed.text)) mention.endpoint,
      ];
      final nonSafety = endpoints.where((it) => it != Endpoint.safety);
      wanted.addAll(nonSafety.isNotEmpty ? nonSafety : endpoints);
    }
    final resolvedOutcomes = wanted.isEmpty
        ? const <String, Set<Endpoint>>{}
        : context.sourceOutcomes;
    if (scope.any(
      (otherField) => _givesAbsoluteMeasureInParsed(
        context.claimSentences[otherField]!,
        numbers,
        wanted: wanted,
        sourceOutcomes: resolvedOutcomes,
      ),
    )) {
      continue;
    }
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

Iterable<Finding> _checkAbsoluteMeasures(
  StoryDraft draft,
  SourceRecord source,
) sync* {
  final numbers = SourceNumbers.of(source);
  Map<String, Set<Endpoint>>? outcomes;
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
    final wanted = <Endpoint>{};
    for (final sentence in clinicalSentences(text)) {
      if (!usesRelativeFraming(sentence)) continue;
      final endpoints = [
        for (final mention in endpointMentions(sentence)) mention.endpoint,
      ];
      final nonSafety = endpoints.where((it) => it != Endpoint.safety);
      wanted.addAll(nonSafety.isNotEmpty ? nonSafety : endpoints);
    }
    final resolvedOutcomes = wanted.isEmpty
        ? const <String, Set<Endpoint>>{}
        : (outcomes ??= _sourceOutcomes(source));
    if (scope.any(
      (other) => givesAbsoluteMeasure(
        other,
        numbers,
        wanted: wanted,
        sourceOutcomes: resolvedOutcomes,
      ),
    )) {
      continue;
    }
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
  r'\b(?:versus|vs\.?|compared (?:with|to)|instead of|rather than|ahead of|'
  r'(?:compared|tested|measured|weighed|pitted|matched|judged|winner|won|'
  r'held up|stood up) against|'
  r'(?:won|winner|advantage|edge) over|'
  r'than(?: with| for| on| in)?)\b ([^.;:()]*)',
);
final _phraseEnd = _anyCase(
  r',|\b(?:and|but|while|when|after|before|because|was|were|is|are|did|does|'
  r'had|has|during|at)\b',
);
final _notAComparator = _anyCase(
  r'^(?:expected|before|'
  r'usual\b(?! (?:care|pill|pills|tablet|tablets|treatment|therapy|drug|'
  r'medicine|chemo))|'
  r'ever|half|\d|one|two|three|a (?:year|month|week|'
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

final _claimsRandomized = _anyCase(
  r'\b(?:(?:assigned|split|divided|allocated|chosen|picked|put|placed) '
  r'(?:by chance|at random|randomly)|'
  r'chance decided|decided by chance|'
  r'randomi[sz]ed (?:trial|study)|random assignment)\b',
);
final _claimsPlaceboOrGroups = _anyCase(
  r'\b(?:placebo|dummy pill|two groups|both groups|comparison group|'
  r'control group)\b',
);
final _outcomeControl = _anyCase(
  r'\b(?:disease|tumou?r|local|symptom|pain|glycemic|birth|infection|quality|'
  r'locoregional)[ -]control\b',
);
final _standardCareRef = _anyCase(
  r'\b(?:standard (?:treatment|care|therapy)|usual (?:treatment|care|therapy)|'
  r'control (?:group|arm))\b',
);

Iterable<Finding> _checkComparators(StoryDraft draft, SourceRecord source) =>
    _checkComparatorsIn(_sentences(draft), source);

Iterable<Finding> _checkComparatorsWithContext(
  SourceRecord source,
  ParsedDraftContext context,
) => _checkComparatorsIn(_contextSentences(context), source);

Iterable<Finding> _checkComparatorsIn(
  Iterable<({String field, String sentence})> sentences,
  SourceRecord source,
) sync* {
  final sourceWords = {
    for (final match in _word.allMatches(
      source.groundingText.toLowerCase().replaceAll(_outcomeControl, ''),
    ))
      match[0]!,
  };
  final randomized = isRandomizedStudy(source);
  final isSingleArm =
      _singleArm.hasMatch('${source.title}\n${source.text}') && !randomized;
  for (final (:field, :sentence) in sentences) {
    if (!randomized) {
      for (final match in _claimsRandomized.allMatches(sentence)) {
        if (isDoubted(sentence, match.start)) continue;
        yield Finding(
          RuleId.comparatorNotInSource,
          'The source does not report a randomized trial. Describe the study '
          'design as the source states it.',
          field: field,
          excerpt: match[0]!,
        );
      }
    }
    if (isSingleArm) {
      for (final match in _claimsPlaceboOrGroups.allMatches(sentence)) {
        if (isDoubted(sentence, match.start)) continue;
        yield Finding(
          RuleId.comparatorNotInSource,
          'The source is a single-arm study with no control group or placebo.',
          field: field,
          excerpt: match[0]!,
        );
      }
    }
    final comparisons = _comparison.allMatches(sentence).toList();
    if (comparisons.isEmpty) continue;
    final missing = <String>{
      for (final match in comparisons)
        if (!_isTimeAhead(match, sentence)) ...[
          if (isSingleArm && _standardCareRef.hasMatch(match[1]!))
            _standardCareRef.firstMatch(match[1]!)![0]!.toLowerCase(),
          ..._comparatorWords(match[1]!)
              .where((word) => !_isKnown(word, sourceWords)),
        ],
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

final _timeBeforeAhead = _anyCase(
  r'\b(?:minutes?|hours?|days?|weeks?|months?|years?) $',
);

bool _isTimeAhead(RegExpMatch match, String sentence) =>
    match[0]!.toLowerCase().startsWith('ahead of') &&
    _timeBeforeAhead.hasMatch(textBefore(sentence, match.start));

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

final _trailingEY = RegExp(r'[ey]$');

/// Whether two words differ only in their ending, as in `exercise` and
/// `exercising`.
bool _sameStem(String a, String b) {
  final shorter = a.length < b.length ? a : b;
  final longer = a.length < b.length ? b : a;
  if (shorter.length < 4 || longer.length - shorter.length > 3) return false;
  final stem = shorter.length > 5 && _trailingEY.hasMatch(shorter)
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
  r'\b(?:more|higher|greater|longer) than with (?:the |an? )?'
  r'(?:standard|usual|routine|current|older|control|placebo|dummy|chemo)\b|'
  r'\bcame out ahead\b|'
  r'\bahead of (?=(?:the |an? )?(?:usual|standard|routine|current|older|'
  r'other|control|placebo|dummy|chemo)\b)|'
  r'\b(?:clear |overall )?winner\b|\bwon out\b|\bedged out\b|'
  r'\b(?:beats?|topped) (?=(?:the |an? )?(?:standard|usual|routine|current|'
  r'older|chemo|placebo|dummy|control))',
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

Iterable<Finding> _checkDirection(StoryDraft draft, SourceRecord source) =>
    _checkDirectionIn(_sentences(draft), source);

Iterable<Finding> _checkDirectionWithContext(
  SourceRecord source,
  ParsedDraftContext context,
) => _checkDirectionIn(_contextSentences(context), source);

Iterable<Finding> _checkDirectionIn(
  Iterable<({String field, String sentence})> sentences,
  SourceRecord source,
) sync* {
  final directions = _sourceDirections(source);
  for (final (:field, :sentence) in sentences) {
    final similar = _claimsSimilar.firstMatch(sentence);
    final claim = similar != null
        ? (_Direction.similar, similar[0]!)
        : switch ((
            _claimsBetter.firstMatch(sentence),
            _claimsWorse.firstMatch(sentence),
          )) {
            (final better?, _) when !isDoubted(sentence, better.start) => (
              _Direction.better,
              better[0]!,
            ),
            (_, final worse?) when !isDoubted(sentence, worse.start) => (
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

/// Whether [sentence] prints a ratio below one with a low probability value.
bool _isSignificantGain(String sentence) =>
    hasLowProbability(sentence) &&
    relativeRatiosIn(sentence).any((ratio) => ratio < 1);
