import 'check.dart';
import 'checks/dependency_rules.dart';
import 'checks/docs_index.dart';
import 'checks/fonts.dart';
import 'checks/house_style.dart';
import 'checks/markdown_links.dart';
import 'checks/platform_scope.dart';
import 'checks/required_files.dart';
import 'checks/secrets.dart';
import 'checks/tracking_sdks.dart';
import 'repo.dart';
import 'wiki.dart';

/// Every check, in the order they run.
List<Check> allChecks() => [
  RequiredFilesCheck(),
  FontsCheck(),
  MarkdownLinksCheck(),
  DocsIndexCheck(),
  WikiCheck(),
  HouseStyleCheck(),
  SecretsCheck(),
  PlatformScopeCheck(),
  TrackingSdksCheck(),
  DependencyRulesCheck(),
];

/// Runs [checks] (default: all) against [repo] and returns every finding.
List<Finding> runChecks(Repo repo, {Iterable<Check>? checks}) => [
  for (final check in checks ?? allChecks()) ...check.run(repo),
];
