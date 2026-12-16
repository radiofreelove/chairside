import '../check.dart';
import '../repo.dart';

/// The dependency rules in docs/architecture.md: `chairside_model` depends
/// on nothing outside the Dart SDK, `chairside_rules` only on
/// `chairside_model`, the fonts package only on Flutter, `apps/reader` only on
/// approved Flutter-team and in-repo packages, and neither the reader app nor
/// the Editor on `chairside_gemini`.
final class DependencyRulesCheck implements Check {
  /// For each pubspec, the runtime dependencies it may have. Null means
  /// any, apart from [forbidden].
  static const allowed = <String, Set<String>?>{
    'packages/chairside_model/pubspec.yaml': {},
    'packages/chairside_rules/pubspec.yaml': {'chairside_model'},
    'assets/fonts/pubspec.yaml': {'flutter'},
    'apps/reader/pubspec.yaml': {
      'flutter',
      'cupertino_ui',
      'http',
      'cupertino_http',
      'shared_preferences',
      'path_provider',
      'chairside_fonts',
      'chairside_model',
      'chairside_rules',
    },
    'apps/editor/pubspec.yaml': null,
  };

  /// For each pubspec, dependencies it may never have, in any section.
  static const forbidden = <String, Set<String>>{
    'apps/reader/pubspec.yaml': {'chairside_gemini'},
    // The Editor reads spend from the desk; it never calls Gemini.
    'apps/editor/pubspec.yaml': {'chairside_gemini'},
  };

  /// Pubspecs that must exist for the rules to mean anything.
  static const required = {
    'packages/chairside_model/pubspec.yaml',
    'packages/chairside_rules/pubspec.yaml',
  };

  @override
  String get name => 'dependency_rules';

  @override
  String get description =>
      'chairside_model has no dependencies, chairside_rules only '
      'chairside_model, the fonts package only Flutter, apps/reader only '
      'approved packages, and neither the reader app nor the Editor '
      'chairside_gemini.';

  @override
  List<Finding> run(Repo repo) {
    final findings = <Finding>[];
    for (final MapEntry(key: path, value: allowedNames) in allowed.entries) {
      final text = repo.files.contains(path) ? repo.text(path) : null;
      if (text == null) {
        if (required.contains(path)) {
          findings.add(Finding(name, path, 'Missing pubspec'));
        }
        continue;
      }
      if (allowedNames != null) {
        for (final section in ['dependencies', 'dependency_overrides']) {
          for (final (dependency, line) in dependencyLines(text, section)) {
            if (forbidden[path]?.contains(dependency) ?? false) continue;
            if (!allowedNames.contains(dependency)) {
              findings.add(
                Finding(
                  name,
                  path,
                  allowedNames.isEmpty
                      ? 'This package depends on nothing outside the Dart SDK; '
                            'remove $dependency'
                      : 'Only ${allowedNames.join(', ')} is allowed here; '
                            'remove $dependency',
                  line: line,
                ),
              );
            }
          }
        }
      }
      for (final section in [
        'dependencies',
        'dev_dependencies',
        'dependency_overrides',
      ]) {
        for (final (dependency, line) in dependencyLines(text, section)) {
          if (forbidden[path]?.contains(dependency) ?? false) {
            findings.add(
              Finding(
                name,
                path,
                '$dependency is not allowed here',
                line: line,
              ),
            );
          }
        }
      }
    }
    return findings;
  }

  /// The package names directly under the top-level [section] of a
  /// pubspec, with their one-based line numbers.
  static List<(String, int)> dependencyLines(String pubspec, String section) {
    final result = <(String, int)>[];
    final lines = pubspec.split('\n');
    var inSection = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
      if (!line.startsWith(' ') && !line.startsWith('\t')) {
        inSection = line.trimRight() == '$section:';
        continue;
      }
      if (!inSection) continue;
      final match = RegExp(r'^  ([A-Za-z0-9_]+)\s*:').firstMatch(line);
      if (match != null) result.add((match[1]!, i + 1));
    }
    return result;
  }
}
