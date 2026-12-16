// The live check and the source highlights the review screen draws.
import 'package:chairside_editor/src/review/live_check.dart';
import 'package:chairside_editor/src/review/marks.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';

void main() {
  group('assessEdit', () {
    test('the stored draft passes, as the pipeline found', () {
      final draft = draftDetail();
      final assessment = assessEdit(draft, draft.stored)!;
      expect(assessment.findings, isEmpty);
      expect(assessment.passes, isTrue);
      expect(assessment.finalScores.composite, 84);
    });

    test('a banned word is found as it is typed', () {
      final draft = draftDetail();
      final edit = draft.stored.copyWith(
        headline: 'A cure for lung cancer that has spread.',
      );
      final assessment = assessEdit(draft, edit)!;
      expect(assessment.passes, isFalse);
      expect(
        assessment.findings.map((f) => (f.rule, f.field)),
        contains((RuleId.cure, 'headline')),
      );
    });

    test('a number the source does not hold is found', () {
      final draft = draftDetail();
      final edit = draft.stored.copyWith(
        whyItMatters: lungWhy.replaceFirst('14.2', '16.2'),
      );
      final findings = assessEdit(draft, edit)!.findings;
      expect(
        findings.map((f) => (f.rule, f.field)),
        contains((RuleId.numberNotInSource, 'why_it_matters')),
      );
    });

    test('the model\'s scores still cap the code\'s', () {
      final draft = draftDetail();
      final assessment = assessEdit(draft, draft.stored)!;
      expect(assessment.modelScores, isNotNull);
      expect(
        assessment.finalScores.evidenceStage,
        lessThanOrEqualTo(assessment.codeScores.evidenceStage),
      );
    });

    test('nothing can be checked once the source text is purged', () {
      final draft = draftDetail(publicText: null);
      expect(assessEdit(draft, draft.stored), isNull);
    });
  });

  group('counts and labels', () {
    test('countLabel', () {
      expect(
        countLabel(DraftField.headline, lungHeadline),
        '14 of 24 words, 1 of 1 sentence',
      );
      expect(countLabel(DraftField.badge, 'Phase 3 trial'), '3 of 12 words');
    });

    test('overLimit', () {
      expect(overLimit(DraftField.headline, lungHeadline), isFalse);
      expect(
        overLimit(DraftField.headline, 'One sentence. Two sentences.'),
        isTrue,
      );
    });

    test('findingsByField keeps field order as found', () {
      const findings = [
        Finding(RuleId.cure, 'headline', 'a'),
        Finding(RuleId.cure, 'why_it_matters', 'b'),
        Finding(RuleId.cure, 'headline', 'c'),
      ];
      final grouped = findingsByField(findings);
      expect(grouped.keys, ['headline', 'why_it_matters']);
      expect(grouped['headline']!.map((f) => f.message), ['a', 'c']);
      expect(fieldLabel('layer_two_body'), 'More detail');
      expect(fieldLabel('something_else'), 'something_else');
    });
  });

  group('marks', () {
    final facts = SourceFacts.of(lungSource);

    test('numbers the source holds are found', () {
      final marks = marksIn(lungWhy, facts);
      final numbers = marks.where((m) => m.kind == MarkKind.number);
      expect(numbers.map((m) => m.text), containsAll(['14.2', '9.8']));
      expect(numbers.every((m) => m.found), isTrue);
      for (final mark in marks) {
        expect(lungWhy.substring(mark.start, mark.end), mark.text);
      }
    });

    test('a number the source does not hold is not found', () {
      final text = lungWhy.replaceFirst('14.2', '16.2');
      final mark = marksIn(
        text,
        facts,
      ).firstWhere((m) => m.kind == MarkKind.number && m.text == '16.2');
      expect(mark.found, isFalse);
    });

    test('endpoints are marked by family', () {
      final marks = marksIn(lungContext, facts);
      final endpoint = marks.firstWhere((m) => m.kind == MarkKind.endpoint);
      expect(endpoint.text.toLowerCase(), 'overall survival');
      expect(endpoint.found, isTrue);
      expect(endpoint.focus.label, 'overall survival');
    });

    test('a number focus highlights the same value in the source', () {
      final mark = marksIn(lungWhy, facts).firstWhere((m) => m.text == '14.2');
      final ranges = mark.focus.rangesIn(lungSource);
      expect(ranges, isNotEmpty);
      final (start, end) = ranges.first;
      expect(lungSource.substring(start, end), '14.2');
      expect(mark.focus.label, 'the number 14.2');
    });

    test('a quote focus ignores case', () {
      const focus = QuoteFocus('  median progression-free survival ');
      final ranges = focus.rangesIn(lungSource);
      expect(ranges, hasLength(1));
      expect(focus.label, 'the quote "median progression-free survival"');
    });

    test('inline marks never overlap', () {
      final marks = inlineMarks(marksIn(lungWhy, facts));
      for (var i = 1; i < marks.length; i++) {
        expect(marks[i].start, greaterThanOrEqualTo(marks[i - 1].end));
      }
      expect(marks.any((m) => m.kind == MarkKind.comparator), isFalse);
    });
  });
}
