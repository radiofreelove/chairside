import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

void main() {
  final today = CalendarDate(2026, 12, 15);

  group('window', () {
    test('is 30 days for most items', () {
      expect(freshnessWindowDays(stage: EvidenceStage.phase3Trial), 30);
      expect(freshnessWindowDays(title: 'A randomized trial'), 30);
      expect(
        freshnessWindowDays(
          stage: EvidenceStage.regulatoryDecision,
          title: 'Guideline-concordant approval',
        ),
        30,
      );
    });

    test('is 90 days for guidelines and systematic reviews', () {
      expect(freshnessWindowDays(stage: EvidenceStage.clinicalGuideline), 90);
      expect(freshnessWindowDays(stage: EvidenceStage.systematicReview), 90);
      expect(freshnessWindowDays(title: 'Exercise: a Cochrane review'), 90);
      expect(freshnessWindowDays(title: 'A meta-analysis of 12 trials'), 90);
      expect(
        freshnessWindowDays(
          publisher: 'Cochrane Database of Systematic Reviews',
        ),
        90,
      );
      expect(freshnessWindowDays(title: 'Updated practice guideline'), 90);
    });
  });

  group('isFresh', () {
    bool fresh(CalendarDate date, int window) =>
        isFresh(publishedOn: date, today: today, windowDays: window);

    test('accepts items up to the window, including today', () {
      expect(fresh(today, 30), isTrue);
      expect(fresh(today.addDays(-30), 30), isTrue);
      expect(fresh(today.addDays(-90), 90), isTrue);
    });

    test('rejects items past the window', () {
      expect(fresh(today.addDays(-31), 30), isFalse);
      expect(fresh(today.addDays(-91), 90), isFalse);
    });

    test('allows one day in the future for time zones, not two', () {
      expect(fresh(today.addDays(1), 30), isTrue);
      expect(fresh(today.addDays(2), 30), isFalse);
    });
  });
}
