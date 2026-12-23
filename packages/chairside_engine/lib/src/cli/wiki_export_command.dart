import 'dart:io';

import 'package:path/path.dart' as p;

import '../docs/repository_files.dart';
import '../docs/wiki_export.dart';
import 'engine_command.dart';

/// Writes the pages of `wiki/` for the wiki on GitHub.
final class WikiExportCommand extends EngineCommand {
  /// Creates the command.
  WikiExportCommand(super.context) {
    argParser.addOption('out', help: 'The folder to write the pages to.');
  }

  @override
  String get name => 'wiki-export';

  @override
  String get description =>
      'Write the wiki with links that work on GitHub, for the wiki-sync '
      'workflow.';

  @override
  Future<int> run() async {
    final out = argResults!.option('out') ?? '';
    if (out.isEmpty) usageException('Name a folder with --out.');
    final repository =
        context.environment['GITHUB_REPOSITORY'] ?? 'radiofreelove/chairside';
    final export = WikiExport.of(
      RepositoryFiles.of(context.root),
      repository: repository,
      branch: 'main',
    );
    if (export.problems.isNotEmpty) {
      export.problems.forEach(context.err.writeln);
      context.err.writeln('Nothing was written.');
      return 1;
    }

    final folder = Directory(p.join(context.root.absolute.path, out))
      ..createSync(recursive: true);
    for (final MapEntry(key: name, value: text) in export.pages.entries) {
      File(p.join(folder.path, name)).writeAsStringSync(text);
    }
    context.out.writeln('Wrote ${export.pages.length} pages.');

    final leftovers = [
      for (final file in folder.listSync())
        if (file is File)
          if (p.basename(file.path) case final name
              when name.endsWith('.md') && !export.pages.containsKey(name))
            name,
    ]..sort();
    for (final name in leftovers) {
      context.err.writeln('$name is not a page any more. Delete it.');
    }
    return leftovers.isEmpty ? 0 : 1;
  }
}
