import 'endpoints.dart';
import 'findings.dart';
import 'grounding.dart';
import 'language.dart';
import 'numbers.dart';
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
  return [
    ...checkLanguage(sentence, field: field),
    for (final Finding(:rule, :message, :excerpt) in [
      ...checkNumbers(draft, source),
      ...checkEndpoints(draft, source),
      ...checkGrounding(draft, source),
    ])
      Finding(rule, message, field: field, excerpt: excerpt),
  ];
}
