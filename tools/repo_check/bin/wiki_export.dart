/// Writes the GitHub wiki's pages from the repository's `wiki/` folder, with
/// relative links made absolute. Run from the repository root:
///
///     dart run tools/repo_check/bin/wiki_export.dart --out DIR
///
/// The "Wiki sync" workflow runs this and pushes the result to the wiki.
/// Exit codes: 0 written, 1 the wiki folder fails its checks, 2 usage error.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:repo_check/repo_check.dart';

void main(List<String> arguments) {
  exitCode = run(arguments);
}

/// Exports the wiki and returns the exit code.
int run(List<String> arguments, {StringSink? out, StringSink? err}) {
  final StringSink stdoutSink = out ?? stdout;
  final StringSink stderrSink = err ?? stderr;
  final parser = ArgParser()
    ..addOption('root', defaultsTo: '.', help: 'Repository root.')
    ..addOption('out', help: 'Folder to write the pages to (created).')
    ..addOption(
      'repository-url',
      defaultsTo: 'https://github.com/radiofreelove/chairside',
      help: 'The repository whose wiki and files the links point at.',
    )
    ..addOption('branch', defaultsTo: 'main', help: 'Branch for file links.')
    ..addFlag('help', abbr: 'h', negatable: false);

  final ArgResults options;
  try {
    options = parser.parse(arguments);
  } on FormatException catch (error) {
    stderrSink.writeln('${error.message}\n\n${parser.usage}');
    return 2;
  }
  if (options.flag('help')) {
    stdoutSink.writeln(parser.usage);
    return 0;
  }
  final outPath = options.option('out');
  if (outPath == null || outPath.isEmpty) {
    stderrSink.writeln('--out is required.\n\n${parser.usage}');
    return 2;
  }

  final repo = Repo.scan(options.option('root')!);
  final findings = runChecks(
    repo,
    checks: [WikiCheck(), MarkdownLinksCheck(), HouseStyleCheck()],
  ).where((f) => f.path.startsWith('${Wiki.folder}/')).toList();
  if (findings.isNotEmpty) {
    for (final finding in findings) {
      stderrSink.writeln(finding.format());
    }
    return 1;
  }
  final pages = exportWiki(
    repo,
    repositoryUrl: options.option('repository-url')!,
    branch: options.option('branch')!,
  );
  if (pages.isEmpty) {
    stderrSink.writeln('No pages in ${Wiki.folder}/.');
    return 1;
  }
  final dir = Directory(outPath)..createSync(recursive: true);
  for (final MapEntry(key: name, value: text) in pages.entries) {
    File(p.join(dir.path, name)).writeAsStringSync(text);
  }
  stdoutSink.writeln('Wrote ${pages.length} wiki pages to ${dir.path}.');
  return 0;
}
