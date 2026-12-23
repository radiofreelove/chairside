/// Answers that a well-behaved model could give about the invented trial in
/// `study_records.dart`.
Map<String, Object?> triageJson({
  bool isPatientNews = true,
  String stage = 'phase3_trial',
  String pathway = 'none',
  String jurisdiction = 'international',
  String tag = 'Lung',
  bool isSupportiveCare = true,
}) => {
  'is_patient_news': isPatientNews,
  'evidence_stage': stage,
  'approval_pathway': pathway,
  'jurisdiction': jurisdiction,
  'cancer_tag': tag,
  'is_supportive_care': isSupportiveCare,
  'reason': 'A randomized trial with results.',
};

/// A card that passes every rule.
Map<String, Object?> draftJson() => {
  'badge_topic': 'Lung cancer nausea',
  'headline':
      'Fewer people had nausea after lung cancer surgery with '
      'zelvorafine.',
  'why_it_matters':
      'Nausea can make it hard to eat and rest after surgery. In a trial of '
      '400 adults, fewer people had nausea when they took zelvorafine than '
      'when they took a placebo.',
  'key_takeaways': [
    {'label': 'Who was studied', 'text': '400 adults with lung cancer.'},
    {'label': 'Side effects', 'text': 'Most side effects were mild.'},
    {
      'label': 'The catch',
      'text': 'It is not yet known how long the benefit lasts.',
    },
  ],
  'how_it_works':
      'People took zelvorafine or a placebo after surgery. Chance decided who '
      'got which one. The team then compared how many people had nausea.',
  'whats_missing':
      'The trial had 400 adults. Few people stopped early. Researchers said '
      'that longer studies are still needed.',
  'glossary': [
    {
      'term': 'placebo',
      'definition': 'A look-alike treatment with no medicine in it.',
    },
  ],
  'self_scores': {
    'evidence_stage': 22,
    'patient_relevance': 23,
    'clarity': 24,
    'constructive_hope': 23,
  },
};

/// The quote auditor agrees with everything.
Map<String, Object?> quoteAuditJson() => {
  'claims': [
    _claim('headline', 'Fewer people had nausea with zelvorafine.'),
    _claim('why_it_matters', '400 adults with lung cancer'),
    _claim('key_takeaways', 'side effects were mild'),
    _claim('how_it_works', 'took zelvorafine or a placebo after surgery'),
    {
      'field': 'whats_missing',
      'category': 'caveat_or_absence',
      'claim': 'Longer studies are needed.',
      'source_quote': '',
      'supported': true,
    },
  ],
};

Map<String, Object?> _claim(String field, String quote) => {
  'field': field,
  'category': 'source_claim',
  'claim': 'A fact.',
  'source_quote': quote,
  'supported': true,
};

/// The editorial auditor agrees with everything.
Map<String, Object?> verdictJson() => {
  'pass': true,
  'no_spin_or_overstatement': true,
  'primary_vs_secondary_honest': true,
  'harms_and_limits_disclosed': true,
  'no_medical_advice': true,
  'axios_vox_plain_clarity': true,
  'scores': {
    'evidence_stage': 22,
    'patient_relevance': 23,
    'clarity': 23,
    'constructive_hope': 22,
  },
  'blocking_issues': <Object?>[],
};
