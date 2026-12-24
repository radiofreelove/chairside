import 'package:meta/meta.dart';

import 'findings.dart';
import 'source_record.dart';
import 'text.dart';

/// What kind of statement an auditor found in a story.
enum ClaimCategory {
  /// A fact about the study, medicine, people, or result.
  sourceClaim('source_claim'),

  /// A statement that something is unknown or was not reported.
  caveatOrAbsence('caveat_or_absence'),

  /// A suggestion to ask a care team.
  careTeamReminder('care_team_reminder'),

  /// A general explanation of a word or a kind of treatment.
  plainDefinition('plain_definition');

  const ClaimCategory(this.wire);

  /// The value the auditor returns.
  final String wire;

  /// Finds the category for [wire], or null when there is none.
  static ClaimCategory? tryParse(String wire) {
    for (final category in values) {
      if (category.wire == wire) return category;
    }
    return null;
  }
}

/// One claim that the quote auditor checked.
@immutable
final class AuditedClaim {
  /// Creates an audited claim.
  const AuditedClaim({
    required this.field,
    required this.category,
    required this.claim,
    required this.sourceQuote,
    required this.supported,
  });

  /// The story field that makes the claim.
  final String field;

  /// The kind of statement.
  final ClaimCategory category;

  /// The claim in a few words.
  final String claim;

  /// The passage that proves it, copied from the source.
  final String sourceQuote;

  /// Whether the auditor judged that the passage proves the whole claim.
  final bool supported;

  /// The stored form.
  Map<String, Object?> toJson() => {
    'field': field,
    'category': category.wire,
    'claim': claim,
    'source_quote': sourceQuote,
    'supported': supported,
  };
}

/// Checks that every quote the auditor gave is in the source, word for word.
///
/// A model can claim that a quote exists. This check does not take its word.
List<Finding> checkVerbatimQuotes(
  List<AuditedClaim> claims,
  SourceRecord source,
) {
  final text = _quotable(
    [
      source.groundingText,
      '${source.publishedOn}',
      if (source.publisher.isNotEmpty) source.publisher,
    ].join('\n'),
  );
  return [
    for (final claim in claims)
      if (claim.category == ClaimCategory.sourceClaim ||
          claim.sourceQuote.trim().isNotEmpty)
        if (!_contains(text, claim.sourceQuote))
          Finding(
            RuleId.verbatimQuoteUnmatched,
            'The auditor could not back this claim with words from the source.',
            field: claim.field,
            excerpt: claim.sourceQuote,
          ),
  ];
}

/// Whether [quote] is one unbroken passage of [source].
///
/// Spaces, dashes, quotation marks, decimal points, and XML escapes are
/// unified first. Letters, digits, and case must match exactly. A passage
/// shorter than two words proves nothing unless it holds a number.
bool isVerbatimQuote(String quote, String source) =>
    _contains(_quotable(source), quote);

bool _contains(String text, String quote) {
  final passage = _quotable(quote);
  final hasNumber = RegExp(r'\d').hasMatch(passage);
  if (countWords(passage) < (hasNumber ? 1 : 2)) return false;
  return RegExp(
    '(?<![A-Za-z0-9.])${RegExp.escape(passage)}(?![A-Za-z0-9]|\\.\\d)',
  ).hasMatch(text);
}

String _quotable(String raw) {
  var text = raw.replaceAllMapped(_escape, (match) {
    final name = match[1]!;
    if (name.startsWith('#x') || name.startsWith('#X')) {
      return String.fromCharCode(int.parse(name.substring(2), radix: 16));
    }
    if (name.startsWith('#')) {
      return String.fromCharCode(int.parse(name.substring(1)));
    }
    return const {
      'lt': '<',
      'gt': '>',
      'amp': '&',
      'quot': '"',
      'apos': "'",
      'nbsp': ' ',
    }[name]!;
  });
  text = visibleText(text);
  for (final (pattern, replacement) in _sameGlyph) {
    text = text.replaceAll(pattern, replacement);
  }
  return text.trim();
}

final _escape = RegExp(
  '&(lt|gt|amp|quot|apos|nbsp|#x[0-9a-fA-F]{1,5}|#[0-9]{1,6});',
);

final _sameGlyph = [
  (RegExp(r'\s+'), ' '),
  (RegExp('(?<=\\d)[\u00b7\u2027\u2219](?=\\d)'), '.'),
  (RegExp('[\u2010-\u2015\u2212]'), '-'),
  (RegExp('[\u2018-\u201b\u2032]'), "'"),
  (RegExp('[\u201c-\u201f\u2033]'), '"'),
];
