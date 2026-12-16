/// Grounding: every number, comparison and survival claim in a draft must
/// come from the source.
library;

import 'endpoints.dart';
import 'findings.dart';
import 'limits.dart';
import 'numbers.dart';
import 'text.dart';

RegExp _i(String pattern) =>
    RegExp(pattern, caseSensitive: false, unicode: true);

/// Relative or hazard-ratio framing.
final _relativeFraming = [
  _i(r'\bhazard ratios?\b|\brelative (?:risk|reduction|decrease)\b'),
  RegExp(r'\bHRs?\b'),
  _i(
    r'\b(?:lower(?:ed|s)?|reduc(?:ed|es|e|ing)|cut(?:s|ting)?|'
    r'decreas(?:ed|es|e|ing))\s+(?:the\s+)?(?:\w+\s+){0,3}'
    r'(?:risk|chance|odds|likelihood)\b',
  ),
  _i(
    r'\b(?:risk|chance|odds|likelihood)\s+(?:\w+\s+){0,5}(?:by|was)\s+'
    r'\d+(?:\.\d+)?\s*(?:%|percent)',
  ),
  _i(
    r'\d+(?:\.\d+)?\s*(?:%|percent)\s+(?:lower|less|smaller|reduced|'
    r'reduction|decrease|higher|greater|increased?)\s+(?:\w+\s+){0,2}'
    r'(?:risk|chance|odds|likelihood)\b',
  ),
];

final _cohortWords = _i(
  r'\b(?:of|in)\s+(?:the\s+)?(?:\d[\d,]*\s+)?(?:people|patients|'
  r'participants|women|men|adults|children|those)\b',
);

bool hasRelativeFraming(String text) =>
    _relativeFraming.any((pattern) => pattern.hasMatch(text));

/// An absolute measure: a duration (such as median survival in each arm),
/// two rates in one sentence, or a rate of a group of people.
bool hasAbsoluteMeasure(String text) {
  final numbers = findNumbers(text);
  if (numbers.any((n) => n.isDuration)) return true;
  final bySentence = <String, List<FoundNumber>>{};
  for (final n in numbers.where((n) => n.unit == NumberUnit.percent)) {
    bySentence.putIfAbsent(n.sentence, () => []).add(n);
  }
  for (final MapEntry(key: sentence, value: rates) in bySentence.entries) {
    if (rates.length >= 2) return true;
    if (_cohortWords.hasMatch(sentence) && !hasRelativeFraming(sentence)) {
      return true;
    }
  }
  return false;
}

/// The draft text fields a reader sees, by field.
typedef DraftText = Map<DraftField, String>;

/// Runs every grounding rule on [draft] against [source], the public
/// source text (title, body and any registry metadata).
List<Finding> checkGrounding(DraftText draft, String source) {
  final findings = <Finding>[];
  final sourceNumbers = findNumbers(source);
  final sourceHazards = [
    for (final n in sourceNumbers)
      if (n.unit == NumberUnit.hazardRatio && n.number != null) n,
  ];

  for (final MapEntry(key: field, value: text) in draft.entries) {
    for (final number in findNumbers(text)) {
      findings.addAll(
        _groundNumber(field, number, sourceNumbers, sourceHazards),
      );
    }
  }

  final allText = draft.values.join('\n');
  if (hasRelativeFraming(allText) && !hasAbsoluteMeasure(allText)) {
    findings.add(
      const Finding(
        RuleId.absoluteMeasureMissing,
        'story',
        'uses relative or hazard ratio framing without an absolute measure '
            'such as median survival or event rates in each group',
      ),
    );
  }
  final layerOne = draft[DraftField.whyItMatters];
  if (layerOne != null &&
      hasRelativeFraming(layerOne) &&
      !hasAbsoluteMeasure(layerOne)) {
    findings.add(
      Finding(
        RuleId.layerOneSelfContained,
        DraftField.whyItMatters.wire,
        'uses relative framing, so it must also give an absolute measure '
        'to make sense on its own',
      ),
    );
  }

  final sourcePairs = comparatorPairs(source, includeComparedWith: true);
  final sourceClaims = superiorityClaims(source);
  for (final MapEntry(key: field, value: text) in draft.entries) {
    for (final pair in comparatorPairs(text)) {
      if (!sourcePairs.any(pair.sameAs)) {
        findings.add(
          Finding(
            RuleId.comparatorNotInSource,
            field.wire,
            'compares two things the source does not compare',
            excerpt: pair.text,
          ),
        );
      }
    }
    for (final claim in superiorityClaims(text)) {
      final supported = sourceClaims.any(claim.sameDirection);
      final reversed = sourceClaims.any(claim.reverseOf);
      if (!supported || reversed) {
        findings.add(
          Finding(
            RuleId.superiorityDirection,
            field.wire,
            reversed
                ? 'says the opposite of the source about which did better'
                : 'claims one did better, which the source does not say',
            excerpt: claim.text,
          ),
        );
      }
    }
    for (final claim in survivalClaims(text)) {
      if (!hasSupportedSurvivalBenefit(source)) {
        findings.add(
          Finding(
            RuleId.survivalClaimUnsupported,
            field.wire,
            'claims longer overall survival, but no source sentence reports a '
            'significant, mature, primary result',
            excerpt: claim,
          ),
        );
      }
    }
  }
  return findings;
}

List<Finding> _groundNumber(
  DraftField field,
  FoundNumber number,
  List<FoundNumber> sourceNumbers,
  List<FoundNumber> sourceHazards,
) {
  final matches = [
    for (final s in sourceNumbers)
      if (_matches(number, s)) s,
  ];
  if (matches.isNotEmpty) {
    final family = number.family;
    if (family != null &&
        matches.every((s) => s.family != null && s.family != family)) {
      return [
        Finding(
          RuleId.endpointMismatch,
          field.wire,
          'reports ${number.text} as ${family.description}, but the source '
          'gives it for ${matches.first.family!.description}',
          excerpt: number.sentence,
        ),
      ];
    }
    return const [];
  }
  if (number.unit == NumberUnit.percent && !number.isHalf) {
    final matchingHazards = [
      for (final hr in sourceHazards)
        if (_sameValue(hazardComplement(hr.number!), number.value)) hr,
    ];
    if (matchingHazards.isNotEmpty) {
      if (number.family case final family?) {
        final compatible = matchingHazards.any(
          (hr) => hr.family == null || hr.family == family,
        );
        if (!compatible) {
          return [
            Finding(
              RuleId.endpointMismatch,
              field.wire,
              'reports ${number.text} percent as ${family.description}, but '
              'the source gives the hazard ratio for '
              '${matchingHazards.first.family!.description}',
              excerpt: number.sentence,
            ),
          ];
        }
      }
      if (hasRelativeFraming(number.sentence)) return const [];
      return [
        Finding(
          RuleId.hrComplementFraming,
          field.wire,
          '${number.text} percent comes from a hazard ratio, so the sentence '
          'must say it is a relative reduction in risk',
          excerpt: number.sentence,
        ),
      ];
    }
  }
  return [
    Finding(
      RuleId.numberNotInSource,
      field.wire,
      '${number.text} (${_unitWords(number.unit)}) is not in the source',
      excerpt: number.sentence,
    ),
  ];
}

bool _matches(FoundNumber draft, FoundNumber source) {
  if (draft.unit == NumberUnit.none && !draft.isHalf) {
    return source.value == draft.value && !source.isHalf;
  }
  return draft.keys.intersection(source.keys).isNotEmpty;
}

/// Hazard ratio complements are rounded to whole percents or to one decimal
/// place in drafts; both count as the same value.
bool _sameValue(String exact, String written) {
  final a = double.parse(exact);
  final b = double.tryParse(written);
  if (b == null) return false;
  return (a.round() - b).abs() < 1e-9 ||
      ((a * 10).round() / 10 - b).abs() < 1e-9;
}

String _unitWords(NumberUnit unit) => switch (unit) {
  NumberUnit.percent => 'percent',
  NumberUnit.hazardRatio => 'hazard ratio',
  NumberUnit.days => 'days',
  NumberUnit.weeks => 'weeks',
  NumberUnit.months => 'months',
  NumberUnit.years => 'years',
  NumberUnit.phase => 'phase',
  NumberUnit.stage => 'stage',
  NumberUnit.none => 'number',
};

// Comparators.

const _stopWords = {
  'the', 'a', 'an', 'of', 'with', 'in', 'to', 'for', 'on', 'at', 'by', //
  'and', 'or', 'group', 'groups', 'arm', 'arms', 'patients', 'people',
  'participants', 'who', 'that', 'those', 'which', 'receiving', 'received',
  'given', 'taking', 'took', 'was', 'were', 'is', 'are', 'plus', 'alone',
  'compared', 'than', 'median', 'month', 'months', 'week', 'weeks', 'year',
  'years', 'day', 'days', 'percent', 'rate', 'rates',
};

final _numeric = RegExp(r'^\d+$');

Set<String> _contentWords(String phrase) => {
  for (final word in phrase.toLowerCase().split(
    RegExp(r'[^\p{L}\d-]+', unicode: true),
  ))
    if (word.isNotEmpty &&
        !_stopWords.contains(word) &&
        !_numeric.hasMatch(word))
      word.length > 3 && word.endsWith('s')
          ? word.substring(0, word.length - 1)
          : word,
};

/// Up to three words on each side of the comparison word, within a clause.
const _side = r"[\p{L}\d][\p{L}\d.'-]*(?:\s+[\p{L}\d][\p{L}\d.'-]*){0,3}";

final _versus = RegExp(
  '($_side)\\s+(?:versus|vs\\.?|v\\.)\\s+($_side)',
  caseSensitive: false,
  unicode: true,
);
final _comparedWith = RegExp(
  '($_side)\\s+(?:compared (?:with|to)|than)\\s+($_side)',
  caseSensitive: false,
  unicode: true,
);

/// A comparison of two things.
final class ComparatorPair {
  ComparatorPair(this.text, String left, String right)
    : left = _contentWords(left),
      right = _contentWords(right);

  final String text;
  final Set<String> left;
  final Set<String> right;

  /// Whether [other] compares the same two things, in either order.
  bool sameAs(ComparatorPair other) =>
      (_overlap(left, other.left) && _overlap(right, other.right)) ||
      (_overlap(left, other.right) && _overlap(right, other.left));
}

bool _overlap(Set<String> a, Set<String> b) => a.intersection(b).isNotEmpty;

/// The "X versus Y" comparisons in [text]. In source text, "X compared with
/// Y" also counts, since sources word comparisons in many ways.
List<ComparatorPair> comparatorPairs(
  String text, {
  bool includeComparedWith = false,
}) {
  final pairs = <ComparatorPair>[];
  for (final sentence in splitSentences(text)) {
    final clean = maskConfidenceIntervals(sentence);
    for (final pattern in [_versus, if (includeComparedWith) _comparedWith]) {
      for (final match in pattern.allMatches(clean)) {
        final pair = ComparatorPair(match[0]!, match[1]!, match[2]!);
        if (pair.left.isNotEmpty && pair.right.isNotEmpty) pairs.add(pair);
      }
    }
  }
  return pairs;
}

final _better = RegExp(
  '($_side)\\s+(?:(?:was|were|is|are|did|does|do|proved|appeared)\\s+)?'
  '(?:(?<!non-)(?<!non)superior to|better than|more effective than|'
  'outperformed?|beat)\\s+($_side)',
  caseSensitive: false,
  unicode: true,
);
final _worse = RegExp(
  '($_side)\\s+(?:(?:was|were|is|are|did|does|do|proved|appeared)\\s+)?'
  '(?:(?<!non-)(?<!non)inferior to|worse than|less effective than)'
  '\\s+($_side)',
  caseSensitive: false,
  unicode: true,
);
final _negatedComparison = RegExp(
  r"(?:n't|\b(?:not|no|never|neither|nor))\s+"
  r'(?:(?:(?:far|much|any|statistically|significantly|clearly|slightly)\s+){0,2})?'
  r'(?:superior to|better than|more effective than|outperformed?|beat|'
  r'inferior to|worse than|less effective than)\s*$',
  caseSensitive: false,
  unicode: true,
);
final _neitherLead = RegExp(
  r'^\s*(?:neither|not)\b',
  caseSensitive: false,
  unicode: true,
);

bool _isNegatedComparison(String sentence, RegExpMatch m) {
  final beforeRight = m[0]!.substring(0, m[0]!.length - m[2]!.length);
  if (_negatedComparison.hasMatch(beforeRight)) return true;
  if (_neitherLead.hasMatch(m[1]!)) return true;
  final clausePrefix = sentence.substring(0, m.start);
  return RegExp(
    r'\b(?:neither|nor)\b[^,;:.]*$',
    caseSensitive: false,
    unicode: true,
  ).hasMatch(clausePrefix);
}

/// A claim that one thing did better than another.
///
/// Sides are compared by the words that tell them apart: in "radiation plus
/// systemic therapy was better than systemic therapy alone", the winner is
/// known by "radiation".
final class SuperiorityClaim {
  factory SuperiorityClaim(String text, String winner, String loser) {
    final w = _contentWords(winner);
    final l = _contentWords(loser);
    final wOnly = w.difference(l);
    final lOnly = l.difference(w);
    return SuperiorityClaim._(
      text,
      wOnly.isEmpty ? w : wOnly,
      lOnly.isEmpty ? l : lOnly,
    );
  }

  SuperiorityClaim._(this.text, this.winner, this.loser);

  final String text;
  final Set<String> winner;
  final Set<String> loser;

  bool _same(SuperiorityClaim other) =>
      _overlap(winner, other.winner) || _overlap(loser, other.loser);

  bool _crossed(SuperiorityClaim other) =>
      _overlap(winner, other.loser) || _overlap(loser, other.winner);

  /// Whether [other] says the same side did better.
  bool sameDirection(SuperiorityClaim other) =>
      _same(other) && !_crossed(other);

  /// Whether [other] says the opposite side did better.
  bool reverseOf(SuperiorityClaim other) => _crossed(other) && !_same(other);
}

/// The superiority claims in [text].
List<SuperiorityClaim> superiorityClaims(String text) => [
  for (final sentence in splitSentences(text)) ...[
    for (final m in _better.allMatches(sentence))
      if (!_isNegatedComparison(sentence, m))
        SuperiorityClaim(m[0]!, m[1]!, m[2]!),
    for (final m in _worse.allMatches(sentence))
      if (!_isNegatedComparison(sentence, m))
        SuperiorityClaim(m[0]!, m[2]!, m[1]!),
  ],
];

// Survival claims.

final _survivalClaim = _i(
  r'\b(?:improv\w*|extend\w*|prolong\w*|lengthen\w*|increas\w*|better|'
  r'longer)\s+(?:\w+\s+){0,3}overall survival\b|'
  r'\boverall survival\s+(?:\w+\s+){0,4}(?:improv\w*|longer|extend\w*|'
  r'prolong\w*|better|increas\w*)|'
  r'\b(?:live|lived|living|survived?)\s+(?:\w+\s+){0,2}longer\b|'
  r'\b(?:lower(?:ed|s)?|reduc\w*|cut\w*)\s+(?:the\s+)?(?:\w+\s+){0,2}'
  r'risk of (?:death|dying)\b|'
  r'\b(?:an? )?(?:overall )?survival benefit\b',
);

final _hedgeBefore = _i(
  r"\b(?:not|no|never|whether|unknown|unclear|yet to|too early to)\b|n't\b",
);

/// The sentences in a draft [text] that claim longer overall survival.
/// Hedged or negated statements ("did not improve overall survival",
/// "it is not yet known whether people live longer") are not claims.
List<String> survivalClaims(String text) {
  final claims = <String>[];
  for (final sentence in splitSentences(text)) {
    for (final match in _survivalClaim.allMatches(sentence)) {
      final before = sentence.substring(0, match.start);
      final words = before.trim().split(RegExp(r'\s+'));
      final nearby = words.length > 6
          ? words.sublist(words.length - 6).join(' ')
          : before;
      final hedged =
          _hedgeBefore.hasMatch(nearby) ||
          RegExp(r'\bwhether\b', caseSensitive: false).hasMatch(before) ||
          _negated.hasMatch(match[0]!);
      if (!hedged) {
        claims.add(sentence);
        break;
      }
    }
  }
  return claims;
}

final _improvement = _i(
  r'\b(?:improv\w*|longer|prolong\w*|extend\w*|benefit\w*|reduc\w*|'
  r'lower\w*|increas\w*)\b',
);
final _significant = _i(r'\bsignifican(?:t|tly|ce)\b');
final _pValue = _i(r'\bp\s*(<|=|<=)\s*(0?\.\d+)');
final _immature = _i(
  r'\bimmature\b|\bnot (?:yet )?mature\b|\btoo early\b|\bpreliminary\b',
);
final _notSignificant = _i(
  r'\bnot (?:statistically )?significant\w*|\bnon-?significant\b|'
  r'\bdid not reach (?:statistical )?significance\b|'
  r'\bno (?:statistically )?significant\b|\bnumerical(?:ly)?\b|'
  r'\btrend(?:ed)? toward\b|\bwas not met\b',
);
final _secondary = _i(
  r'\bexploratory\b|\bpost[\s-]hoc\b|\bsubgroups?\b|\bdescriptive\b|'
  r'\bhypothesis[\s-]generating\b|'
  r'(?<!key )\bsecondary (?:end ?points?|outcomes?|analys[ie]s|objectives?)\b',
);
final _negated = _i(
  r'\b(?:did|does|do) not (?:improve|prolong|extend|increase|lengthen)\b|'
  r'\bnot (?:improve|prolong|extend|increase)\w*\b|'
  r'\bno (?:overall )?survival benefit\b|\bno improvement in\b|'
  r'\bno difference in overall survival\b|'
  r'\bnot associated with (?:improved|longer)\b|'
  r'\bwithout (?:improving|an? (?:overall )?survival benefit)\b|'
  r'\bfailed to (?:improve|prolong|extend)\b',
);

/// Whether [source] has a sentence reporting an overall survival benefit
/// that is statistically significant and mature, and not from a secondary,
/// exploratory or negated analysis. A key secondary end point tested in
/// the trial's planned order counts.
bool hasSupportedSurvivalBenefit(String source) {
  for (final sentence in splitSentences(source)) {
    final mentionsOs = endpointMentions(sentence)
        .any((m) => m.family == EndpointFamily.os);
    if (!mentionsOs || !_improvement.hasMatch(sentence)) continue;
    if (_immature.hasMatch(sentence) ||
        _notSignificant.hasMatch(sentence) ||
        _secondary.hasMatch(sentence) ||
        _negated.hasMatch(sentence)) {
      continue;
    }
    if (_significant.hasMatch(sentence)) return true;
    for (final match in _pValue.allMatches(sentence)) {
      final value = double.parse(normalizeNumber(match[2]!));
      if (match[1] == '=' ? value < 0.05 : value <= 0.05) return true;
    }
  }
  return false;
}
