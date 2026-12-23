import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/records.dart';

void main() {
  final source = record(
    title: 'Zelvorafine after surgery for colon cancer',
    text:
        'In this randomized trial, 612 adults with colon cancer took '
        'zelvorafine or a placebo after surgery. Disease-free survival at 3 '
        'years was 81% with zelvorafine and 74% with placebo (hazard ratio, '
        '0.70; P=0.01). Overall survival data were immature.',
  );

  List<RuleId> rulesFor(String sentence) => [
    for (final finding in checkSentence(sentence, source)) finding.rule,
  ];

  test('has nothing against a sentence that fits its source', () {
    expect(
      rulesFor(
        'After 3 years, 81% of people who took zelvorafine were alive and '
        'free of cancer, compared with 74% of people who took a placebo.',
      ),
      isEmpty,
    );
  });

  test('names the rule that a sentence breaks', () {
    for (final (sentence, rule) in [
      ('This breakthrough changes care.', RuleId.hypeBreakthrough),
      (
        'People lived longer with zelvorafine.',
        RuleId.survivalClaimUnsupported,
      ),
      (
        'After 3 years, 84% of people were free of cancer.',
        RuleId.numberNotInSource,
      ),
      ('It helped 30% of people.', RuleId.hrComplementFraming),
      (
        'It lowered the risk that the cancer came back by 30%.',
        RuleId.absoluteMeasureMissing,
      ),
      (
        'It worked better than chemotherapy for colon cancer.',
        RuleId.comparatorNotInSource,
      ),
    ]) {
      expect(rulesFor(sentence), contains(rule), reason: sentence);
    }
  });

  test('says nothing about the rest of a card', () {
    final findings = checkSentence('This breakthrough changes care.', source);
    expect(findings.map((finding) => finding.rule), [RuleId.hypeBreakthrough]);
    expect(findings.single.field, 'sentence');
    expect(findings.single.excerpt, 'breakthrough');
  });
}
