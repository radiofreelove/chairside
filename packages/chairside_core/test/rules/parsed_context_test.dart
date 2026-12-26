import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_core/src/rules/draft_check.dart';
import 'package:chairside_core/src/rules/parsed_context.dart';
import 'package:test/test.dart';

import '../support/records.dart';
import '../support/repository.dart';

List<({RuleId rule, String message, String? field, String? excerpt})> _snapshot(
  List<Finding> findings,
) => [
  for (final finding in findings)
    (
      rule: finding.rule,
      message: finding.message,
      field: finding.field,
      excerpt: finding.excerpt,
    ),
];

List<Finding> _directCheckDraft(StoryDraft draft, SourceRecord source) => [
  ...checkLimits(draft, source),
  for (final MapEntry(key: field, value: text) in draft.allFields.entries)
    ...checkLanguage(text, field: field),
  ...checkHeadlineShape(draft.headline),
  ...checkNumbers(draft, source),
  ...checkEndpoints(draft, source),
  ...checkGrounding(draft, source),
  ...checkBalance(draft, source),
];

List<Finding> _directCheckSentence(String sentence, SourceRecord source) {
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

String _functionBody(String source, String signature) {
  final start = source.indexOf(signature);
  expect(start, isNonNegative, reason: 'Could not find $signature');
  final openBrace = source.indexOf('{', start);
  expect(openBrace, isNonNegative, reason: 'Could not find { for $signature');
  var depth = 0;
  for (var i = openBrace; i < source.length; i++) {
    final code = source.codeUnitAt(i);
    if (code == 0x7b) depth++; // {
    if (code == 0x7d) {
      depth--; // }
      if (depth == 0) return source.substring(openBrace, i + 1);
    }
  }
  fail('Unclosed brace for $signature');
}

void main() {
  final trialSource = record(
    title: 'Zelvorafine after surgery for colon cancer',
    text:
        'In this randomized 1:1 phase III trial, 612 adults aged 62 years '
        'with stage III colon cancer took zelvorafine or a placebo after '
        'surgery. Median progression-free survival was 19.2 months with '
        'zelvorafine vs 12.4 months with placebo (hazard ratio, 0.70; '
        '95% CI, 0.58 to 0.85; P=0.01). At 3 years, disease-free survival '
        'was 81% with zelvorafine and 74% with placebo. Overall survival '
        'data were immature. Grade 3-4 fatigue occurred in 18% vs 9%.',
  );

  final singleArmSource = record(
    title: 'Single-arm phase II study of telvatinib in melanoma',
    text:
        'In this single-arm phase II trial, 95 patients with melanoma '
        'received telvatinib. Complete response occurred in 24% and '
        'objective response in 48/95 (50.5%). Median overall survival was '
        'not reached. Rash was the most common side effect.',
  );

  group('equivalence with direct rule calls', () {
    test('checkDraft matches direct rule calls on all sample stories', () {
      for (final story in sampleEdition.stories) {
        final draft = StoryDraft.fromStory(story);
        final source = sampleSources[story.id]!;
        expect(
          _snapshot(checkDraft(draft, source)),
          _snapshot(_directCheckDraft(draft, source)),
          reason: story.id,
        );
      }
    });

    test('checkDraft matches direct rule calls on edge-case drafts', () {
      final failingDraft = StoryDraft(
        badge: 'Phase III · Colon cancer',
        headline: 'Breakthrough zelvorafine cures 30% of colon cancer!',
        whyItMatters:
            'People lived 19.2 months on zelvorafine, and risk fell by 30%. '
            'It worked better than chemotherapy and 88% were alive vs 74%.',
        keyTakeaways: const [
          Takeaway(
            label: 'Big win',
            text:
                'Take 100 mg daily after surgery because overall survival '
                'reached 81%.',
          ),
          Takeaway(
            label: 'Half lived',
            text:
                'Half of the people lived at least 19.2 months in this trial.',
          ),
        ],
        howItWorks:
            'In this trial, 612 adults took zelvorafine instead of '
            'radiotherapy. Risk fell to 30% of placebo.',
        whatsMissing:
            'People lived longer with zelvorafine, and cancer will never '
            'come back.',
        glossary: const [
          GlossaryItem(
            term: 'PFS',
            definition: 'Time before the cancer grew, here 19.2 months.',
          ),
        ],
        sourceUrl: trialSource.url,
        correctionNote: 'Earlier draft said 30% — corrected!',
      );

      final singleArmDraft = StoryDraft(
        badge: 'Phase II · Melanoma',
        headline: 'Telvatinib shrank tumors in 50.5% of melanoma patients',
        whyItMatters:
            'In a randomized trial of 95 adults, telvatinib beat standard '
            'care with 50.5% tumor shrinkage and 24% complete responses.',
        keyTakeaways: const [
          Takeaway(
            label: 'Tumors shrank',
            text: 'Tumors shrank in 48 of 95 people who took telvatinib.',
          ),
          Takeaway(
            label: 'Side effects',
            text: 'Rash was the most common side effect in the study.',
          ),
        ],
        howItWorks: 'People received telvatinib in a phase II study.',
        whatsMissing: 'This was a small study and survival is not yet known.',
        glossary: const [],
        sourceUrl: singleArmSource.url,
      );

      for (final (name, draft, source) in [
        ('multi-rule failing draft', failingDraft, trialSource),
        ('single-arm comparator draft', singleArmDraft, singleArmSource),
      ]) {
        expect(
          _snapshot(checkDraft(draft, source)),
          _snapshot(_directCheckDraft(draft, source)),
          reason: name,
        );
      }
    });

    test('checkSentence matches direct rule calls on sample sentences', () {
      for (final story in sampleEdition.stories) {
        final source = sampleSources[story.id]!;
        final draft = StoryDraft.fromStory(story);
        for (final text in draft.claimFields.values) {
          for (final sentence in splitSentences(text)) {
            expect(
              _snapshot(checkSentence(sentence, source)),
              _snapshot(_directCheckSentence(sentence, source)),
              reason: '${story.id}: $sentence',
            );
          }
        }
      }
    });

    test('checkSentence matches direct rule calls on edge-case sentences', () {
      final sentences = [
        '',
        'After 3 years, 81% of people who took zelvorafine were alive and '
            'free of cancer, compared with 74% of people who took a placebo.',
        'This breakthrough changes care!',
        'People lived longer with zelvorafine.',
        '81% were alive vs 74% on placebo.',
        'After 3 years, 84% of people were free of cancer.',
        'It helped 30% of people.',
        'Risk fell to 30% of the placebo rate.',
        'It lowered the risk that the cancer came back by 30%.',
        'It worked better than chemotherapy for colon cancer.',
        'Overall survival was 19.2 months with zelvorafine.',
        'Half of the people lived at least 19.2 months.',
        'Stop taking your pills if fatigue starts.',
      ];
      for (final sentence in sentences) {
        expect(
          _snapshot(checkSentence(sentence, trialSource)),
          _snapshot(_directCheckSentence(sentence, trialSource)),
          reason: sentence,
        );
      }
    });
  });

  group('regression checks', () {
    test(
      'checkDraftWithContext reuses shared SourceNumbers and sourceOutcomes',
      () {
        final draft = StoryDraft(
          badge: 'Phase III · Colon cancer',
          headline:
              'Zelvorafine kept colon cancer from growing for 19.2 months',
          whyItMatters:
              'Median time before the cancer grew was 19.2 months with '
              'zelvorafine versus 12.4 months with placebo.',
          keyTakeaways: const [
            Takeaway(
              label: 'At 3 years',
              text:
                  '81% were free of cancer with zelvorafine versus 74% with '
                  'placebo.',
            ),
            Takeaway(
              label: 'Side effects',
              text: 'Serious fatigue affected 18% versus 9%.',
            ),
          ],
          howItWorks: 'The trial enrolled 612 adults with colon cancer.',
          whatsMissing: 'It is not yet known whether people lived longer.',
          glossary: const [],
          sourceUrl: trialSource.url,
        );

        // Build a canary context with empty source numbers and outcomes while
        // keeping the real draft sentences. If any sub-rule recomputed
        // SourceNumbers.of(source) or sourceOutcomes(source), it would see the
        // real trialSource values instead of the canary's empty ones.
        final emptySource = record(title: '', text: '');
        final realContext = ParsedDraftContext.of(draft, trialSource);
        final canaryContext = ParsedDraftContext(
          sourceSentences: const [],
          sourceNumbers: SourceNumbers.of(emptySource),
          sourceOutcomes: const {},
          allFieldSentences: realContext.allFieldSentences,
          claimSentences: realContext.claimSentences,
        );

        // With the real context, every number in draft is grounded in source.
        final realFindings = checkDraftWithContext(
          draft,
          trialSource,
          realContext,
        );
        expect(
          realFindings.where((f) => f.rule == RuleId.numberNotInSource),
          isEmpty,
        );

        // With the canary context, numbers must be checked against the shared
        // empty SourceNumbers rather than recomputing SourceNumbers.of(source).
        final canaryFindings = checkDraftWithContext(
          draft,
          trialSource,
          canaryContext,
        );
        expect(
          canaryFindings.where((f) => f.rule == RuleId.numberNotInSource),
          isNotEmpty,
        );
      },
    );

    test('checkDraft sub-rules do not recompute SourceNumbers or outcomes', () {
      final root = repositoryRoot();
      final rulesDir = '$root/packages/chairside_core/lib/src/rules';

      final draftCheckSrc = File('$rulesDir/draft_check.dart')
          .readAsStringSync();
      expect(
        RegExp(r'ParsedDraftContext\.of\(').allMatches(draftCheckSrc).length,
        1,
      );

      final parsedContextSrc = File('$rulesDir/parsed_context.dart')
          .readAsStringSync();
      expect(
        RegExp(r'sourceNumbersFromParsed\(')
            .allMatches(parsedContextSrc)
            .length,
        1,
      );
      expect(
        RegExp(r'sourceOutcomesFromParsed\(')
            .allMatches(parsedContextSrc)
            .length,
        1,
      );

      final numbersSrc = File('$rulesDir/numbers.dart').readAsStringSync();
      final checkNumbersCtx = _functionBody(
        numbersSrc,
        'List<Finding> checkNumbersWithContext(',
      );
      expect(checkNumbersCtx, isNot(contains('SourceNumbers.of(')));

      final endpointsSrc = File('$rulesDir/endpoints.dart').readAsStringSync();
      final checkEndpointsCtx = _functionBody(
        endpointsSrc,
        'List<Finding> checkEndpointsWithContext(',
      );
      expect(checkEndpointsCtx, isNot(contains('SourceNumbers.of(')));
      expect(checkEndpointsCtx, isNot(contains('sourceOutcomesFromParsed(')));

      final groundingSrc = File('$rulesDir/grounding.dart').readAsStringSync();
      final ratioCtx = _functionBody(
        groundingSrc,
        'Iterable<Finding> _checkRatioFramingWithContext(',
      );
      final absCtx = _functionBody(
        groundingSrc,
        'Iterable<Finding> _checkAbsoluteMeasuresWithContext(',
      );
      expect(ratioCtx, isNot(contains('SourceNumbers.of(')));
      expect(absCtx, isNot(contains('SourceNumbers.of(')));
      expect(absCtx, isNot(contains('_sourceOutcomes(')));
    });

    test('hot token loops do not construct RegExp objects', () {
      final root = repositoryRoot();
      final rulesDir = '$root/packages/chairside_core/lib/src/rules';

      final quantitiesSrc = File('$rulesDir/quantities.dart')
          .readAsStringSync();
      for (final sig in [
        'String canonicalDecimal(',
        'String _numberValue(',
        'Iterable<Quantity> _read(',
        'Iterable<String> _steps(',
      ]) {
        expect(
          _functionBody(quantitiesSrc, sig),
          isNot(contains('RegExp(')),
          reason: '$sig in quantities.dart must not construct RegExp',
        );
      }

      final textSrc = File('$rulesDir/text.dart').readAsStringSync();
      expect(
        _functionBody(textSrc, 'int countSyllables('),
        isNot(contains('RegExp(')),
        reason: 'countSyllables in text.dart must not construct RegExp',
      );

      final groundingSrc = File('$rulesDir/grounding.dart').readAsStringSync();
      expect(
        _functionBody(groundingSrc, 'bool _sameStem('),
        isNot(contains('RegExp(')),
        reason: '_sameStem in grounding.dart must not construct RegExp',
      );
    });

    test('ParsedDraftContext.of keeps sourceBodySentences scoped to title and text', () {
      final withRegistry = trialSource.withRegistry(
        const TrialRegistryRecord(
          nct: 'NCT01234567',
          status: 'COMPLETED',
          phases: ['PHASE3'],
          allocation: 'RANDOMIZED',
          enrollment: 612,
          title: 'Zelvorafine in colon cancer',
        ),
      );
      final draft = quietStory(headline: 'Zelvorafine in colon cancer');
      final context = ParsedDraftContext.of(draft, withRegistry);

      expect(
        context.sourceBodySentences,
        clinicalSentences('${withRegistry.title}\n${withRegistry.text}'),
      );
      expect(
        context.sourceSentences,
        clinicalSentences(withRegistry.groundingText),
      );
      expect(
        context.sourceBodySentences.length,
        lessThan(context.sourceSentences.length),
      );
      expect(
        context.sourceBodyMentions.length,
        context.sourceBodySentences.length,
      );
    });

    test('checkDraftWithContext reuses sourceBodySentences for survival and direction', () {
      final provenSource = record(
        title: 'Zelvorafine in colon cancer',
        text:
            'In this randomized trial, zelvorafine significantly improved '
            'overall survival compared with placebo (P=0.002) and was '
            'superior to placebo.',
      );
      final draft = quietStory(
        headline:
            'Zelvorafine worked better than placebo and helped people live '
            'longer',
      );
      final realContext = ParsedDraftContext.of(draft, provenSource);
      final canaryContext = ParsedDraftContext(
        sourceSentences: realContext.sourceSentences,
        sourceBodySentences: const [],
        sourceBodyMentions: const [],
        sourceNumbers: realContext.sourceNumbers,
        sourceOutcomes: realContext.sourceOutcomes,
        allFieldSentences: realContext.allFieldSentences,
        claimSentences: realContext.claimSentences,
      );

      final realFindings = checkDraftWithContext(
        draft,
        provenSource,
        realContext,
      );
      expect(
        realFindings.where(
          (f) =>
              f.rule == RuleId.survivalClaimUnsupported ||
              f.rule == RuleId.superiorityDirection,
        ),
        isEmpty,
      );

      // With empty sourceBodySentences, survival and direction checks must
      // read from the context instead of re-splitting provenSource.
      final canaryFindings = checkDraftWithContext(
        draft,
        provenSource,
        canaryContext,
      );
      expect(
        canaryFindings.map((f) => f.rule),
        containsAll([
          RuleId.survivalClaimUnsupported,
          RuleId.superiorityDirection,
        ]),
      );
    });

    test(
      'survival and direction context helpers do not re-split or rescan',
      () {
        final root = repositoryRoot();
        final rulesDir = '$root/packages/chairside_core/lib/src/rules';

        final survivalSrc = File('$rulesDir/survival.dart').readAsStringSync();
        final survivalCtx = _functionBody(
          survivalSrc,
          'Iterable<Finding> checkSurvivalClaimsWithContext(',
        );
        expect(survivalCtx, isNot(contains('provesLongerSurvival(')));
        expect(survivalCtx, contains('provesLongerSurvivalWithContext('));

        final provesStart = survivalSrc.indexOf(
          'bool _provesLongerSurvivalFromSentences(',
        );
        final provesEnd = survivalSrc.indexOf(
          'bool _hasOverallSurvivalMention(',
          provesStart,
        );
        expect(provesStart, isNonNegative);
        expect(provesEnd, greaterThan(provesStart));
        final provesBody = survivalSrc.substring(provesStart, provesEnd);
        expect(RegExp(r'endpointMentions\(').allMatches(provesBody).length, 1);

        final splitStart = survivalSrc.indexOf(
          'List<({String text, List<EndpointMention> mentions})> _splitEndpointAnd(',
        );
        final splitEnd = survivalSrc.indexOf('int _parenDelta(', splitStart);
        expect(splitStart, isNonNegative);
        expect(splitEnd, greaterThan(splitStart));
        final splitAndBody = survivalSrc.substring(splitStart, splitEnd);
        expect(splitAndBody, isNot(contains('endpointMentions(')));

        final groundingSrc = File('$rulesDir/grounding.dart')
            .readAsStringSync();
        final dirStart = groundingSrc.indexOf(
          'Iterable<Finding> _checkDirectionWithContext(',
        );
        final dirEnd = groundingSrc.indexOf(';', dirStart);
        expect(dirStart, isNonNegative);
        expect(dirEnd, greaterThan(dirStart));
        final dirCtx = groundingSrc.substring(dirStart, dirEnd);
        expect(dirCtx, contains('context.sourceBodySentences'));
        expect(dirCtx, isNot(contains('clinicalSentences(')));
      },
    );
  });
}
