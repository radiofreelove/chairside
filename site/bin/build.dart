/// Builds readchairside.com into static files. Run from the repository root:
///
///     dart run chairside_site:build
///
/// Output goes to `site/build/site` unless `--output` says otherwise.
/// Exit codes: 0 success, 1 build error, 2 usage error.
library;

import 'dart:io';

import 'package:args/args.dart';
import 'package:chairside_site/chairside_site.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('root', defaultsTo: '.', help: 'Repository root.')
    ..addOption(
      'output',
      help: 'Output directory. Defaults to site/build/site under the root.',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final ArgResults options;
  try {
    options = parser.parse(arguments);
  } on FormatException catch (error) {
    stderr
      ..writeln(error.message)
      ..writeln(parser.usage);
    exitCode = 2;
    return;
  }
  if (options.flag('help')) {
    stdout
      ..writeln('Usage: dart run chairside_site:build [options]')
      ..writeln(parser.usage);
    return;
  }
  final root = options.option('root')!;
  final output =
      options.option('output') ?? p.join(root, 'site', 'build', 'site');
  try {
    final result = await buildSite(
      siteDir: p.join(root, 'site'),
      edgeDir: p.join(root, 'edge'),
      outputDir: output,
    );
    stdout
      ..writeln(
        'Note: a Jaspr warning about a missing client script is expected. The site has no client code.',
      )
      ..writeln('Built ${result.files.length} files into $output:');
    for (final file in result.files) {
      stdout.writeln('  $file');
    }
  } on Object catch (error) {
    stderr.writeln('Build failed: $error');
    exitCode = 1;
  }
}
