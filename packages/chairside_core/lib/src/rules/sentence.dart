import 'endpoints.dart';
import 'findings.dart';
import 'grounding.dart';
import 'language.dart';
import 'numbers.dart';
import 'parsed_context.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// Checks one [sentence] of a story against its [source].
///
/// The rules about words, numbers, outcomes, comparisons, and survival take
/// part. Rules that need a whole card, such as the ones about its length or
/// its limits, do not.
List<Finding> checkSentence(String sentence, SourceRecord source) {
  const field = 'sentence';
  final draft = StoryDraft(
    badge: '',
    headline: '',
    whyItMatters: sentence,
    keyTakeaways: const [],
    howItWorks: '',
    whatsMissing: '',
    glossary: const [],
    sourceUrl: source.url,
  );
  final context = ParsedDraftContext.of(draft, source);
  return [
    ...checkLanguageWithSentences(
      sentence,
      field: field,
      sentences: context.allFieldSentences['why_it_matters']!,
    ),
    for (final Finding(:rule, :message, :excerpt) in [
      ...checkNumbersWithContext(context),
      ...checkEndpointsWithContext(context),
      ...checkGroundingWithContext(draft, source, context),
    ])
      Finding(rule, message, field: field, excerpt: excerpt),
  ];
}
