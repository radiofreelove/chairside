import 'package:chairside_core/chairside_core.dart';

import '../catalog/chairside_catalog.dart';

/// A single hydrated component node consumed by both Flutter and Jaspr renderers.
final class ResolvedChairsideNode {
  /// Creates a hydrated node.
  const ResolvedChairsideNode({
    required this.id,
    required this.component,
    required this.props,
  });

  /// Stable node ID within its surface.
  final String id;

  /// Allowlisted A2UI v1.0 component name.
  final String component;

  /// Resolved JSON Pointer values for rendering.
  final Map<String, Object?> props;
}

/// Compiles [EditionPayload] data into A2UI v1.0 envelopes and resolves bindings.
final class ChairsideSurfaceCompiler {
  /// Creates a compiler backed by [catalog].
  const ChairsideSurfaceCompiler(this.catalog);

  /// Validated 16-component catalog.
  final ChairsideA2uiCatalog catalog;

  /// Emits standard A2UI v1.0 `createSurface` envelopes for an edition.
  List<Map<String, Object?>> compileEdition(EditionPayload payload) {
    final envelopes = <Map<String, Object?>>[
      {
        'version': '1.0',
        'createSurface': {
          'surfaceId': 'today-edition',
          'catalogId': ChairsideA2uiCatalog.catalogId,
          'components': <Map<String, Object?>>[
            {
              'id': 'masthead',
              'component': 'EditionMasthead',
              'editionDate': payload.editionDate,
              'summary': {'@path': '/edition/summary'},
              'statusLabel': 'Verified edition',
            },
            {
              'id': 'lens-bar',
              'component': 'PerspectiveLensBar',
              'selectedLens': 'both_chairs',
            },
            for (var i = 0; i < payload.stories.length; i++) ...[
              {
                'id': 'story-meter-$i',
                'component': 'EvidenceStageMeter',
                'stage': payload.stories[i].evidenceStage.wireValue,
                'label': payload.stories[i].evidenceStage.label,
                'stepIndex': payload.stories[i].evidenceStage.stepIndex,
              },
              {
                'id': 'story-$i',
                'component': 'StorySurface',
                'storyId': payload.stories[i].id,
                'badge': {'@path': '/stories/$i/badge'},
                'headline': {'@path': '/stories/$i/headline'},
                'whyItMatters': {'@path': '/stories/$i/why_it_matters'},
                'evidenceStage': payload.stories[i].evidenceStage.wireValue,
                'takeaways': payload.stories[i].takeaways
                    .map((t) => t.toJson())
                    .toList(growable: false),
                'howItWorks': payload.stories[i].howItWorks,
                'whatsMissing': payload.stories[i].whatsMissing,
                'sourceUrl': payload.stories[i].sourceUrl,
                'sourceCredit': payload.stories[i].sourceCredit,
                'glossary': payload.stories[i].glossary
                    .map((g) => g.toJson())
                    .toList(growable: false),
                'retracted': payload.stories[i].retracted,
                if (payload.stories[i].correctionNote != null)
                  'correctionNote': payload.stories[i].correctionNote,
              },
            ],
            {
              'id': 'resting-end',
              'component': 'StillUsCard',
              'variant': 'resting_end',
              'title': 'End of edition',
              'body': AppCopy.restingEndLine,
            },
          ],
          'dataModel': {
            'edition': {
              'date': payload.editionDate,
              'summary': payload.summary,
            },
            'stories': payload.stories
                .map((s) => s.toJson())
                .toList(growable: false),
          },
        },
      },
      if (payload.lifelines.isNotEmpty)
        {
          'version': '1.0',
          'createSurface': {
            'surfaceId': 'lifelines-directory',
            'catalogId': ChairsideA2uiCatalog.catalogId,
            'components': <Map<String, Object?>>[
              for (final item in payload.lifelines)
                {
                  'id': 'lifeline-${item.id}',
                  'component': 'LifelineSurface',
                  'lifelineId': item.id,
                  'name': item.name,
                  'category': item.category,
                  'kidsOnly': item.kidsOnly,
                  'tagline': item.tagline,
                  'whatItActuallyIs': item.whatItActuallyIs,
                  'whoReallyQualifies': item.whoReallyQualifies,
                  'theCatch': item.theCatch,
                  'applyMinutes': item.applyMinutes,
                  'url': item.url,
                  'liveStatus': item.liveStatus.wireValue,
                  'statusNote': item.statusNote,
                },
            ],
          },
        },
      {
        'version': '1.0',
        'createSurface': {
          'surfaceId': 'support-crisis',
          'catalogId': ChairsideA2uiCatalog.catalogId,
          'components': <Map<String, Object?>>[
            {
              'id': 'crisis-banner',
              'component': 'StillUsCard',
              'variant': 'crisis_banner',
              'title': '988 and Cancer Support Helpline',
              'body': AppCopy.nonMedicalDisclaimer,
              'primaryActionUrl': 'tel:988',
              'primaryActionLabel': 'Call 988',
              'secondaryActionUrl': 'tel:8887939355',
              'secondaryActionLabel': 'Call 888-793-9355',
            },
          ],
        },
      },
    ];
    return envelopes;
  }

  /// Validates [envelopes] and resolves `@path` JSON Pointer bindings into flat nodes.
  List<ResolvedChairsideNode> hydrate(List<Map<String, Object?>> envelopes) {
    final findings = catalog.validateEnvelopes(envelopes);
    if (findings.isNotEmpty) {
      throw FormatException(
        'A2UI envelope validation failed: ${findings.first}',
      );
    }
    final nodes = <ResolvedChairsideNode>[];
    for (final env in envelopes) {
      final create = env['createSurface'];
      if (create is! Map<String, Object?>) continue;
      final dataModel =
          (create['dataModel'] as Map<String, Object?>?) ??
          const <String, Object?>{};
      final components =
          (create['components'] as List<Object?>?) ?? const <Object?>[];
      for (final raw in components) {
        final comp = Map<String, Object?>.from(raw! as Map<Object?, Object?>);
        final resolved = <String, Object?>{};
        for (final entry in comp.entries) {
          resolved[entry.key] = _resolveValue(entry.value, dataModel);
        }
        nodes.add(
          ResolvedChairsideNode(
            id: resolved['id']! as String,
            component: resolved['component']! as String,
            props: resolved,
          ),
        );
      }
    }
    return nodes;
  }

  Object? _resolveValue(Object? value, Map<String, Object?> dataModel) {
    if (value is Map<Object?, Object?> &&
        value.length == 1 &&
        value['@path'] is String) {
      return _readPointer(value['@path']! as String, dataModel);
    }
    return value;
  }

  Object? _readPointer(String pointer, Map<String, Object?> root) {
    if (!pointer.startsWith('/')) return null;
    Object? current = root;
    final parts = pointer.substring(1).split('/');
    for (final rawPart in parts) {
      final part = rawPart.replaceAll('~1', '/').replaceAll('~0', '~');
      if (current is Map<Object?, Object?>) {
        current = current[part];
      } else if (current is List<Object?>) {
        final index = int.tryParse(part);
        if (index == null || index < 0 || index >= current.length) return null;
        current = current[index];
      } else {
        return null;
      }
    }
    return current;
  }
}
