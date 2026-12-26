import 'findings.dart';
import 'language.dart';
import 'parsed_context.dart';
import 'source_record.dart';
import 'story_draft.dart';
import 'text.dart';

/// The highest reading grade allowed in the first layer.
const maxReadingGrade = 9.0;

/// The most Unicode scalar values in a private reader question.
const maxQuestionLength = 280;

/// Abbreviations that every reader is assumed to know.
const familiarAbbreviations = {'FDA', 'US', 'UK', 'EU', 'NHS'};

const _wordLimits = {
  'badge': 12,
  'headline': 20,
  'why_it_matters': 65,
  'how_it_works': 140,
  'whats_missing': 120,
  'correction_note': 80,
};
const _takeawayLabelWords = 4;
const _takeawayTextWords = 22;

const _sentenceLimits = {
  'headline': 1,
  'why_it_matters': 3,
  'how_it_works': 5,
  'whats_missing': 4,
};

/// Checks blank fields, the source link, lengths, and first-layer clarity.
List<Finding> checkLimits(StoryDraft draft, SourceRecord source) => [
  ..._checkRequired(draft),
  ..._checkSourceUrl(draft, source),
  ..._checkLengths(draft),
  if (draft.keyTakeaways.length < 2 || draft.keyTakeaways.length > 3)
    Finding(
      RuleId.takeawayCount,
      'Write two or three takeaways, not ${draft.keyTakeaways.length}.',
      field: 'key_takeaways',
    ),
  ..._checkReadability(draft, source),
  ..._checkJargon(draft),
];

/// Checks limits using pre-parsed call-scoped [context].
List<Finding> checkLimitsWithContext(
  StoryDraft draft,
  SourceRecord source,
  ParsedDraftContext context,
) => [
  ..._checkRequired(draft),
  ..._checkSourceUrl(draft, source),
  ..._checkLengths(draft, fieldSentences: context.allFieldSentences),
  if (draft.keyTakeaways.length < 2 || draft.keyTakeaways.length > 3)
    Finding(
      RuleId.takeawayCount,
      'Write two or three takeaways, not ${draft.keyTakeaways.length}.',
      field: 'key_takeaways',
    ),
  ..._checkReadability(draft, source),
  ..._checkJargon(draft),
];

/// Checks the length of a private question on the reader's device.
List<Finding> checkQuestionLength(String question) {
  final length = question.runes.length;
  return [
    if (length > maxQuestionLength)
      Finding(
        RuleId.questionLength,
        'A question holds at most $maxQuestionLength characters, not $length.',
        field: 'question',
      ),
  ];
}

/// Checks the public note on a corrected or retracted story.
///
/// It is one line of at most 80 words in house style.
List<Finding> checkCorrectionNote(String note) {
  const field = 'correction_note';
  final words = countWords(note);
  final limit = _wordLimits[field]!;
  return [
    if (note.trim().isEmpty)
      const Finding(
        RuleId.requiredField,
        'Say what was wrong and what is right.',
        field: field,
      ),
    if (words > limit)
      Finding(
        RuleId.wordLimit,
        'Use at most $limit words. This has $words.',
        field: field,
      ),
    if (_controlCharacter.hasMatch(note))
      const Finding(
        RuleId.formPlaceholder,
        'Write the note on one line, with no hidden characters.',
        field: field,
      ),
    ...checkLanguage(note, field: field),
  ];
}

final _controlCharacter = RegExp(r'\p{C}', unicode: true);

Iterable<Finding> _checkRequired(StoryDraft draft) => [
  for (final MapEntry(key: field, value: text) in draft.allFields.entries)
    if (text.trim().isEmpty)
      Finding(RuleId.requiredField, 'This field is blank.', field: field),
];

Iterable<Finding> _checkSourceUrl(StoryDraft draft, SourceRecord source) => [
  if (!draft.sourceUrl.startsWith('https://'))
    const Finding(
      RuleId.sourceUrlHttps,
      'The source link must start with https.',
      field: 'primary_source.url',
    ),
  if (draft.sourceUrl != source.url)
    const Finding(
      RuleId.sourceUrlMatches,
      'The source link must match the source record exactly.',
      field: 'primary_source.url',
    ),
];

Iterable<Finding> _checkLengths(
  StoryDraft draft, {
  Map<String, List<String>>? fieldSentences,
}) sync* {
  final fields = draft.allFields;
  for (final MapEntry(key: field, value: text) in fields.entries) {
    final wordLimit = switch (field) {
      _ when field.endsWith('.label') => _takeawayLabelWords,
      _ when field.startsWith('key_takeaways') => _takeawayTextWords,
      _ => _wordLimits[field],
    };
    final words = countWords(text);
    if (wordLimit != null && words > wordLimit) {
      yield Finding(
        RuleId.wordLimit,
        'Use at most $wordLimit words. This has $words.',
        field: field,
      );
    }
    final sentenceLimit = switch (field) {
      _ when field.startsWith('key_takeaways') => 1,
      _ => _sentenceLimits[field],
    };
    if (sentenceLimit != null) {
      final sentences =
          fieldSentences?[field]?.length ?? splitSentences(text).length;
      if (sentences > sentenceLimit) {
        yield Finding(
          RuleId.sentenceLimit,
          sentenceLimit == 1
              ? 'Write one sentence, not $sentences.'
              : 'Use at most $sentenceLimit sentences. This has $sentences.',
          field: field,
        );
      }
    }
  }
}

/// The Flesch-Kincaid grade of the first layer, leaving out long clinical
/// names that the source itself uses.
double layerOneReadingGrade(StoryDraft draft, SourceRecord source) {
  final lowerSource = '${source.title}\n${source.text}'.toLowerCase();
  return fleschKincaidGrade(
    [draft.whyItMatters, for (final item in draft.keyTakeaways) item.text],
    isExempt: (word) =>
        _isLongClinicalTerm(word) &&
        _containsWordInLower(lowerSource, word.toLowerCase()),
  );
}

Iterable<Finding> _checkReadability(StoryDraft draft, SourceRecord source) {
  final grade = layerOneReadingGrade(draft, source);
  return [
    if (grade > maxReadingGrade)
      Finding(
        RuleId.readabilityCeiling,
        'The first layer reads at grade ${grade.toStringAsFixed(1)}. Use '
        'shorter sentences and everyday words to reach grade 9 or lower.',
        field: 'why_it_matters',
      ),
  ];
}

/// Whether [word] is a medicine or cancer name that may be left out of the
/// reading grade.
///
/// The name must have more than three syllables and appear in [sourceText].
/// Long everyday words never qualify.
bool isExemptClinicalTerm(String word, String sourceText) {
  if (!_isLongClinicalTerm(word)) return false;
  return _containsWordInLower(sourceText.toLowerCase(), word.toLowerCase());
}

bool _isLongClinicalTerm(String word) {
  if (!isMedicineName(word) && !_clinicalName.hasMatch(word)) return false;
  return countSyllables(word) > 3;
}

bool _isAsciiLetter(int codeUnit) =>
    (codeUnit >= 0x41 && codeUnit <= 0x5a) ||
    (codeUnit >= 0x61 && codeUnit <= 0x7a);

bool _containsWordInLower(String lowerSource, String lowerWord) {
  if (lowerWord.isEmpty) return false;
  var start = 0;
  while (true) {
    final index = lowerSource.indexOf(lowerWord, start);
    if (index < 0) return false;
    final beforeOk =
        index == 0 || !_isAsciiLetter(lowerSource.codeUnitAt(index - 1));
    final end = index + lowerWord.length;
    final afterOk =
        end == lowerSource.length ||
        !_isAsciiLetter(lowerSource.codeUnitAt(end));
    if (beforeOk && afterOk) return true;
    start = index + 1;
  }
}

/// Whether [word] ends like the generic name of a cancer medicine,
/// including a four-letter biologic suffix such as `-tgvs`.
bool isMedicineName(String word) {
  final stem = word.replaceFirst(_biologicSuffix, '');
  return stem.length >= 7 && _medicineSuffix.hasMatch(stem);
}

final _biologicSuffix = RegExp(
  r'(?!-(?:free|like|only|safe|wide|long|term|line|part|base|test|care|'
  r'dose|drug|cell)$)-[A-Za-z]{4}$',
  caseSensitive: false,
);

final _medicineSuffix = RegExp(
  r'(?:mab|tinib|afenib|rafine|metinib|ciclib|parib|zomib|lisib|rasib|degib|'
  r'sertib|denib|nib|platin|taxel|rubicin|leucel|tecan|poside|abine|setron|'
  r'pitant|lutamide|terone|relin|relix|limus|oxifene|estrant|strogen|trozole|'
  r'apine|oxetine|domide|trexate|trexed|clax|mustine|fosfamide|zolomide|'
  r'mycin|dronate|asone|isolone|steride|thecin|tansine|vedotin|xaban|'
  r'prodyl|statin|fusp|tamig|(?<!\bint)(?<!\bp)ercept|cicept|tacept|grastim|'
  r'gramostim|plestim|poetin|reotide|dotatate|tetraxetan|aluronidase|'
  r'asparaginase|aspargase|rasburicase|vorinidase|glucarpidase)$',
  caseSensitive: false,
);

final _clinicalName = RegExp(
  '^(?:chemo|immuno|radio|brachy|chemoradio|cryo)therap|'
  'ha?ematolog|leuka?emi|lymphoma|myeloma|melanoma|carcinoma|sarcoma|'
  'glioblastoma|mesothelioma|neuroblastoma|retinoblastoma|colorectal|'
  'gastrointestinal|esophageal|oesophageal|endometrial|gyn(?:a)?ecolog|'
  'mastectomy|lumpectomy|prostatectomy|cystectomy|colonoscopy|mammogra|'
  'neuropathy|neutropeni|an(?:a)?emia|metasta',
  caseSensitive: false,
);

Iterable<Finding> _checkJargon(StoryDraft draft) sync* {
  final explained = <String>{
    ...familiarAbbreviations,
    for (final item in draft.glossary) ..._abbreviationsIn(item.term),
  };
  final layerOne = {
    'headline': draft.headline,
    'why_it_matters': draft.whyItMatters,
    for (final (index, item) in draft.keyTakeaways.indexed) ...{
      'key_takeaways[$index].label': item.label,
      'key_takeaways[$index].text': item.text,
    },
  };
  for (final MapEntry(key: field, value: text) in layerOne.entries) {
    for (final match in _token.allMatches(text)) {
      for (final abbreviation in _abbreviationsIn(match[0]!)) {
        if (explained.contains(abbreviation)) continue;
        explained.add(abbreviation);
        final before = text.substring(0, match.start);
        final after = text.substring(match.end);
        final hasLongForm =
            _openingAfterWords.hasMatch(before) && after.startsWith(')');
        if (hasLongForm || _meaningInParentheses.hasMatch(after)) continue;
        yield Finding(
          RuleId.unexplainedJargonInLayerOne,
          'Spell this out at first use, explain it in the glossary, or use '
          'plain words.',
          field: field,
          excerpt: match[0],
        );
      }
    }
  }
}

final _token = RegExp('[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*');
final _openingAfterWords = RegExp(r'[a-z]{2,}[a-z-]* \($');
final _meaningInParentheses = RegExp(r'^ \([a-z][^)]*[a-z]{2,}[^)]*\)');
final _capitals = RegExp('[A-Z]');
final _capitalThenDigit = RegExp('[A-Z][0-9]');

/// The parts of [text] that read as abbreviations, such as `PFS` or `HER2`.
Iterable<String> _abbreviationsIn(String text) => [
  for (final match in _token.allMatches(text))
    if (match[0]!.split('-').any(_isAbbreviation)) match[0]!,
];

bool _isAbbreviation(String part) =>
    _capitals.allMatches(part).length >= 2 || _capitalThenDigit.hasMatch(part);
