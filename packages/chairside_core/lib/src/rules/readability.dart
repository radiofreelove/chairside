/// Counts whitespace-delimited words in [text].
int countWords(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 0;
  return trimmed.split(RegExp(r'\s+')).length;
}

/// Counts sentences in [text], avoiding splits inside decimal numbers.
int countSentences(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 0;
  final normalized = trimmed.replaceAll(RegExp(r'\d+\.\d+'), 'NUM');
  final parts = normalized
      .split(RegExp(r'[.?!]+(?:\s+|$)'))
      .where((p) => p.trim().isNotEmpty)
      .toList();
  return parts.isEmpty ? 1 : parts.length;
}

final RegExp _biologicStemRegex = RegExp(
  r'(mab|nib|cel|ciclib|parib|tinib|zumab|ximab|tumumab|lisib|afenib|tecan|platin|rubicin|taxel|vincristine|doxorubicin)$',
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
};

/// Estimates English syllable count for [word], returning 1 for exempted proper nouns.
int countSyllables(String word) {
  final clean = word.replaceAll(RegExp(r'[^A-Za-z]'), '').toLowerCase();
  if (clean.isEmpty) return 0;
  if (_exemptClinicalTerms.contains(clean) ||
      _biologicStemRegex.hasMatch(clean)) {
    return 1;
  }
  if (clean.length <= 3) return 1;
  var trimmed = clean.replaceFirst(
    RegExp(r'(?:[^laeiouy]es|ed|[^laeiouy]e)$'),
    '',
  );
  trimmed = trimmed.replaceFirst(RegExp(r'^y'), '');
  final groups = RegExp(r'[aeiouy]{1,2}').allMatches(trimmed).length;
  return groups == 0 ? 1 : groups;
}

/// Computes Flesch-Kincaid Grade Level for [text] with proper-noun exemptions.
double fleschKincaidGrade(String text) {
  final words = text
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => RegExp(r'[A-Za-z]').hasMatch(w))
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
