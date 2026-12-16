/// Scoring, the surrogate-endpoint cap and the gate.
library;

import 'dart:math' as math;

import 'package:chairside_model/chairside_model.dart';

import 'endpoints.dart';
import 'grounding.dart';
import 'limits.dart';
import 'numbers.dart';
import 'text.dart';

/// The highest value of each subscore.
const int maxSubscore = 25;

/// The four subscores of a draft.
final class Subscores {
  Subscores({
    required this.evidenceStage,
    required this.patientRelevance,
    required this.clarity,
    required this.constructiveHope,
  }) {
    for (final (name, value) in [
      ('evidenceStage', evidenceStage),
      ('patientRelevance', patientRelevance),
      ('clarity', clarity),
      ('constructiveHope', constructiveHope),
    ]) {
      if (value < 0 || value > maxSubscore) {
        throw ArgumentError.value(value, name, 'must be 0 to $maxSubscore');
      }
    }
  }

  final int evidenceStage;
  final int patientRelevance;
  final int clarity;
  final int constructiveHope;

  /// The sum of the four, 0 to 100.
  int get composite =>
      evidenceStage + patientRelevance + clarity + constructiveHope;

  /// Each subscore is the lower of the two. The model can lower a score,
  /// never raise it.
  Subscores lowerOf(Subscores other) => Subscores(
    evidenceStage: math.min(evidenceStage, other.evidenceStage),
    patientRelevance: math.min(patientRelevance, other.patientRelevance),
    clarity: math.min(clarity, other.clarity),
    constructiveHope: math.min(constructiveHope, other.constructiveHope),
  );

  Map<String, int> toJson() => {
    'evidence_stage_score': evidenceStage,
    'patient_relevance_score': patientRelevance,
    'clarity_score': clarity,
    'constructive_hope_score': constructiveHope,
  };

  @override
  bool operator ==(Object other) =>
      other is Subscores &&
      other.evidenceStage == evidenceStage &&
      other.patientRelevance == patientRelevance &&
      other.clarity == clarity &&
      other.constructiveHope == constructiveHope;

  @override
  int get hashCode =>
      Object.hash(evidenceStage, patientRelevance, clarity, constructiveHope);

  @override
  String toString() =>
      'Subscores(evidence $evidenceStage, relevance $patientRelevance, '
      'clarity $clarity, hope $constructiveHope)';
}

/// What scoring needs to know about a story.
final class StoryFacts {
  const StoryFacts({
    required this.stage,
    required this.pathway,
    required this.jurisdiction,
    required this.isSupportiveCare,
    this.isRandomized = false,
    this.headlineEndpoint,
    this.gainMonths,
    this.hazardRatio,
    this.verifiedOsBenefit = false,
    this.supportiveQolBenefit = false,
    this.headlineReportsNoBenefit = false,
  });

  final EvidenceStage stage;
  final ApprovalPathway pathway;
  final Jurisdiction jurisdiction;
  final bool isSupportiveCare;

  /// Whether the source describes a randomized design.
  final bool isRandomized;

  /// The endpoint the headline reports, if any.
  final EndpointFamily? headlineEndpoint;

  /// The gain in that endpoint between groups, in months, when known.
  final double? gainMonths;

  /// The hazard ratio for that endpoint, when known.
  final double? hazardRatio;

  /// Whether the source reports a significant, mature overall survival
  /// benefit.
  final bool verifiedOsBenefit;

  /// Whether a supportive-care story reports a quality-of-life or symptom
  /// benefit.
  final bool supportiveQolBenefit;

  /// Whether the headline reports no benefit ("did not improve").
  final bool headlineReportsNoBenefit;

  /// A regulatory approval, regular or accelerated.
  bool get isApproval =>
      stage == EvidenceStage.regulatoryDecision &&
      pathway != ApprovalPathway.none;
}

final _randomizedToken = RegExp(
  r'(?<!non-)(?<!un-)(?:\brandomi[sz](?:ed|ation)\b|\brandomly assigned\b)',
  caseSensitive: false,
);
final _negationBeforeRandomized = RegExp(
  r'(?:\b(?:not|never|neither|nor|without)\s+(?:\w+\s+){0,2}|\bno\s+)$',
  caseSensitive: false,
);

bool _isRandomizedSource(String source) {
  for (final sentence in splitSentences(source)) {
    for (final match in _randomizedToken.allMatches(sentence)) {
      final prefix = sentence.substring(0, match.start);
      if (!_negationBeforeRandomized.hasMatch(prefix)) return true;
    }
  }
  return false;
}

final _followUpBefore = RegExp(
  r'\bfollow[\s-]?up\b[^,;:.]{0,35}$',
  caseSensitive: false,
);
final _followUpAfter = RegExp(
  r'^\s*(?:days?|weeks?|wks?|months?|mos?|years?|yrs?)[\s,]+of\s+follow[\s-]?up\b',
  caseSensitive: false,
);

bool _isFollowUpDuration(FoundNumber number) {
  final prefix = number.sentence.substring(0, number.start);
  if (_followUpBefore.hasMatch(prefix)) return true;
  final after = number.sentence.substring(number.start + number.text.length);
  return _followUpAfter.hasMatch(after);
}

final _qolWords = RegExp(
  r'\bquality[\s-]of[\s-]life\b|\bQoL\b|\bsymptoms?\b|\bnausea\b|'
  r'\bvomiting\b|\bfatigue\b|\btiredness\b|\bpain\b|\bneuropathy\b|'
  r'\bmucositis\b|\bhair loss\b|\balopecia\b|\bsleep\b|\bappetite\b|'
  r'\bdistress\b|\banxiety\b|\bdepression\b',
  caseSensitive: false,
);
final _noBenefit = RegExp(
  r'\b(?:did|does|do) not (?:improve|help|reduce|lower|extend|prolong|slow)\b|'
  r'\bno (?:benefit|difference|improvement)\b|\bfailed to\b|'
  r"\bdidn't (?:improve|help|reduce|lower|extend|prolong|slow)\b",
  caseSensitive: false,
);

/// Works out [StoryFacts] from a draft and its source.
StoryFacts analyzeStory({
  required DraftText draft,
  required String source,
  required EvidenceStage stage,
  required ApprovalPathway pathway,
  required Jurisdiction jurisdiction,
  required bool isSupportiveCare,
}) {
  final headline = draft[DraftField.headline] ?? '';
  final layerOne = draft[DraftField.whyItMatters] ?? '';
  final headlineMentions = endpointMentions(headline);
  final endpoint = headlineMentions.isNotEmpty
      ? headlineMentions.first.family
      : endpointMentions(layerOne).firstOrNull?.family;

  double? gain;
  if (endpoint != null && endpoint != EndpointFamily.response) {
    final numbers = findNumbers(
      '$layerOne\n${draft[DraftField.layerTwoBody] ?? ''}',
    );
    final bySentence = <String, List<double>>{};
    for (final n in numbers) {
      if (_isFollowUpDuration(n)) continue;
      final months = inMonths(n);
      if (months != null && n.family == endpoint) {
        bySentence.putIfAbsent(n.sentence, () => []).add(months);
      }
    }
    for (final values in bySentence.values) {
      if (values.length >= 2) {
        gain = (values[0] - values[1]).abs();
        break;
      }
    }
  }

  double? hazardRatio;
  if (endpoint != null) {
    for (final n in [
      ...findNumbers(source),
      ...findNumbers(draft.values.join('\n')),
    ]) {
      if (n.unit == NumberUnit.hazardRatio &&
          (n.family == null || n.family == endpoint)) {
        hazardRatio = n.number;
        break;
      }
    }
  }

  final allText = '${draft.values.join('\n')}\n$source';
  return StoryFacts(
    stage: stage,
    pathway: pathway,
    jurisdiction: jurisdiction,
    isSupportiveCare: isSupportiveCare,
    isRandomized: _isRandomizedSource(source),
    headlineEndpoint: endpoint,
    gainMonths: gain,
    hazardRatio: hazardRatio,
    verifiedOsBenefit: hasSupportedSurvivalBenefit(source),
    supportiveQolBenefit: isSupportiveCare && _qolWords.hasMatch(allText),
    headlineReportsNoBenefit: _noBenefit.hasMatch(headline),
  );
}

int _clamp(int value) => math.max(0, math.min(maxSubscore, value));

/// Evidence strength. Regulatory approvals, guidelines, safety notices and
/// phase 3 trials score high; a phase 2 trial reaches the gate's minimum of
/// 15 only when it is randomized.
int evidenceStageScore(StoryFacts facts) => switch (facts.stage) {
  EvidenceStage.regulatoryDecision => switch (facts.pathway) {
    ApprovalPathway.regular => 25,
    ApprovalPathway.accelerated => 21,
    ApprovalPathway.none => 22,
  },
  EvidenceStage.clinicalGuideline => 24,
  EvidenceStage.safetyNotice => 23,
  EvidenceStage.phase3Trial => 22,
  EvidenceStage.systematicReview => 20,
  EvidenceStage.phase2Trial => facts.isRandomized ? 16 : 12,
};

/// How directly the story matters to readers in the United States now.
int patientRelevanceScore(StoryFacts facts) {
  var score = switch (facts.stage) {
    EvidenceStage.safetyNotice => 23,
    EvidenceStage.regulatoryDecision => 22,
    EvidenceStage.clinicalGuideline => 21,
    EvidenceStage.phase3Trial => 19,
    EvidenceStage.systematicReview => 18,
    EvidenceStage.phase2Trial => 14,
  };
  final applies =
      facts.stage == EvidenceStage.regulatoryDecision ||
      facts.stage == EvidenceStage.clinicalGuideline ||
      facts.stage == EvidenceStage.safetyNotice;
  if (applies) {
    score += switch (facts.jurisdiction) {
      Jurisdiction.us || Jurisdiction.international => 2,
      Jurisdiction.eu || Jurisdiction.uk || Jurisdiction.canada => -3,
    };
  }
  if (facts.isSupportiveCare) score += 2;
  return _clamp(score);
}

/// Abbreviations readers already know, allowed in Layer 1.
const _knownAbbreviations = {'FDA', 'US', 'UK', 'EU', 'NHS'};
final _abbreviation = RegExp(r'\b[A-Z]{2,}[a-z]?\b');
final _limitWords = RegExp(
  r'\bnot yet\b|\bunknown\b|\bsmall\b|\bonly\b|\blimit\w*|\bearly\b|'
  r'\bhowever\b|\bdid not\b|\bmay not\b|\buncertain\w*|\bstill\b|'
  r"\bmore research\b|\bfollow-up\b|\bcannot\b|\bcan't\b|\bnot clear\b|"
  r'\bwhether\b|\bremains?\b|\bside effects?\b',
  caseSensitive: false,
);

/// Plain language, structure and limits, from the draft text.
///
/// Starts at 25 and loses points for long Layer 1 sentences, unexplained
/// abbreviations in Layer 1, many very long words, and a story that never
/// states a limit, a side effect or what is still unknown.
int clarityScore(DraftText draft) {
  var score = maxSubscore;
  final layerOne = draft[DraftField.whyItMatters] ?? '';
  final sentences = splitSentences(layerOne).length;
  if (sentences > 0) {
    final average = countWords(layerOne) / sentences;
    if (average > 28) {
      score -= 6;
    } else if (average > 22) {
      score -= 3;
    }
  }
  final unexplained = {
    for (final m in _abbreviation.allMatches(layerOne))
      if (!_knownAbbreviations.contains(m[0])) m[0],
  };
  score -= math.min(6, unexplained.length * 2);

  final body = '$layerOne ${draft[DraftField.layerTwoBody] ?? ''}';
  final words = body
      .split(RegExp(r'[^\p{L}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isNotEmpty) {
    final long = words.where((w) => w.length >= 13).length;
    if (long / words.length > 0.06) score -= 3;
  }
  if (!_limitWords.hasMatch(draft.values.join('\n'))) score -= 4;
  return _clamp(score);
}

/// Honest, grounded reason for hope, before the surrogate cap.
int constructiveHopeScore(StoryFacts facts) {
  var score = switch (facts.stage) {
    EvidenceStage.regulatoryDecision => facts.isApproval ? 20 : 18,
    EvidenceStage.clinicalGuideline => 20,
    EvidenceStage.safetyNotice => 19,
    EvidenceStage.phase3Trial ||
    EvidenceStage.phase2Trial ||
    EvidenceStage.systematicReview => 18,
  };
  if (facts.verifiedOsBenefit) score += 3;
  if (facts.supportiveQolBenefit) score += 2;
  if (facts.headlineReportsNoBenefit) score -= 6;
  return _clamp(score);
}

/// The hope cap for a modest surrogate-endpoint benefit.
const int surrogateHopeCap = 14;

/// The gain, in months, below which a surrogate benefit is modest.
const double surrogateGainMonths = 3;

/// The hazard ratio at or above which a surrogate benefit is modest.
const double surrogateHazardRatio = 0.78;

/// Whether the surrogate-endpoint cap applies.
///
/// It applies when the headline benefit is progression-free survival or
/// response, the gain is under 3.0 months, the hazard ratio is 0.78 or
/// higher, and there is no verified overall survival benefit, approval,
/// guideline change, safety or shortage alert, or supportive-care
/// quality-of-life benefit. A gain or hazard ratio the story does not give
/// cannot show a larger benefit, so it counts as meeting the condition.
bool surrogateCapApplies(StoryFacts facts) {
  final endpoint = facts.headlineEndpoint;
  if (endpoint == null || !endpoint.isSurrogate) return false;
  final gain = facts.gainMonths;
  if (gain != null && gain >= surrogateGainMonths) return false;
  final hr = facts.hazardRatio;
  if (hr != null && hr < surrogateHazardRatio) return false;
  return !facts.verifiedOsBenefit &&
      !facts.isApproval &&
      facts.stage != EvidenceStage.clinicalGuideline &&
      facts.stage != EvidenceStage.safetyNotice &&
      !facts.supportiveQolBenefit;
}

/// The code's subscores for a draft, with the surrogate cap applied.
Subscores codeSubscores(StoryFacts facts, DraftText draft) {
  final hope = constructiveHopeScore(facts);
  return Subscores(
    evidenceStage: evidenceStageScore(facts),
    patientRelevance: patientRelevanceScore(facts),
    clarity: clarityScore(draft),
    constructiveHope: surrogateCapApplies(facts)
        ? math.min(hope, surrogateHopeCap)
        : hope,
  );
}

/// The gate's thresholds.
abstract final class Gate {
  static const int minComposite = 76;
  static const int minEvidenceStage = 15;
  static const int minConstructiveHope = 18;
}

/// Why a draft did or did not pass the gate.
final class GateResult {
  const GateResult(this.reasons);

  /// Every reason the draft cannot be approved. Empty when it passes.
  final List<String> reasons;

  bool get passes => reasons.isEmpty;
}

/// The gate: composite at least 76, evidence at least 15, hope at least 18,
/// and no rule findings. Every rule is blocking.
GateResult checkGate(Subscores scores, {required int findingCount}) =>
    GateResult([
      if (scores.composite < Gate.minComposite)
        'composite ${scores.composite} is below ${Gate.minComposite}',
      if (scores.evidenceStage < Gate.minEvidenceStage)
        'evidence ${scores.evidenceStage} is below ${Gate.minEvidenceStage}',
      if (scores.constructiveHope < Gate.minConstructiveHope)
        'hope ${scores.constructiveHope} is below ${Gate.minConstructiveHope}',
      if (findingCount > 0)
        '$findingCount rule finding${findingCount == 1 ? '' : 's'}',
    ]);
