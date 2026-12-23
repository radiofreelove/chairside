import 'dart:io';

import 'package:path/path.dart' as p;

import 'chairside_site.dart';

/// Writes the website to a folder.
///
/// Run `dart run chairside_site` from anywhere in the repository. The folder
/// is `build/site` unless the first argument names another one.
Future<void> main(List<String> arguments) async {
  if (arguments.length > 1 || arguments.any((text) => text.startsWith('-'))) {
    stderr.writeln('Usage: dart run chairside_site [folder]');
    exitCode = 64;
    return;
  }
  final root = _repositoryRoot();
  final output = Directory(
    arguments.isEmpty ? p.join(root.path, 'build', 'site') : arguments.single,
  );
  final files = await buildSite(SiteInputs.read(root, now: DateTime.now()));

  // An old page must not stay behind, but a folder that holds something else
  // is never emptied.
  if (output.existsSync() && output.listSync().isNotEmpty) {
    if (!File(p.join(output.path, '_headers')).existsSync()) {
      stderr.writeln(
        '${output.path} holds other files. Choose another folder.',
      );
      exitCode = 1;
      return;
    }
    output.deleteSync(recursive: true);
  }
  for (final MapEntry(key: path, value: bytes) in files.entries) {
    File(p.join(output.path, p.joinAll(path.substring(1).split('/'))))
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
  }
  stdout.writeln('Wrote ${files.length} files to ${output.path}.');
}

Directory _repositoryRoot() {
  for (var folder = Directory.current.absolute; ; folder = folder.parent) {
    if (File(p.join(folder.path, 'config', 'design_tokens.json'))
        .existsSync()) {
      return folder;
    }
    if (folder.path == folder.parent.path) {
      throw StateError('This is not inside the Chairside repository.');
    }
  }
}
