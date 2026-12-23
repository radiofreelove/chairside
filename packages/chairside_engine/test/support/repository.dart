import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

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

/// Makes a small repository that holds nothing but [files], by path.
///
/// Its folder is gone when the test ends.
Directory newRepository(Map<String, String> files) {
  final folder = Directory.systemTemp.createTempSync('chairside_test_');
  addTearDown(() => folder.deleteSync(recursive: true));
  final made = Process.runSync('git', [
    'init',
    '--quiet',
  ], workingDirectory: folder.path);
  expect(made.exitCode, 0, reason: '${made.stderr}');
  for (final MapEntry(key: path, value: text) in files.entries) {
    File(p.join(folder.path, path))
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
  }
  return folder;
}

void _copy(File file, String to) {
  Directory(p.dirname(to)).createSync(recursive: true);
  file.copySync(to);
}
