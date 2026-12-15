/// Step 7: the fact check. The model maps claims to source quotes; code
/// confirms each quote is really in the source.
library;

import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:chairside_rules/chairside_rules.dart';

import 'candidate_record.dart';
import 'envelope.dart';
import 'json_reading.dart';
import 'prompts.dart';

/// Fact-check requests: room for a long claim list and some thinking.
const factCheckMaxOutputTokens = 4096;

/// The fields a claim can come from.
const _claimFields = [
  'headline',
  'why_it_matters',
  'layer_two_body',
  'study_context',
];

/// The schema the fact-check answer must follow.
Map<String, Object?> factCheckSchema() => {
  'type': 'object',
  'properties': {
    'claims': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'field': {'type': 'string', 'enum': _claimFields},
          'claim': {'type': 'string'},
          'source_quote': {'type': 'string'},
          'supported': {'type': 'boolean'},
        },
        'required': ['field', 'claim', 'source_quote', 'supported'],
        'additionalProperties': false,
      },
    },
  },
  'required': ['claims'],
  'additionalProperties': false,
};

/// One claim and what the check found.
final class CheckedClaim {
  const CheckedClaim({
    required this.field,
    required this.claim,
    required this.sourceQuote,
    required this.modelSupported,
    required this.quoteFound,
  });

  final String field;
  final String claim;
  final String sourceQuote;

  /// The model's own judgment.
  final bool modelSupported;

  /// Whether code found the quote in the source text.
  final bool quoteFound;

  /// Shown to the editor when the model doubts the claim or its quote is
  /// not really in the source.
  bool get flagged => !modelSupported || !quoteFound;

  Map<String, Object?> toJson() => {
    'field': field,
    'claim': claim,
    'source_quote': sourceQuote,
    'model_supported': modelSupported,
    'quote_found': quoteFound,
    'flagged': flagged,
  };
}

/// The result of one fact check.
final class FactCheck {
  const FactCheck(this.claims);

  final List<CheckedClaim> claims;

  int get flags => claims.where((c) => c.flagged).length;

  List<Map<String, Object?>> toJson() => [
    for (final claim in claims) claim.toJson(),
  ];
}

/// The shortest quote that counts. Shorter fragments match by chance.
const minQuoteCharacters = 8;

String _normalize(String text) => unescapeXml(text)
    .replaceAll(
      RegExp('[${String.fromCharCode(0x2018)}${String.fromCharCode(0x2019)}]'),
      "'",
    )
    .replaceAll(
      RegExp('[${String.fromCharCode(0x201C)}${String.fromCharCode(0x201D)}]'),
      '"',
    )
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim()
    .toLowerCase();

/// Whether [quote] appears in [source], ignoring case, spacing and the XML
/// escapes the model saw.
bool quoteInSource(String quote, String source) {
  final needle = _normalize(quote);
  return needle.length >= minQuoteCharacters &&
      _normalize(source).contains(needle);
}

/// Reads the model's answer and checks every quote against [source].
FactCheck parseFactCheck(String text, SourceRecord source) {
  final json = decodeObject(text);
  final grounding = source.groundingText;
  return FactCheck([
    for (final claim in readObjects(json, 'claims'))
      () {
        final field = readText(claim, 'field');
        if (!_claimFields.contains(field)) {
          throw FormatException('Unknown claim field $field');
        }
        final quote = readOptionalText(claim, 'source_quote');
        return CheckedClaim(
          field: field,
          claim: readText(claim, 'claim'),
          sourceQuote: quote,
          modelSupported: readBool(claim, 'supported'),
          quoteFound: quoteInSource(quote, grounding),
        );
      }(),
  ]);
}

String _draftBlock(Draft draft) {
  String line(String name, String value) =>
      '<$name>${escapeXml(value)}</$name>\n';
  return '<draft_under_review>\n'
      '${line('headline', draft.headline)}'
      '${line('why_it_matters', draft.whyItMatters)}'
      '${line('layer_two_body', draft.layerTwoBody)}'
      '${line('study_context', draft.studyContext)}'
      '</draft_under_review>';
}

/// The batch request for one fact check.
GenerateRequest factCheckRequest(
  PromptFile prompt,
  CandidateRecord record,
  Draft draft,
) => GenerateRequest(
  systemInstruction: prompt.text,
  prompt:
      'Check this draft against its source.\n\n'
      '${candidateEnvelope(record)}\n\n${_draftBlock(draft)}',
  maxOutputTokens: factCheckMaxOutputTokens,
  responseJsonSchema: prompt.schema,
  thinkingLevel: ThinkingLevel.low,
);
