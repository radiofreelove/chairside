import 'package:meta/meta.dart';

import 'findings.dart';
import 'numbers.dart';
import 'parsed_context.dart';
import 'quantities.dart';
import 'source_record.dart';
import 'story_draft.dart';
import 'text.dart';

/// What a cancer trial measured.
enum Endpoint {
  /// Time before the cancer grew or spread.
  progressionFree('time before the cancer grew'),

  /// Time before the cancer came back, or another set event.
  eventFree('time before the cancer came back'),

  /// How long people lived.
  overallSurvival('how long people lived'),

  /// Cancer that can no longer be seen on tests.
  completeResponse('cancer that could no longer be seen'),

  /// Tumors shrinking by a set amount, including those that disappear.
  response('tumors that shrank'),

  /// Side effects.
  safety('side effects');

  const Endpoint(this.description);

  /// The outcome in plain words.
  final String description;

  /// Whether the outcome is a length of time until an event.
  bool get isTimeToEvent =>
      this == progressionFree || this == eventFree || this == overallSurvival;
}

/// A phrase that names an outcome, with its place in a sentence.
@immutable
final class EndpointMention {
  /// Creates a mention.
  const EndpointMention(this.endpoint, this.start, this.end);

  /// The outcome.
  final Endpoint endpoint;

  /// Where the phrase starts.
  final int start;

  /// Where the phrase ends.
  final int end;
}

/// The outcome that [phrase] is about, or null when it names none.
///
/// The order is fixed. Specific phrases about progression come first, then
/// event-free survival, progression-free survival, overall survival, response,
/// and side effects, so `progression or death` never counts as survival.
Endpoint? endpointOf(String phrase) {
  final text = normalizedPhrase(phrase);
  for (final (endpoint, pattern) in _patterns) {
    if (pattern.hasMatch(text)) return endpoint;
  }
  return null;
}

/// Every outcome named in a normalized [sentence], in reading order.
List<EndpointMention> endpointMentions(String sentence) {
  final mentions = <EndpointMention>[];
  for (final (endpoint, pattern) in _patterns) {
    for (final match in pattern.allMatches(sentence)) {
      final overlaps = mentions.any(
        (other) => match.start < other.end && other.start < match.end,
      );
      if (!overlaps) {
        mentions.add(EndpointMention(endpoint, match.start, match.end));
      }
    }
  }
  return mentions..sort((a, b) => a.start.compareTo(b.start));
}

const _disease =
    '(?:cancers?|disease|tumou?rs?|leuka?emia|lymphoma|myeloma|melanoma)';
const _few = r'(?:[\w-]+ ){0,4}?';

/// The words between `free of` or `without` and the name of the disease.
const _noTrace =
    r'(?:any |their |the )?(?:(?:signs?|evidence) of (?:\w+ ){0,4}?)?';

/// The end of a combined outcome, such as `recurrence, a new cancer, or death`.
///
/// Death inside a combined outcome says nothing on its own about how long
/// people lived.
const _orDeath = r'[^.;()\d]{0,80}?\bor death(?: from any cause)?';
const _event =
    '(?:recurrence|relapse|metastas[ie]s|invasive disease|'
    '(?:new|second) (?:primary )?cancers?)';

final _patterns = <(Endpoint, RegExp)>[
  (
    Endpoint.progressionFree,
    anyCase(
      r'\b(?:'
      'hazard ratio for (?:disease )?progression\\b(?:$_orDeath\\b)?|'
      'disease progression\\b$_orDeath\\b|'
      'progression\\b$_orDeath\\b|'
      'without $_few(?:growing|growth|getting worse|progress\\w*|spreading|'
      'worsening)\\b|'
      '(?:stay(?:ed|s|ing)?|kept|keeps?|keeping|held|holds?) $_few'
      '(?:in check|under control|stable|at bay|from growing|from getting worse|'
      'from spreading)\\b|'
      'before $_few$_disease $_few(?:grew|grows?|spread|progressed|'
      'got worse|worsened)\\b|'
      '$_disease $_few(?:grew|got worse|progressed|worsened|growing|'
      'getting worse|not grown)\\b|'
      'alive (?:and|but) (?:still )?free (?:of|from) (?:\\w+ ){0,2}?'
      r'progression\b|'
      r'still free (?:of|from) (?:\w+ ){0,2}?progression\b|'
      r'free (?:of|from) (?:\w+ ){0,2}?progression\b|'
      r'disease progression (?:occurred|happened|'
      r'was (?:seen|reported|observed)|rates?)\b|'
      r'progression (?:occurred|happened|'
      r'was (?:seen|reported|observed)|rates?)\b|'
      'controll?(?:ed|s|ing)? (?:the |their )?$_disease\\b|'
      'slowed $_few$_disease\\b|'
      '(?:delayed|slowed|halted|postponed) (?:the )?$_few'
      '(?:growth|spread|progression|worsening)\\b)',
    ),
  ),
  (
    Endpoint.eventFree,
    anyCase(
      r'\b(?:'
      'hazard ratio for (?:disease )?$_event\\b$_orDeath\\b|'
      'disease $_event\\b$_orDeath\\b|'
      '$_event\\b$_orDeath\\b|'
      r'alive (?:and|but) (?:still )?(?:cancer|disease)[- ]free\b|'
      'alive (?:(?:and|but) )?(?:still )?free (?:of|from) '
      '$_noTrace$_disease\\b|'
      'still free (?:of|from) $_noTrace$_disease\\b|'
      'free (?:of|from) $_noTrace$_disease\\b|'
      'alive (?:(?:and|but) )?(?:with no|without) $_noTrace$_disease\\b|'
      r'(?:invasive|distant) (?:disease|event|relapse|recurrence|'
      r'metastasis|cancer)[- ]free(?: survival)?\b|'
      r'(?:disease|event|relapse|recurrence|'
      r'metastasis|cancer)[- ]free(?: survival)?\b|[DEIR]*(?:DFS|EFS|RFS)\b|'
      'without $_few(?:returning|coming back|recurr\\w*|relaps\\w*)\\b|'
      '$_disease $_few(?:came back|come back|coming back|returned|'
      'returning|recurred|stay(?:ed|s|ing)? away)\\b|'
      r'come back\b|coming back\b|recurrences?\b|relapses?\b)',
    ),
  ),
  (
    Endpoint.progressionFree,
    RegExp(r'\b(?:[Pp]rogression-free(?: survival)?|r?PFS)\b'),
  ),
  (
    Endpoint.overallSurvival,
    RegExp(
      r'\b(?:[Oo]verall [Ss]urvival\b|OS\b|[Ss]till alive\b|alive\b|'
      r'[Dd]ied\b|dying\b|[Dd]eaths?(?: from any cause)?\b|'
      r'[Ll]ived\b(?! (?:with|in|near|alone|at home)\b)|'
      r'[Ll]iv(?:e|es|ing) (?:for |at least |about |around |up to |'
      r'more than |over |past |beyond |an? )*'
      r'(?:(?:median|average|mean) (?:of )?)?'
      r'(?:\d|one|two|three|four|five|six|seven|eight|nine|ten)\b|'
      r'(?:live|living) (?:\w+ ){0,3}?longer\b|[Ss]urvived?\b|'
      r'mortality\b|[Ll]ife expectancy\b|'
      r'[Ss]till living\b(?! (?:with|in|near|alone|at home)\b)|'
      r'(?<!-(?:free|specific) |\bgraft )[Ss]urvival\b'
      r'(?! (?:without|free)\b))',
    ),
  ),
  (
    Endpoint.completeResponse,
    RegExp(
      r'\b(?:[Pp]athologic(?:al)? [Cc]omplete (?:tumou?r |metabolic |'
      r'molecular )?(?:response|remission)s?(?: rates?)?\b|'
      r'[Cc]omplete (?:tumou?r |metabolic |'
      r'molecular )?(?:response|remission)s?(?: rates?)?\b|(?:pCR|CRR?)\b|'
      r'[Pp]athologic(?:al)? (?:response|remission)s?\b|'
      r'(?<!\b(?:objective|overall|partial) )[Rr]emissions?\b|'
      '$_disease $_few(?:gone|disappeared|vanished|undetectable)\\b|'
      'no (?:\\w+ )?(?:signs?|trace|evidence) of (?:\\w+ )?'
      '(?:$_disease|it)\\b|'
      'no (?:detectable|visible|remaining|residual) $_disease\\b|'
      'no $_disease (?:(?:was|were|could be) )?(?:left|found|seen|detected)\\b|'
      'found no $_disease\\b)',
    ),
  ),
  (
    Endpoint.response,
    RegExp(
      r'\b(?:(?:[Oo]bjective|[Oo]verall|[Pp]artial) (?:tumou?r )?'
      r'(?:remission|response)s?(?: rates?)?\b|'
      r'[Rr]espon(?:ses?|ded|ders?)\b(?: rates?)?|(?:ORR|PR)\b|'
      '$_disease (?:\\w+ ){0,3}?(?:shrank|shrunk|shrink|shrinking|shrinks)\\b|'
      r'shr[aiu]nk(?:s|ing|age)?\b)',
    ),
  ),
  (
    Endpoint.safety,
    anyCase(
      r'\b(?:adverse (?:events?|effects?|reactions?)|side effects?|'
      r'toxicit(?:y|ies)|toxic effects?|grade [3-5]|'
      r'stopped (?:\w+ ){0,3}?because of|'
      r'discontinu\w+ (?:\w+ ){0,3}?(?:due to|because of))\b',
    ),
  ),
];

/// Numbers in a sentence with the outcomes they belong to.
typedef AttributedQuantity = ({Quantity quantity, Set<Endpoint> endpoints});

/// Links every quantity in a normalized [sentence] to the outcome it reports.
///
/// The sentence is cut at commas, semicolons, and joining words. A number
/// belongs to the outcome named in its own piece, or else in the nearest piece
/// before it or after it in the same clause, or else across clauses. Outcomes
/// that are listed together share their numbers.
List<AttributedQuantity> attributeEndpoints(String sentence) =>
    attributeEndpointsForQuantities(sentence, parseQuantities(sentence));

/// Links pre-parsed [quantities] in a normalized [sentence] to the outcomes
/// they report, optionally reusing precomputed [mentions].
List<AttributedQuantity> attributeEndpointsForQuantities(
  String sentence,
  List<Quantity> quantities, {
  List<EndpointMention>? mentions,
}) {
  if (quantities.isEmpty) return const [];
  final groups = _groupMentions(
    mentions ?? endpointMentions(sentence),
    sentence,
  );
  final cuts = _cuts(sentence, groups, quantities);
  final clauseCuts = _clauseCuts(sentence, groups);

  int indexIn(List<int> list, int position) {
    var low = 0;
    var high = list.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (list[mid] <= position) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  int pieceOf(int position) => indexIn(cuts, position);
  int clauseOf(int position) => indexIn(clauseCuts, position);

  final byPiece = <int, Set<Endpoint>>{};
  final pieceClause = <int, int>{};
  for (final group in groups) {
    final piece = pieceOf(group.start);
    pieceClause[piece] = clauseOf(group.start);
    // A piece with two separate outcomes keeps the later one only when the
    // number follows it, so each group is stored with its position instead.
    byPiece.putIfAbsent(piece, () => {}).addAll(group.endpoints);
  }

  Set<Endpoint> endpointsFor(Quantity quantity) {
    final piece = pieceOf(quantity.start);
    final clause = clauseOf(quantity.start);
    final inPiece = [
      for (final group in groups)
        if (pieceOf(group.start) == piece) group,
    ];
    if (inPiece.isNotEmpty) {
      final before = inPiece.where((group) => group.end <= quantity.start);
      return (before.isEmpty ? inPiece.first : before.last).endpoints;
    }
    final earlierInClause = byPiece.keys.where(
      (key) => key < piece && pieceClause[key] == clause,
    );
    if (earlierInClause.isNotEmpty) {
      return byPiece[earlierInClause.reduce((a, b) => a > b ? a : b)]!;
    }
    final laterInClause = byPiece.keys.where(
      (key) => key > piece && pieceClause[key] == clause,
    );
    if (laterInClause.isNotEmpty) {
      return byPiece[laterInClause.reduce((a, b) => a < b ? a : b)]!;
    }
    final earlier = byPiece.keys.where((key) => key < piece);
    if (earlier.isNotEmpty) {
      return byPiece[earlier.reduce((a, b) => a > b ? a : b)]!;
    }
    final later = byPiece.keys.where((key) => key > piece);
    if (later.isNotEmpty) {
      return byPiece[later.reduce((a, b) => a < b ? a : b)]!;
    }
    return const {};
  }

  return [
    for (final quantity in quantities)
      (quantity: quantity, endpoints: endpointsFor(quantity)),
  ];
}

typedef _MentionGroup = ({int start, int end, Set<Endpoint> endpoints});

final _joinsMentions = RegExp(
  r'^(?:[ ,/]|\band\b|\bor\b|\bmedian\b|\bthe\b|\d+-(?:year|month)\b)+$',
);

/// Joins outcomes that are listed together, such as `PFS and OS`.
List<_MentionGroup> _groupMentions(
  List<EndpointMention> mentions,
  String sentence,
) {
  final groups = <_MentionGroup>[];
  for (final mention in mentions) {
    final previous = groups.lastOrNull;
    if (previous != null &&
        _joinsMentions.hasMatch(
          sentence.substring(previous.end, mention.start),
        )) {
      groups.last = (
        start: previous.start,
        end: mention.end,
        endpoints: {...previous.endpoints, mention.endpoint},
      );
    } else {
      groups.add((
        start: mention.start,
        end: mention.end,
        endpoints: {mention.endpoint},
      ));
    }
  }
  return groups;
}

final _cut = RegExp(
  r'[;,:](?!\d)|\band\b|\bbut\b|\bwhile\b|\bwhereas\b|\balthough\b',
);
final _clauseCut = RegExp(
  r';|, (?:and|but|while|whereas|although)\b|'
  r'\b(?:but|while|whereas|although)\b',
);
final _numberListJoin = RegExp(
  r'^(?:[ ,]|\band\b|\bor\b|\bvs\.?\b|\bversus\b)+$',
  caseSensitive: false,
);

List<int> _clauseCuts(String sentence, List<_MentionGroup> groups) => [
  for (final match in _clauseCut.allMatches(sentence))
    if (!groups.any(
      (group) => match.start >= group.start && match.start < group.end,
    ))
      match.end,
];

List<int> _cuts(
  String sentence,
  List<_MentionGroup> groups,
  List<Quantity> quantities,
) {
  final cuts = <int>[];
  var qIndex = 0;
  var gIndex = 0;
  for (final match in _cut.allMatches(sentence)) {
    while (gIndex < groups.length && groups[gIndex].end <= match.start) {
      gIndex++;
    }
    if (gIndex < groups.length &&
        match.start >= groups[gIndex].start &&
        match.start < groups[gIndex].end) {
      continue;
    }
    while (qIndex + 1 < quantities.length &&
        quantities[qIndex + 1].end <= match.start) {
      qIndex++;
    }
    if (qIndex + 1 < quantities.length &&
        match.start >= quantities[qIndex].end &&
        match.end <= quantities[qIndex + 1].start) {
      final leftEnd = quantities[qIndex].end;
      final rightStart = quantities[qIndex + 1].start;
      final hasGroupBetween =
          gIndex < groups.length &&
          groups[gIndex].start >= leftEnd &&
          groups[gIndex].end <= rightStart;
      if (!hasGroupBetween &&
          _numberListJoin.hasMatch(sentence.substring(leftEnd, rightStart))) {
        continue;
      }
    }
    cuts.add(match.end);
  }
  return cuts;
}

final _timePoint = RegExp(
  r'\b(?:after|at|within|during|over|by|every|in the first|the first|for the '
  r'first|follow-up (?:of|was|lasted)|followed (?:\w+ ){0,4}for)'
  r'(?: (?:a |the )?(?:about|around|nearly|almost|roughly|median of|median|'
  r'average of|up to))* $',
  caseSensitive: false,
);
final _atLeast = RegExp(r'\bat (?:least|most) $', caseSensitive: false);

/// As in `half of the people died after`, which tells how long they lived.
final _diedAfter = RegExp(
  r'\bdied (?:\w+ ){0,2}?after (?:\w+ ){0,3}$',
  caseSensitive: false,
);
final _treatmentTime = RegExp(
  r'\b(?:took|take|taking|treated|treatment|given|received?|receiving|used|'
  r'using|therapy|followed|tracked|watched|infusions?|pills?|exercis\w+|'
  r'program)\b[^,;.]{0,60}\bfor (?:about |up to |at least |a median of )?$',
  caseSensitive: false,
);
final _treatmentAfter = RegExp(
  r'^ (?:of|on) (?:\w+ ){0,3}?(?:treatment|therapy|chemotherapy|exercise|'
  r'follow-up|care|radiation|\w+ine|\w+ab)\b|^-? ?(?:course|follow-up|program)',
);

/// Whether [quantity] says when something was measured or how long treatment
/// lasted, and so is not a result.
bool isTimeOrTreatmentMarker(Quantity quantity, String sentence) {
  if (!QuantityUnit.time.contains(quantity.unit)) return false;
  if (quantity.isAdjective || quantity.isAge) return true;
  final before = textBefore(sentence, quantity.start);
  final after = textAfter(sentence, quantity.end);
  return (_timePoint.hasMatch(before) &&
          !_atLeast.hasMatch(before) &&
          !_diedAfter.hasMatch(before)) ||
      _treatmentTime.hasMatch(before) ||
      _treatmentAfter.hasMatch(after);
}

/// Whether [quantity] can be a result: a rate, a length of time, a difference,
/// or a hazard ratio.
bool _isResult(Quantity quantity, String sentence) => switch (quantity.unit) {
  QuantityUnit.percent ||
  QuantityUnit.percentagePoint ||
  QuantityUnit.pair => true,
  final unit when QuantityUnit.time.contains(unit) => !isTimeOrTreatmentMarker(
    quantity,
    sentence,
  ),
  QuantityUnit.none =>
    quantity.value.contains('.') &&
        relativeRatiosIn(sentence).contains(double.parse(quantity.value)),
  _ => false,
};

/// Maps every quantity in [source] to the outcomes named alongside it.
///
/// Each quantity is indexed by its [Quantity.key], and inherited quantities
/// are also indexed under their unitless value key (`'<value>|'`).
Map<String, Set<Endpoint>> sourceOutcomes(SourceRecord source) {
  final sentences = clinicalSentences(source.groundingText);
  final quantities = [
    for (final sentence in sentences) parseQuantities(sentence),
  ];
  return sourceOutcomesFromParsed(sentences, quantities);
}

/// Builds the source outcome map from pre-split source [sentences] and their
/// parsed [sentenceQuantities], optionally reusing precomputed
/// [sentenceMentions].
Map<String, Set<Endpoint>> sourceOutcomesFromParsed(
  List<String> sentences,
  List<List<Quantity>> sentenceQuantities, {
  List<List<EndpointMention>?>? sentenceMentions,
}) {
  final outcomes = <String, Set<Endpoint>>{};
  for (var i = 0; i < sentences.length; i++) {
    final precomputed = sentenceMentions != null && i < sentenceMentions.length
        ? sentenceMentions[i]
        : null;
    for (final (:quantity, :endpoints) in attributeEndpointsForQuantities(
      sentences[i],
      sentenceQuantities[i],
      mentions: precomputed,
    )) {
      outcomes.putIfAbsent(quantity.key, () => {}).addAll(endpoints);
      if (quantity.isInherited) {
        outcomes.putIfAbsent('${quantity.value}|', () => {}).addAll(endpoints);
      }
    }
  }
  return outcomes;
}

Set<Endpoint>? _outcomesOf(
  Quantity quantity,
  Map<String, Set<Endpoint>> outcomes,
  SourceNumbers numbers,
) {
  if (outcomes[quantity.key] case final direct?) return direct;
  if (quantity.isInherited) return outcomes['${quantity.value}|'];
  if (numbers.ratioBehind(quantity) case final ratio?) {
    return outcomes['${canonicalDecimal('$ratio')}|'];
  }
  return null;
}

/// Checks that every result in the story keeps the outcome it has in the
/// source.
List<Finding> checkEndpoints(StoryDraft draft, SourceRecord source) {
  final sourceSentences = clinicalSentences(source.groundingText);
  final sourceQuantities = [
    for (final sentence in sourceSentences) parseQuantities(sentence),
  ];
  final numbers = sourceNumbersFromParsed(sourceSentences, sourceQuantities);
  final outcomes = sourceOutcomesFromParsed(sourceSentences, sourceQuantities);

  return [
    for (final MapEntry(key: field, value: text) in draft.claimFields.entries)
      for (final sentence in clinicalSentences(text))
        for (final (:quantity, :endpoints) in attributeEndpoints(sentence))
          if (_isResult(quantity, sentence))
            if (_outcomesOf(quantity, outcomes, numbers)
                case final sourceOutcomes?)
              for (final claimed in endpoints)
                if (_conflicts(claimed, sourceOutcomes, endpoints))
                  Finding(
                    RuleId.endpointMismatch,
                    'The source does not report this number as '
                    '${claimed.description}. It belongs to '
                    '${_describe(sourceOutcomes)}.',
                    field: field,
                    excerpt: quantity.text,
                  ),
  ];
}

/// Checks endpoints using pre-parsed call-scoped [context].
List<Finding> checkEndpointsWithContext(ParsedDraftContext context) {
  final numbers = context.sourceNumbers;
  final outcomes = context.sourceOutcomes;
  return [
    for (final MapEntry(key: field, value: sentences)
        in context.claimSentences.entries)
      for (final parsed in sentences)
        for (final (:quantity, :endpoints) in parsed.attributedEndpoints)
          if (_isResult(quantity, parsed.text))
            if (_outcomesOf(quantity, outcomes, numbers)
                case final sourceOutcomes?)
              for (final claimed in endpoints)
                if (_conflicts(claimed, sourceOutcomes, endpoints))
                  Finding(
                    RuleId.endpointMismatch,
                    'The source does not report this number as '
                    '${claimed.description}. It belongs to '
                    '${_describe(sourceOutcomes)}.',
                    field: field,
                    excerpt: quantity.text,
                  ),
  ];
}

bool _conflicts(
  Endpoint claimed,
  Set<Endpoint> sourceOutcomes,
  Set<Endpoint> allClaimed,
) {
  if (sourceOutcomes.contains(claimed)) return false;
  // Cancer that is gone has also shrunk. The reverse is not true.
  if (claimed == Endpoint.response &&
      sourceOutcomes.contains(Endpoint.completeResponse)) {
    return false;
  }
  // A list of outcomes shares its numbers, so one match is enough.
  if (allClaimed.any(sourceOutcomes.contains)) return false;
  return sourceOutcomes.isNotEmpty || claimed.isTimeToEvent;
}

String _describe(Set<Endpoint> endpoints) => endpoints.isEmpty
    ? 'no outcome that the source names'
    : endpoints.map((endpoint) => endpoint.description).join(' or ');

/// [phrase] with the typography of a normalized sentence.
String normalizedPhrase(String phrase) => clinicalSentences(phrase).join(' ');
