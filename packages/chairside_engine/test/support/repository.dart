import 'dart:io';

import 'package:path/path.dart' as p;

/// The top folder of the repository.
///
/// Tests run from a package folder or from the workspace root, so this walks
/// up until it finds the shared configuration.
String repositoryRoot() {
  var folder = Directory.current.absolute;
  while (!File(p.join(folder.path, 'config', 'design_tokens.json'))
      .existsSync()) {
    final parent = folder.parent;
    if (parent.path == folder.path) {
      throw StateError('No repository above ${Directory.current.path}.');
    }
    folder = parent;
  }
  return folder.path;
}

/// Copies [paths] from the repository into a new temporary folder.
///
/// A path may be a file or a folder. The caller deletes the copy.
Directory copyOfRepository(List<String> paths) {
  final root = repositoryRoot();
  final copy = Directory.systemTemp.createTempSync('chairside_test_');
  for (final path in paths) {
    final source = p.join(root, path);
    if (File(source).existsSync()) {
      _copy(File(source), p.join(copy.path, path));
      continue;
    }
    for (final file in Directory(source).listSync(recursive: true)) {
      if (file is File) {
        _copy(file, p.join(copy.path, p.relative(file.path, from: root)));
      }
    }
  }
  return copy;
}

void _copy(File file, String to) {
  Directory(p.dirname(to)).createSync(recursive: true);
  file.copySync(to);
}
