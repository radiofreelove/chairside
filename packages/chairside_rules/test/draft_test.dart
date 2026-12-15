// Reads fixture files, so it runs on the Dart VM only; every other rules
// test also runs compiled to JavaScript in CI, as the Editor runs the rules.
@TestOn('vm')
library;

import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

List<RuleId> _rules(List<Finding> findings) => [
  for (final f in findings) f.rule,
];

void main() {
  test('the reference lung draft passes every rule', () {
    expect(validateDraft(lungFullDraft, lungRecord), isEmpty);
  });

  test('glossary entries follow the language rules', () {
    final draft = lungFullDraft.copyWith(
      glossary: [GlossaryEntry(term: 'Cure', definition: 'A miracle.')],
    );
    final findings = validateDraft(draft, lungRecord);
    expect(_rules(findings), [RuleId.cure, RuleId.miracle]);
    expect(
      [for (final f in findings) f.field],
      ['glossary.term', 'glossary.definition'],
    );
  });

  group('primary source URL', () {
    test('must be https and equal the source URL exactly', () {
      expect(checkPrimarySourceUrl(lungUrl, lungUrl), isEmpty);
      expect(
        _rules(
          checkPrimarySourceUrl('http://example.org/a', 'http://example.org/a'),
        ),
        [RuleId.sourceUrlHttps],
      );
      expect(_rules(checkPrimarySourceUrl('$lungUrl/', lungUrl)), [
        RuleId.sourceUrlMatches,
      ]);
      expect(_rules(checkPrimarySourceUrl('not a url', lungUrl)), [
        RuleId.sourceUrlHttps,
        RuleId.sourceUrlMatches,
      ]);
    });
  });

  group('correction notes', () {
    test('pass when short and plain', () {
      expect(
        validateCorrectionNote(
          'An earlier version gave the number of hospitals as 50. The correct '
          'number is 60.',
        ),
        isEmpty,
      );
    });

    test('fail when long, empty or against the language rules', () {
      expect(
        _rules(validateCorrectionNote(List.filled(81, 'word').join(' '))),
        [RuleId.wordLimit],
      );
      expect(_rules(validateCorrectionNote('')), [RuleId.requiredField]);
      expect(_rules(validateCorrectionNote('We fixed a miracle typo!')), [
        RuleId.miracle,
        RuleId.exclamationMark,
      ]);
    });

    test('are checked as part of the draft', () {
      final draft = lungFullDraft.copyWith(correctionNote: 'Fixed!');
      expect(_rules(validateDraft(draft, lungRecord)), [
        RuleId.exclamationMark,
      ]);
    });
  });

  group('reader check', () {
    final golden = Edition.fromJsonText(
      File('../chairside_model/test/goldens/edition_full.json')
          .readAsStringSync(),
    );

    test('passes every story in the golden edition', () {
      for (final story in golden.stories) {
        expect(readerCheck(story), isEmpty, reason: story.headline);
      }
    });

    Story copy(Story s, {String? headline, String? correctionNote}) => Story(
      id: s.id,
      cancerTag: s.cancerTag,
      evidenceStage: s.evidenceStage,
      jurisdiction: s.jurisdiction,
      approvalPathway: s.approvalPathway,
      isSupportiveCare: s.isSupportiveCare,
      badge: s.badge,
      headline: headline ?? s.headline,
      whyItMatters: s.whyItMatters,
      layerTwoBody: s.layerTwoBody,
      studyContext: s.studyContext,
      glossary: s.glossary,
      primarySource: s.primarySource,
      correctionNote: correctionNote ?? s.correctionNote,
      updatedAt: s.updatedAt,
    );

    test('fails a story whose headline is two sentences', () {
      final story = copy(golden.stories.first, headline: 'One. Two.');
      expect(_rules(readerCheck(story)), [RuleId.sentenceLimit]);
    });

    test('fails a story with a long correction note', () {
      final story = copy(
        golden.stories.first,
        correctionNote: List.filled(81, 'word').join(' '),
      );
      expect(_rules(readerCheck(story)), [RuleId.wordLimit]);
    });
  });
}
