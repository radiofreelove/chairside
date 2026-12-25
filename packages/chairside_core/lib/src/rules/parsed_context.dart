import 'package:meta/meta.dart';

import 'endpoints.dart';
import 'numbers.dart';
import 'quantities.dart';
import 'source_record.dart';
import 'story_draft.dart';

/// One normalized draft sentence with its parsed quantities and outcomes.
@immutable
final class ParsedSentence {
  /// Creates a parsed sentence.
  const ParsedSentence({
    required this.text,
    required this.quantities,
    required this.attributedEndpoints,
  });

  /// Parses [sentence], which must already be normalized.
  factory ParsedSentence.of(String sentence) {
    final quantities = parseQuantities(sentence);
    return ParsedSentence(
      text: sentence,
      quantities: quantities,
      attributedEndpoints: attributeEndpointsForQuantities(
        sentence,
        quantities,
      ),
    );
  }

  /// The normalized sentence text.
  final String text;

  /// Every quantity parsed from [text].
  final List<Quantity> quantities;

  /// Every quantity in [text] linked to its outcomes.
  final List<AttributedQuantity> attributedEndpoints;
}

/// Call-scoped parsed data shared across editorial rules for one draft check.
///
/// Built once per `checkDraft` or `checkSentence` call and discarded on return.
@immutable
final class ParsedDraftContext {
  /// Creates a parsed draft context.
  const ParsedDraftContext({
    required this.sourceSentences,
    required this.sourceNumbers,
    required this.sourceOutcomes,
    required this.allFieldSentences,
    required this.claimSentences,
  });

  /// Parses [draft] and [source] once for a single validation pass.
  factory ParsedDraftContext.of(StoryDraft draft, SourceRecord source) {
    final sourceSentences = clinicalSentences(source.groundingText);
    final sourceQuantities = [
      for (final sentence in sourceSentences) parseQuantities(sentence),
    ];
    final sourceNumbers = sourceNumbersFromParsed(
      sourceSentences,
      sourceQuantities,
    );
    final sourceOutcomes = sourceOutcomesFromParsed(
      sourceSentences,
      sourceQuantities,
    );
    final allFieldSentences = <String, List<String>>{
      for (final MapEntry(key: field, value: text) in draft.allFields.entries)
        field: text.isEmpty ? const <String>[] : clinicalSentences(text),
    };
    final claimSentences = <String, List<ParsedSentence>>{
      for (final field in draft.claimFields.keys)
        field: [
          for (final sentence in allFieldSentences[field]!)
            ParsedSentence.of(sentence),
        ],
    };
    return ParsedDraftContext(
      sourceSentences: sourceSentences,
      sourceNumbers: sourceNumbers,
      sourceOutcomes: sourceOutcomes,
      allFieldSentences: allFieldSentences,
      claimSentences: claimSentences,
    );
  }

  /// Normalized sentences of `source.groundingText`.
  final List<String> sourceSentences;

  /// Numbers parsed from [sourceSentences].
  final SourceNumbers sourceNumbers;

  /// Outcome sets keyed by quantity key, parsed from [sourceSentences].
  final Map<String, Set<Endpoint>> sourceOutcomes;

  /// Normalized sentences for every field in `draft.allFields`.
  final Map<String, List<String>> allFieldSentences;

  /// Parsed sentences for every field in `draft.claimFields`.
  final Map<String, List<ParsedSentence>> claimSentences;
}
