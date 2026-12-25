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
    this.mentions,
  });

  /// Parses [sentence], which must already be normalized.
  factory ParsedSentence.of(String sentence) {
    final quantities = parseQuantities(sentence);
    final mentions = quantities.isEmpty ? null : endpointMentions(sentence);
    return ParsedSentence(
      text: sentence,
      quantities: quantities,
      attributedEndpoints: attributeEndpointsForQuantities(
        sentence,
        quantities,
        mentions: mentions,
      ),
      mentions: mentions,
    );
  }

  /// The normalized sentence text.
  final String text;

  /// Every quantity parsed from [text].
  final List<Quantity> quantities;

  /// Every quantity in [text] linked to its outcomes.
  final List<AttributedQuantity> attributedEndpoints;

  /// Precomputed endpoint mentions for [text] when [quantities] is non-empty,
  /// or null when not yet scanned.
  final List<EndpointMention>? mentions;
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
    this.sourceBodySentences = const [],
    this.sourceBodyMentions = const [],
  });

  /// Parses [draft] and [source] once for a single validation pass.
  factory ParsedDraftContext.of(StoryDraft draft, SourceRecord source) {
    final bodyText = '${source.title}\n${source.text}';
    final sourceBodySentences = clinicalSentences(bodyText);
    final metadataText = source.groundingText.substring(bodyText.length + 1);
    final sourceMetadataSentences = clinicalSentences(metadataText);
    final sourceSentences = [
      ...sourceBodySentences,
      ...sourceMetadataSentences,
    ];
    final sourceQuantities = [
      for (final sentence in sourceSentences) parseQuantities(sentence),
    ];
    final sourceBodyMentions = [
      for (var i = 0; i < sourceBodySentences.length; i++)
        sourceQuantities[i].isEmpty
            ? null
            : endpointMentions(sourceBodySentences[i]),
    ];
    final sourceNumbers = sourceNumbersFromParsed(
      sourceSentences,
      sourceQuantities,
    );
    final sourceOutcomes = sourceOutcomesFromParsed(
      sourceSentences,
      sourceQuantities,
      sentenceMentions: sourceBodyMentions,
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
      sourceBodySentences: sourceBodySentences,
      sourceBodyMentions: sourceBodyMentions,
      sourceNumbers: sourceNumbers,
      sourceOutcomes: sourceOutcomes,
      allFieldSentences: allFieldSentences,
      claimSentences: claimSentences,
    );
  }

  /// Normalized sentences of `source.groundingText`.
  final List<String> sourceSentences;

  /// Normalized sentences of `source.title` and `source.text` only, excluding
  /// `source.registry` and the publication date line.
  final List<String> sourceBodySentences;

  /// Precomputed endpoint mentions aligned with [sourceBodySentences], with
  /// null entries for body sentences that were not scanned during outcome
  /// attribution.
  final List<List<EndpointMention>?> sourceBodyMentions;

  /// Numbers parsed from [sourceSentences].
  final SourceNumbers sourceNumbers;

  /// Outcome sets keyed by quantity key, parsed from [sourceSentences].
  final Map<String, Set<Endpoint>> sourceOutcomes;

  /// Normalized sentences for every field in `draft.allFields`.
  final Map<String, List<String>> allFieldSentences;

  /// Parsed sentences for every field in `draft.claimFields`.
  final Map<String, List<ParsedSentence>> claimSentences;
}
