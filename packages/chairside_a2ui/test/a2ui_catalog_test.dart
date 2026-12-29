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

  test('enforces URL allowlist on resolved @path bindings fail-closed', () {
    Map<String, Object?> storyEnv(
      Object? sourceUrlValue, {
      Map<String, Object?>? dataModel,
    }) => {
      'version': '1.0',
      'createSurface': {
        'surfaceId': 'story-path-url',
        'catalogId': ChairsideA2uiCatalog.catalogId,
        'components': [
          {
            'id': 'story-0',
            'component': 'StorySurface',
            'storyId': 's-1',
            'badge': 'Phase 3 trial',
            'headline': 'Trial headline.',
            'whyItMatters': 'Plain summary.',
            'sourceUrl': sourceUrlValue,
          },
        ],
        'dataModel': ?dataModel,
      },
    };

    final validStoryEnv = storyEnv(
      {'@path': '/links/source'},
      dataModel: {
        'links': {'source': 'https://www.cancer.gov/research'},
      },
    );
    expect(catalog.validateEnvelopes([validStoryEnv]), isEmpty);

    final validCrisisEnv = <String, Object?>{
      'version': '1.0',
      'createSurface': {
        'surfaceId': 'crisis-path-url',
        'catalogId': ChairsideA2uiCatalog.catalogId,
        'components': [
          {
            'id': 'crisis-0',
            'component': 'StillUsCard',
            'variant': 'crisis_banner',
            'title': 'Support',
            'body': 'Call 988.',
            'primaryActionUrl': {'@path': '/crisis/tel'},
          },
        ],
        'dataModel': {
          'crisis': {'tel': 'tel:988'},
        },
      },
    };
    expect(catalog.validateEnvelopes([validCrisisEnv]), isEmpty);

    final compiler = ChairsideSurfaceCompiler(catalog);
    final hydratedStory = compiler.hydrate([validStoryEnv]).single;
    expect(
      hydratedStory.props['sourceUrl'],
      equals('https://www.cancer.gov/research'),
    );

    final badCases = <({String name, Map<String, Object?> env, String field})>[
      (
        name: 'javascript scheme via @path',
        env: storyEnv(
          {'@path': '/links/source'},
          dataModel: {
            'links': {'source': 'javascript:alert(1)'},
          },
        ),
        field: 'sourceUrl',
      ),
      (
        name: 'http scheme via @path',
        env: storyEnv(
          {'@path': '/links/source'},
          dataModel: {
            'links': {'source': 'http://insecure.example.com/study'},
          },
        ),
        field: 'sourceUrl',
      ),
      (
        name: 'tel URI on non-crisis StorySurface via @path',
        env: storyEnv(
          {'@path': '/links/source'},
          dataModel: {
            'links': {'source': 'tel:988'},
          },
        ),
        field: 'sourceUrl',
      ),
      (
        name: 'unallowlisted tel URI on crisis banner via @path',
        env: {
          'version': '1.0',
          'createSurface': {
            'surfaceId': 'crisis-bad-tel',
            'catalogId': ChairsideA2uiCatalog.catalogId,
            'components': [
              {
                'id': 'crisis-0',
                'component': 'StillUsCard',
                'variant': 'crisis_banner',
                'title': 'Support',
                'body': 'Call.',
                'primaryActionUrl': {'@path': '/crisis/tel'},
              },
            ],
            'dataModel': {
              'crisis': {'tel': 'tel:5550199'},
            },
          },
        },
        field: 'primaryActionUrl',
      ),
      (
        name: 'unresolved @path with dataModel',
        env: storyEnv({'@path': '/missing/url'}, dataModel: {'links': {}}),
        field: 'sourceUrl',
      ),
      (
        name: 'unresolved @path with missing dataModel',
        env: storyEnv({'@path': '/links/source'}),
        field: 'sourceUrl',
      ),
      (
        name: 'non-string @path value',
        env: storyEnv(
          {'@path': '/links/source'},
          dataModel: {
            'links': {'source': 123},
          },
        ),
        field: 'sourceUrl',
      ),
    ];

    for (final c in badCases) {
      final findings = catalog.validateEnvelopes([c.env]);
      expect(findings, isNotEmpty, reason: c.name);
      expect(
        findings.any(
          (f) =>
              f.ruleId == RuleId.a2uiCatalogSchemaViolation &&
              f.field == c.field,
        ),
        isTrue,
        reason: '${c.name}: $findings',
      );
    }
  });
}
