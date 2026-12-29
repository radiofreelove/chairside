import 'package:a2ui_core/a2ui_core.dart';
import 'package:chairside_core/chairside_core.dart';

/// Validated URL schemes and exact crisis/contact URIs allowed inside A2UI surfaces.
abstract final class A2uiUrlAllowlist {
  /// Exact non-HTTPS action URIs permitted solely on crisis or support surfaces.
  static const Set<String> allowedDirectUris = {
    'tel:988',
    'sms:988',
    'tel:8887939355',
    'mailto:editorial@readchairside.com',
    'mailto:security@readchairside.com',
    'mailto:privacy@readchairside.com',
  };

  /// Returns whether [rawUrl] is safe to render inside a Chairside surface.
  static bool isAllowedUrl(
    String rawUrl, {
    bool allowDirectSupportUri = false,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    if (allowDirectSupportUri && allowedDirectUris.contains(trimmed)) {
      return true;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return false;
    return uri.scheme.toLowerCase() == 'https' && uri.host.isNotEmpty;
  }
}

/// Loads and enforces the 16-component Chairside A2UI v1.0 catalog.
final class ChairsideA2uiCatalog {
  /// Creates a catalog wrapper backed by [catalog].
  ChairsideA2uiCatalog._(
    this.catalog,
    this.allowedComponents,
    this._requiredFields,
  );

  /// Parses `config/chairside_a2ui_catalog.json` via `a2ui_core`'s [Catalog.fromJson].
  factory ChairsideA2uiCatalog.fromJson(Map<String, Object?> json) {
    final parsed = Catalog.fromJson(json);
    if (parsed.protocolVersion != A2uiProtocolVersion.v1_0) {
      throw ArgumentError(
        'Chairside catalog must declare protocolVersion "1.0".',
      );
    }
    final names = parsed.components.keys.toSet();
    if (names.length != 16) {
      throw ArgumentError(
        'Chairside catalog must define exactly 16 components (got ${names.length}).',
      );
    }
    final requiredMap = <String, Set<String>>{};
    final rawComponents = json['components'];
    if (rawComponents is Map<Object?, Object?>) {
      for (final entry in rawComponents.entries) {
        final compName = entry.key;
        final spec = entry.value;
        if (compName is! String || spec is! Map<Object?, Object?>) continue;
        final req = spec['required'];
        if (req is List<Object?>) {
          requiredMap[compName] = Set.unmodifiable(req.whereType<String>());
        }
      }
    }
    return ChairsideA2uiCatalog._(
      parsed,
      Set.unmodifiable(names),
      Map.unmodifiable(requiredMap),
    );
  }

  /// Canonical catalog ID URI.
  static const String catalogId =
      'https://readchairside.com/a2ui/v1/catalog.json';

  /// Names of the 5 safe built-in A2UI v1.0 functions bound on clients.
  static const Set<String> safeFunctionNames = {
    'formatString',
    'pluralize',
    'and',
    'or',
    'not',
  };

  /// Underlying `a2ui_core` catalog model.
  final CatalogApi catalog;

  /// Immutable allowlist of the 16 Chairside component names.
  final Set<String> allowedComponents;
  final Map<String, Set<String>> _requiredFields;

  /// Builds a renderer catalog carrying only the 5 safe `BasicCatalog.v1_0` functions.
  Catalog<ComponentApi, FunctionImplementation> buildRendererCatalog() {
    final basic = BasicCatalog.v1_0();
    final safeFunctions = basic.functions.values
        .where((fn) => safeFunctionNames.contains(fn.name))
        .toList(growable: false);
    return Catalog<ComponentApi, FunctionImplementation>(
      id: catalog.id,
      protocolVersion: A2uiProtocolVersion.v1_0,
      title: catalog.title,
      description: catalog.description,
      components: catalog.components.values.toList(growable: false),
      functions: safeFunctions,
    );
  }

  /// Validates a batch of A2UI v1.0 envelopes fail-closed against schema and URL rules.
  List<RuleFinding> validateEnvelopes(List<Map<String, Object?>> messages) {
    final findings = <RuleFinding>[];
    final adapter = const V1_0Adapter();

    for (final msg in messages) {
      final version = msg['version'];
      if (version != '1.0') {
        findings.add(
          RuleFinding(
            ruleId: RuleId.a2uiCatalogSchemaViolation,
            message: 'Expected A2UI version "1.0", got "$version".',
          ),
        );
        continue;
      }

      final List<InternalOperation> ops;
      try {
        ops = adapter.toOperations(msg);
      } catch (e) {
        findings.add(
          RuleFinding(
            ruleId: RuleId.a2uiCatalogSchemaViolation,
            message: 'Malformed A2UI v1.0 envelope: $e',
          ),
        );
        continue;
      }

      final rawCreate = msg['createSurface'];
      final dataModel =
          rawCreate is Map<Object?, Object?> &&
              rawCreate['dataModel'] is Map<Object?, Object?>
          ? rawCreate['dataModel']! as Map<Object?, Object?>
          : null;

      for (final op in ops) {
        final components = switch (op) {
          CreateSurfaceOp() => op.components ?? const <Map<String, Object?>>[],
          UpdateComponentsOp() => op.components,
          _ => const <Map<String, Object?>>[],
        };
        for (final comp in components) {
          final typeName = comp['component'];
          if (typeName is! String || !allowedComponents.contains(typeName)) {
            findings.add(
              RuleFinding(
                ruleId: RuleId.a2uiCatalogSchemaViolation,
                message: 'Unallowlisted A2UI component "$typeName".',
              ),
            );
            continue;
          }
          final required = _requiredFields[typeName] ?? const <String>{};
          const urlFields = {
            'sourceUrl',
            'url',
            'citationUrl',
            'audioUrl',
            'primaryActionUrl',
            'secondaryActionUrl',
          };
          final resolvedDataModel = dataModel ?? const <Object?, Object?>{};
          for (final field in required) {
            if (!comp.containsKey(field) || comp[field] == null) {
              findings.add(
                RuleFinding(
                  ruleId: RuleId.a2uiCatalogSchemaViolation,
                  message: 'Missing required A2UI field "$field" on $typeName.',
                  field: field,
                ),
              );
              continue;
            }
            if (urlFields.contains(field)) continue;
            final value = comp[field];
            if (value is Map<Object?, Object?> &&
                value.length == 1 &&
                value['@path'] is String) {
              final resolved = _readPointer(
                value['@path']! as String,
                resolvedDataModel,
              );
              if (resolved == null) {
                findings.add(
                  RuleFinding(
                    ruleId: RuleId.a2uiCatalogSchemaViolation,
                    message:
                        'Unresolved @path "${value['@path']}" for $typeName.$field.',
                    field: field,
                  ),
                );
              }
            }
          }
          _validateComponentUrls(typeName, comp, dataModel, findings);
        }
      }
    }
    return findings;
  }

  Object? _readPointer(String pointer, Map<Object?, Object?> root) {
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

  void _validateComponentUrls(
    String typeName,
    Map<String, Object?> comp,
    Map<Object?, Object?>? dataModel,
    List<RuleFinding> findings,
  ) {
    final resolvedDataModel = dataModel ?? const <Object?, Object?>{};
    final rawVariant = comp['variant'];
    final Object? variantValue =
        rawVariant is Map<Object?, Object?> &&
            rawVariant.length == 1 &&
            rawVariant['@path'] is String
        ? _readPointer(rawVariant['@path']! as String, resolvedDataModel)
        : rawVariant;
    final isCrisis =
        typeName == 'StillUsCard' && variantValue == 'crisis_banner';
    final required = _requiredFields[typeName] ?? const <String>{};
    for (final field in const [
      'sourceUrl',
      'url',
      'citationUrl',
      'audioUrl',
      'primaryActionUrl',
      'secondaryActionUrl',
    ]) {
      final raw = comp[field];
      if (raw == null) continue;
      if (raw is String) {
        if (raw.isNotEmpty &&
            !A2uiUrlAllowlist.isAllowedUrl(
              raw,
              allowDirectSupportUri: isCrisis,
            )) {
          findings.add(
            RuleFinding(
              ruleId: RuleId.a2uiCatalogSchemaViolation,
              message: 'Disallowed URL "$raw" in $typeName.$field.',
              field: field,
            ),
          );
        }
      } else if (raw is Map<Object?, Object?>) {
        if (raw.length != 1 || raw['@path'] is! String) {
          findings.add(
            RuleFinding(
              ruleId: RuleId.a2uiCatalogSchemaViolation,
              message: 'Malformed URL binding in $typeName.$field.',
              field: field,
            ),
          );
          continue;
        }
        final pointer = raw['@path']! as String;
        final resolved = _readPointer(pointer, resolvedDataModel);
        if (resolved == null) {
          findings.add(
            RuleFinding(
              ruleId: RuleId.a2uiCatalogSchemaViolation,
              message: 'Unresolved URL @path "$pointer" in $typeName.$field.',
              field: field,
            ),
          );
        } else if (resolved is! String) {
          findings.add(
            RuleFinding(
              ruleId: RuleId.a2uiCatalogSchemaViolation,
              message: 'Non-string URL @path "$pointer" in $typeName.$field.',
              field: field,
            ),
          );
        } else if ((resolved.isEmpty && required.contains(field)) ||
            (resolved.isNotEmpty &&
                !A2uiUrlAllowlist.isAllowedUrl(
                  resolved,
                  allowDirectSupportUri: isCrisis,
                ))) {
          findings.add(
            RuleFinding(
              ruleId: RuleId.a2uiCatalogSchemaViolation,
              message:
                  'Disallowed URL "$resolved" via @path "$pointer" in $typeName.$field.',
              field: field,
            ),
          );
        }
      } else {
        findings.add(
          RuleFinding(
            ruleId: RuleId.a2uiCatalogSchemaViolation,
            message: 'Invalid URL value in $typeName.$field.',
            field: field,
          ),
        );
      }
    }
  }
}
