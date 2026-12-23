import 'balance.dart';
import 'endpoints.dart';
import 'findings.dart';
import 'grounding.dart';
import 'language.dart';
import 'limits.dart';
import 'numbers.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// Runs every rule that a draft can break against its [source].
///
/// An empty list means that the draft may go on to the independent auditors.
List<Finding> checkDraft(StoryDraft draft, SourceRecord source) => [
  ...checkLimits(draft, source),
  for (final MapEntry(key: field, value: text) in draft.allFields.entries)
    ...checkLanguage(text, field: field),
  ...checkHeadlineShape(draft.headline),
  ...checkNumbers(draft, source),
  ...checkEndpoints(draft, source),
  ...checkGrounding(draft, source),
  ...checkBalance(draft, source),
];
