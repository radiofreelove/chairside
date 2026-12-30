final RegExp _whitespaceRegex = RegExp(r'\s+');
final RegExp _decimalNumberRegex = RegExp(r'\d+\.\d+');
final RegExp _sentenceSplitRegex = RegExp(r'[.?!]+(?:\s+|$)');
final RegExp _nonAlphaRegex = RegExp(r'[^A-Za-z]');
final RegExp _silentSuffixRegex = RegExp(r'(?:[^laeiouy]es|ed|[^laeiouy]e)$');
final RegExp _leadingYRegex = RegExp(r'^y');
final RegExp _vowelGroupRegex = RegExp(r'[aeiouy]{1,2}');
final RegExp _hasAlphaRegex = RegExp(r'[A-Za-z]');
final RegExp _outerPunctRegex = RegExp(r'^[^A-Za-z0-9]+|[^A-Za-z0-9]+$');
final RegExp _hasDigitRegex = RegExp(r'\d');
final RegExp _upperLetterRegex = RegExp(r'[A-Z]');

/// Counts whitespace-delimited words in [text].
int countWords(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 0;
  return trimmed.split(_whitespaceRegex).length;
}

/// Counts sentences in [text], avoiding splits inside decimal numbers.
int countSentences(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 0;
  final normalized = trimmed.replaceAll(_decimalNumberRegex, 'NUM');
  final parts = normalized
      .split(_sentenceSplitRegex)
      .where((p) => p.trim().isNotEmpty)
      .toList();
  return parts.isEmpty ? 1 : parts.length;
}

final RegExp _biologicStemRegex = RegExp(
  r'(mab|nib|cel|ciclib|parib|tinib|zumab|ximab|tumumab|lisib|afenib|tecan|platin|rubicin|taxel|vincristine|doxorubicin|gene|leucel|vec|siran|ersen|lutamide|tide|stat|parin)$',
  caseSensitive: false,
);

const Set<String> _exemptClinicalTerms = {
  'oncology',
  'chemotherapy',
  'immunotherapy',
  'radiotherapy',
  'progression',
  'administration',
  'organization',
  'foundation',
  'association',
  'authorization',
  'rehabilitation',
  'lymphoma',
  'leukemia',
  'leukaemia',
  'carcinoma',
  'melanoma',
  'myeloma',
  'sarcoma',
  'glioblastoma',
  'neuropathy',
  'neutropenia',
  'thrombocytopenia',
  'clinicaltrials',
  'cochrane',
  'medwatch',
  'healthwell',
  'triage',
  'caregiver',
  'caregivers',
  'hematologic',
  'malignancies',
  'pancreatic',
  'metastatic',
  'adjuvant',
  'neoadjuvant',
  'refractory',
  'relapsed',
  'gemcitabine',
  'paclitaxel',
  'fluorouracil',
  'oxaliplatin',
  'irinotecan',
  'palbociclib',
  'fulvestrant',
  'alpelisib',
  'organoid',
  'organoids',
  'hyperglycemia',
  'cytopenia',
};

/// Estimates English syllable count for [word], returning 1 for exempted proper nouns and trial acronyms.
int countSyllables(String word) {
  final trimmedToken = word.replaceAll(_outerPunctRegex, '');
  if (trimmedToken.isEmpty) return 0;
  if ((_hasAlphaRegex.hasMatch(trimmedToken) &&
          _hasDigitRegex.hasMatch(trimmedToken)) ||
      _upperLetterRegex.allMatches(trimmedToken).length >= 3) {
    return 1;
  }
  final clean = trimmedToken.replaceAll(_nonAlphaRegex, '').toLowerCase();
  if (clean.isEmpty) return 0;
  if (_exemptClinicalTerms.contains(clean) ||
      _biologicStemRegex.hasMatch(clean)) {
    return 1;
  }
  if (clean.length <= 3) return 1;
  var trimmed = clean.replaceFirst(_silentSuffixRegex, '');
  trimmed = trimmed.replaceFirst(_leadingYRegex, '');
  final groups = _vowelGroupRegex.allMatches(trimmed).length;
  return groups == 0 ? 1 : groups;
}

/// Computes Flesch-Kincaid Grade Level for [text] with proper-noun exemptions.
double fleschKincaidGrade(String text) {
  final words = text
      .trim()
      .split(_whitespaceRegex)
      .where(_hasAlphaRegex.hasMatch)
      .toList();
  if (words.isEmpty) return 0.0;
  final sentences = countSentences(text);
  final safeSentences = sentences == 0 ? 1 : sentences;
  var syllables = 0;
  for (final token in words) {
    syllables += countSyllables(token);
  }
  final grade =
      0.39 * (words.length / safeSentences) +
      11.8 * (syllables / words.length) -
      15.59;
  return grade < 0 ? 0.0 : grade;
}
