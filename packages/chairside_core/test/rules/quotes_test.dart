import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/rule_sources.dart';

AuditedClaim claim(
  String quote, {
  ClaimCategory category = ClaimCategory.sourceClaim,
  bool supported = true,
}) => AuditedClaim(
  field: 'headline',
  category: category,
  claim: 'A claim',
  sourceQuote: quote,
  supported: supported,
);

void main() {
  group('isVerbatimQuote', () {
    const source =
        'Median survival was 19·2 months\u2014a \u201cclear\u201d gain '
        '(P<0.001).\n  Women\u2019s results were  similar.';

    void found(String quote) =>
        expect(isVerbatimQuote(quote, source), isTrue, reason: quote);
    void absent(String quote) =>
        expect(isVerbatimQuote(quote, source), isFalse, reason: quote);

    test('finds a contiguous passage in any typography', () {
      found('Median survival was 19·2 months');
      found('Median survival was 19.2 months');
      found('19.2 months-a "clear" gain');
      found("Women's results were similar.");
      found('gain (P&lt;0.001). Women&#8217;s results');
      found('P<0.001');
    });

    test('refuses a paraphrase, a splice, or a change of number', () {
      absent('Median survival was 19.3 months');
      absent('Median survival ... similar');
      absent('Median survival\u2026similar');
      absent('survival was about 19.2 months');
      absent('Median survival was similar');
      absent('median SURVIVAL was 19.2 months');
    });

    test('refuses quotes that prove nothing', () {
      absent('');
      absent('   ');
      absent('was');
      absent('edian survival was');
      absent('survival was 19.2 mon');
      absent('9.2 months');
    });
  });

  test('every source claim needs a matching quote', () {
    expect(
      checkVerbatimQuotes([
        claim('604 adults received zelvorafine'),
        claim('hazard ratio for death, 0.78'),
      ], lungTrial),
      isEmpty,
    );
    final findings = checkVerbatimQuotes([
      claim('604 adults received zelvorafine'),
      claim('605 adults received zelvorafine'),
      claim(''),
    ], lungTrial);
    expect(findings, hasLength(2));
    expect(findings.first.rule, RuleId.verbatimQuoteUnmatched);
  });

  test('other categories may leave the quote empty but may not invent one', () {
    expect(
      checkVerbatimQuotes([
        claim('', category: ClaimCategory.caveatOrAbsence),
        claim('', category: ClaimCategory.careTeamReminder),
        claim('', category: ClaimCategory.plainDefinition),
      ], lungTrial),
      isEmpty,
    );
    expect(
      checkVerbatimQuotes([
        claim('not in the source', category: ClaimCategory.caveatOrAbsence),
      ], lungTrial),
      hasLength(1),
    );
  });
}
