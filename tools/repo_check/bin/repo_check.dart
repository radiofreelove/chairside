/// Runs the repository checks. Run from the repository root:
///
///     dart run tools/repo_check/bin/repo_check.dart
///
/// Exit codes: 0 clean, 1 findings, 2 usage error.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:repo_check/repo_check.dart';

void main(List<String> arguments) {
  exitCode = run(arguments, Platform.environment);
}

/// Runs the checks and returns the exit code.
int run(
  List<String> arguments,
  Map<String, String> environment, {
  StringSink? out,
  StringSink? err,
}) {
  final StringSink stdoutSink = out ?? stdout;
  final StringSink stderrSink = err ?? stderr;
  final checks = allChecks();
  final parser = ArgParser()
    ..addOption('root', defaultsTo: '.', help: 'Repository root.')
    ..addMultiOption(
      'only',
      help: 'Run only these checks.',
      allowed: [for (final c in checks) c.name],
    )
    ..addFlag('list', negatable: false, help: 'List the checks and exit.')
    ..addFlag('help', abbr: 'h', negatable: false);

  final ArgResults options;
  try {
    options = parser.parse(arguments);
  } on FormatException catch (error) {
    stderrSink
      ..writeln(error.message)
      ..writeln(parser.usage);
    return 2;
  }
  if (options.flag('help')) {
    stdoutSink
      ..writeln(
        'Usage: dart run tools/repo_check/bin/repo_check.dart [options]',
      )
      ..writeln(parser.usage);
    return 0;
  }
  if (options.flag('list')) {
    for (final check in checks) {
      stdoutSink.writeln('${check.name.padRight(16)} ${check.description}');
    }
    return 0;
  }

  final Repo repo;
  try {
    repo = Repo.scan(options.option('root')!);
  } on FileSystemException catch (error) {
    stderrSink.writeln('${error.message}: ${error.path}');
    return 2;
  }
  final only = options.multiOption('only');
  final selected = only.isEmpty
      ? checks
      : checks.where((c) => only.contains(c.name)).toList();
  final findings = runChecks(repo, checks: selected);
  final annotate = environment['GITHUB_ACTIONS'] == 'true';
  for (final finding in findings) {
    stdoutSink.writeln(
      annotate ? finding.formatAnnotation() : finding.format(),
    );
  }
  stdoutSink.writeln(
    findings.isEmpty
        ? 'repo_check: ${selected.length} checks passed on ${repo.files.length} files.'
        : 'repo_check: ${findings.length} finding${findings.length == 1 ? '' : 's'}.',
  );
  return findings.isEmpty ? 0 : 1;
}
