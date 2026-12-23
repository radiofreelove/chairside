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
    (item) => _signalLabel.hasMatch(item.label) || namesHarmOrLimit(item.text),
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
  r'\b(?:not yet|unknown|small|only|limit\w*|early|however|did not|may not|'
  r"uncertain\w*|still|more research|follow-up|cannot|can't|not clear|whether|"
  r'remain\w*|side effects?\w*|adverse|toxicity)\b',
  caseSensitive: false,
);

/// A symptom that became more frequent or worse.
final _commonHarm = RegExp(
  r'\b(?:sleepiness|drowsiness|fatigue|tiredness|nausea|vomiting|diarrh?o?ea|'
  r'constipation|rash|fever|infections?|bleeding|neuropathy|numbness|'
  r'neutropenia|an(?:a)?emia|headaches?|dizziness|pain|swelling|weight gain|'
  r'weight loss|high blood pressure|hot flashes)\b[^.]*'
  r'\b(?:more (?:common|often|likely|frequent)|higher|increased|worse)\b',
  caseSensitive: false,
);

final _signalLabel = RegExp(
  r'\b(?:catch|side effects?|limits?|unknowns?|questions?|downsides?|caveats?|'
  r'risks?|harms?|safety|cautions?|not known|watch for|trade-?offs?)\b',
  caseSensitive: false,
);
