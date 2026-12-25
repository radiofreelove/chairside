import 'balance.dart';
import 'endpoints.dart';
import 'findings.dart';
import 'grounding.dart';
import 'language.dart';
import 'limits.dart';
import 'numbers.dart';
import 'parsed_context.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// Runs every rule that a draft can break against its [source].
///
/// An empty list means that the draft may go on to the independent auditors.
List<Finding> checkDraft(StoryDraft draft, SourceRecord source) =>
    checkDraftWithContext(draft, source, ParsedDraftContext.of(draft, source));

/// Runs every draft rule using a pre-parsed call-scoped [context].
List<Finding> checkDraftWithContext(
  StoryDraft draft,
  SourceRecord source,
  ParsedDraftContext context,
) => [
  ...checkLimitsWithContext(draft, source, context),
  for (final MapEntry(key: field, value: text) in draft.allFields.entries)
    ...checkLanguageWithSentences(
      text,
      field: field,
      sentences: context.allFieldSentences[field]!,
    ),
  ...checkHeadlineShape(draft.headline),
  ...checkNumbersWithContext(context),
  ...checkEndpointsWithContext(context),
  ...checkGroundingWithContext(draft, source, context),
  ...checkBalance(draft, source),
];
