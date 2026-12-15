/// Rule identifiers and the findings rules report.
library;

/// Groups of rules, matching the sections of docs/editorial-rules.md.
enum RuleGroup { limits, source, language, grounding, edition }

/// Every rule that can stop a draft or an edition.
///
/// Every rule is blocking: a story with any finding cannot be approved or
/// published. The [id] is stable; the desk stores it with each finding.
enum RuleId {
  requiredField('required_field', RuleGroup.limits),
  wordLimit('word_limit', RuleGroup.limits),
  sentenceLimit('sentence_limit', RuleGroup.limits),
  questionLength('question_length', RuleGroup.limits),
  sourceUrlHttps('source_url_https', RuleGroup.source),
  sourceUrlMatches('source_url_matches', RuleGroup.source),
  cure('cure', RuleGroup.language),
  miracle('miracle', RuleGroup.language),
  breakthrough('breakthrough', RuleGroup.language),
  gameChanger('game_changer', RuleGroup.language),
  magicBullet('magic_bullet', RuleGroup.language),
  silverBullet('silver_bullet', RuleGroup.language),
  warOnCancer('war_on_cancer', RuleGroup.language),
  fighting('fighting', RuleGroup.language),
  battling('battling', RuleGroup.language),
  warrior('warrior', RuleGroup.language),
  loseTheBattle('lose_the_battle', RuleGroup.language),
  revolutionary('revolutionary', RuleGroup.language),
  exclamationMark('exclamation_mark', RuleGroup.language),
  longDash('long_dash', RuleGroup.language),
  curlyQuote('curly_quote', RuleGroup.language),
  placeholder('placeholder', RuleGroup.language),
  omnibusHeadline('omnibus_headline', RuleGroup.language),
  numberNotInSource('number_not_in_source', RuleGroup.grounding),
  hrComplementFraming('hr_complement_framing', RuleGroup.grounding),
  absoluteMeasureMissing('absolute_measure_missing', RuleGroup.grounding),
  layerOneSelfContained('layer_one_self_contained', RuleGroup.grounding),
  endpointMismatch('endpoint_mismatch', RuleGroup.grounding),
  comparatorNotInSource('comparator_not_in_source', RuleGroup.grounding),
  superiorityDirection('superiority_direction', RuleGroup.grounding),
  survivalClaimUnsupported('survival_claim_unsupported', RuleGroup.grounding),
  editionStoryCap('edition_story_cap', RuleGroup.edition),
  editionRetraction('edition_retraction', RuleGroup.edition),
  editionDuplicate('edition_duplicate', RuleGroup.edition),
  editionSupportiveReserve('edition_supportive_reserve', RuleGroup.edition);

  const RuleId(this.id, this.group);

  /// The stable name stored by the desk and shown to the editor.
  final String id;

  final RuleGroup group;

  /// Every rule blocks. Kept as a property so the desk can show it.
  bool get blocking => true;

  /// The 12 banned-stem rules, in the order of the rules page.
  static const List<RuleId> bannedStems = [
    cure,
    miracle,
    breakthrough,
    gameChanger,
    magicBullet,
    silverBullet,
    warOnCancer,
    fighting,
    battling,
    warrior,
    loseTheBattle,
    revolutionary,
  ];

  static RuleId? fromId(String id) {
    for (final rule in values) {
      if (rule.id == id) return rule;
    }
    return null;
  }
}

/// One broken rule.
final class Finding {
  const Finding(this.rule, this.field, this.message, {this.excerpt});

  final RuleId rule;

  /// The field it is in, as its JSON name (for example `why_it_matters`),
  /// or `story` or `edition` when it is about the whole thing.
  final String field;

  /// What is wrong, in plain words for the editor.
  final String message;

  /// The text that broke the rule, when there is one.
  final String? excerpt;

  @override
  String toString() =>
      '${rule.id} in $field: $message'
      '${excerpt == null ? '' : ' ("$excerpt")'}';
}
