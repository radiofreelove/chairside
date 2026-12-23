import '../docs/repo_check.dart';
import '../docs/repository_files.dart';
import 'engine_command.dart';

/// Checks the repository itself: documents, wiki, settings, secrets, workflows,
/// and fonts.
final class CheckCommand extends EngineCommand {
  /// Creates the command.
  CheckCommand(super.context);

  @override
  String get name => 'check';

  @override
  String get description =>
      'Run the ten checks on the repository, or only the ones you name.';

  @override
  String get invocation => 'chairside_engine check [name of a check]...';

  @override
  bool get takesArguments => true;

  @override
  Future<int> run() async {
    final names = argResults!.rest.isEmpty ? repoChecks.keys : argResults!.rest;
    for (final name in names) {
      if (!repoChecks.containsKey(name)) {
        usageException(
          'There is no check $name. The checks are:\n'
          '  ${repoChecks.keys.join('\n  ')}',
        );
      }
    }
    final files = RepositoryFiles.of(context.root);
    var failed = 0;
    for (final name in names) {
      final problems = await _problems(name, files);
      context.out.writeln('${problems.isEmpty ? 'passed' : 'FAILED'}  $name');
      problems.forEach(context.err.writeln);
      if (problems.isNotEmpty) failed++;
    }
    if (names.length > 1) {
      context.out.writeln(
        failed == 0
            ? 'All ${names.length} checks passed.'
            : '$failed of ${names.length} checks failed.',
      );
    }
    return failed == 0 ? 0 : 1;
  }

  /// What the check [name] finds. A file that is missing or broken is a
  /// finding too, and no reason to skip the other checks.
  Future<List<String>> _problems(String name, RepositoryFiles files) async {
    try {
      return await repoChecks[name]!(context.root, files);
    } on RepositoryException catch (error) {
      return [error.message];
    }
  }
}
