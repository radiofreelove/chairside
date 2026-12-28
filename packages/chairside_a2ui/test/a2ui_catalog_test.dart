import 'dart:convert';
import 'dart:io';

import 'package:chairside_a2ui/chairside_a2ui.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

String _repoPath(String rel) => File(rel).existsSync() ? rel : '../../$rel';

void main() {
  late ChairsideA2uiCatalog catalog;

  setUp(() {
    final json = jsonDecode(
      File(_repoPath('config/chairside_a2ui_catalog.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    catalog = ChairsideA2uiCatalog.fromJson(json);
  });

  test('loads exactly 16 A2UI v1.0 components and binds 5 safe functions', () {
    expect(catalog.allowedComponents.length, equals(16));
    final renderer = catalog.buildRendererCatalog();
    expect(
      renderer.functions.keys.toSet(),
      equals(ChairsideA2uiCatalog.safeFunctionNames),
    );
  });

  test('validates shared valid and invalid A2UI surface test vectors', () {
    final vectors = jsonDecode(
      File(_repoPath('test_vectors/a2ui_surface_vectors.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final valid = (vectors['valid_messages']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(catalog.validateEnvelopes(valid), isEmpty);

    final invalid = (vectors['invalid_messages']! as List<Object?>)
        .cast<Map<String, Object?>>();
    for (final bad in invalid) {
      final findings = catalog.validateEnvelopes([bad]);
      expect(findings, isNotEmpty);
      expect(
        findings.every((f) => f.ruleId == RuleId.a2uiCatalogSchemaViolation),
        isTrue,
      );
    }
  });

  test(
    'compiles and hydrates an edition including @path JSON Pointer resolution',
    () {
      final compiler = ChairsideSurfaceCompiler(catalog);
      final payload = EditionPayload(
        editionDate: '2026-12-27',
        publishedAt: DateTime.utc(2026, 12, 27, 8, 17),
        summary: 'Two calm stories today.',
        stories: const [
          ResearchStory(
            id: 's-1',
            badge: 'Phase 3 trial',
            headline: 'Trial showed longer scan stability.',
            whyItMatters: 'People got extra months before growth on scans.',
            evidenceStage: EvidenceStage.phase3Rct,
            takeaways: [
              StoryTakeaway(
                label: 'Gain',
                text: 'Median rose from 6 to 9 months.',
              ),
              StoryTakeaway(
                label: 'Limit',
                text: 'Survival follow-up stays open.',
              ),
            ],
            howItWorks: 'Two groups randomized.',
            whatsMissing: 'Overall survival immature.',
            sourceUrl: 'https://www.fda.gov/drugs',
            sourceCredit: 'Source: FDA.',
            glossary: [],
          ),
        ],
        drops: const [],
        lifelines: const [],
        resets: const [],
        corrections: const [],
      );

      final envelopes = compiler.compileEdition(payload);
      final nodes = compiler.hydrate(envelopes);
      final masthead = nodes.firstWhere((n) => n.id == 'masthead');
      expect(masthead.props['summary'], equals('Two calm stories today.'));
      final story = nodes.firstWhere((n) => n.id == 'story-0');
      expect(
        story.props['headline'],
        equals('Trial showed longer scan stability.'),
      );
      final crisis = nodes.firstWhere((n) => n.id == 'crisis-banner');
      expect(crisis.props['primaryActionUrl'], equals('tel:988'));
    },
  );
}
