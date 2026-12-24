import 'findings.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// Checks that the story tells readers about a harm, a limit, or an open
/// question.
///
/// When the source itself names one, a takeaway must carry it, so that it is
/// on the first layer. Otherwise the second layer is enough.
List<Finding> checkBalance(StoryDraft draft, SourceRecord source) {
  final inTakeaways = draft.keyTakeaways.any(
    (item) => namesHarmOrLimit(item.text),
  );
  if (inTakeaways) return const [];
  if (namesHarmOrLimit(source.text)) {
    return const [
      Finding(
        RuleId.missingHarmsOrLimits,
        'At least one takeaway must state a side effect, a limit, or an open '
        'question that the source reports.',
        field: 'key_takeaways',
      ),
    ];
  }
  return [
    if (!namesHarmOrLimit(draft.whatsMissing))
      const Finding(
        RuleId.missingHarmsOrLimits,
        'Say which side effects or limits the source reports, or that it does '
        'not report them.',
        field: 'whats_missing',
      ),
  ];
}

/// Whether [text] states a side effect, a limit, or something unknown.
bool namesHarmOrLimit(String text) =>
    _limitTerms.hasMatch(text) || _commonHarm.hasMatch(text);

final _limitTerms = RegExp(
  r'\b(?:not yet|unknown|(?<!non-)small(?!-? ?cell\b)|only|limit\w*|'
  r'early(?!(?:-stage)? (?:[\w-]+ ){0,2}?(?:cancers?|carcinomas?|tumou?rs?|'
  r'disease|melanomas?|lymphomas?|leuka?emias?|myelomas?|sarcomas?|breast|'
  r'lung|colon|colorectal|rectal|prostate|ovarian|bladder|kidney|gastric|'
  r'liver|pancreatic)\b)|however|did not|does not|'
  r"do not|may not|uncertain\w*|still|more research|follow-up|cannot|can't|"
  r'not clear|whether|remain\w*|side effects?\w*|adverse|toxicity|bias|'
  r'warns? of|harms?|fatal|treatment-related deaths?|died of|'
  r'life-threatening|hospitali[sz]\w+|grade [3-5]|'
  r'stopped (?:\w+ ){0,3}?because of|'
  r'discontinu\w+ (?:\w+ ){0,3}?(?:due to|because of)|'
  r'(?:liver|kidney|lung|heart|nerve|eye) (?:injury|damage|failure|'
  r'problems?))\b',
  caseSensitive: false,
);

const _symptoms =
    r'(?:sleepiness|drowsiness|fatigue|tiredness|nausea|vomiting|'
    r'diarrh?o?ea|constipation|rash|fever|infections?|bleeding|neuropathy|'
    r'numbness|neutropenia|an(?:a)?emia|headaches?|dizziness|pain|swelling|'
    r'weight gain|weight loss|high blood pressure|hot flashes|'
    r'(?:muscle|joint)(?: and (?:muscle|joint))? problems?)';

/// A symptom that occurred, became more frequent, or grew worse.
final _commonHarm = RegExp(
  '\\b$_symptoms\\b(?:[^.]*'
  r'\b(?:more (?:common|often|likely|frequent)|higher|increased|worse)\b|'
  r' (?:occurred|happened|affected|developed|appeared|'
  r'was (?:reported|seen|observed))\b)|'
  r'(?<!\b(?:no|without|less|fewer|free of) )'
  r'\b(?:had|developed|experienced|reported) '
  '(?:(?:grade \\d+|serious|severe) )?$_symptoms\\b',
  caseSensitive: false,
);
