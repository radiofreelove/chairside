import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/codegen.dart';
import 'package:collection/collection.dart';
import 'package:path/path.dart' as p;

import 'repository_files.dart';

/// The generated files of a repository, next to what they should hold.
final class CodegenFiles {
  const CodegenFiles._(this._root, this.expected);

  final Directory _root;

  /// Everything that code generation writes, by path.
  final Map<String, Uint8List> expected;

  /// Generates everything for the repository in [root], in memory.
  ///
  /// Throws a [RepositoryException] when a setting is broken.
  static Future<CodegenFiles> of(Directory root) async {
    File file(String path) => _fileIn(root, path);
    try {
      final tokens = file(designTokensPath).readAsStringSync();
      return CodegenFiles._(
        root,
        await generateFiles(
          CodegenInputs(
            designTokens: tokens,
            editionKeys: file(editionKeysPath).readAsStringSync(),
            fonts: {
              for (final path in fontFilePaths(tokens))
                if (file(path) case final font when font.existsSync())
                  path: font.readAsBytesSync(),
            },
          ),
        ),
      );
    } on CodegenException catch (error) {
      throw RepositoryException(error.message);
    } on EditionFormatException catch (error) {
      throw RepositoryException('A file in config/ is broken: $error');
    }
  }

  static File _fileIn(Directory root, String path) =>
      File(p.joinAll([root.path, ...path.split('/')]));

  /// The generated file at [path].
  File file(String path) => _fileIn(_root, path);

  /// What is wrong with the file at [path], or null when it is up to date.
  String? difference(String path) {
    if (!file(path).existsSync()) return '$path is missing.';
    final expected = this.expected[path]!;
    final actual = file(path).readAsBytesSync();
    if (const ListEquality<int>().equals(actual, expected)) return null;
    var at = 0;
    while (at < actual.length &&
        at < expected.length &&
        actual[at] == expected[at]) {
      at++;
    }
    final line = actual.take(at).where((byte) => byte == 0x0a).length + 1;
    return '$path differs at line $line.';
  }

  /// What to do about each file in a folder that only code generation writes
  /// to, and that it would not write now.
  List<String> get leftovers => [
    for (final folder in generatedFolders)
      if (Directory(p.join(_root.path, folder)) case final directory
          when directory.existsSync())
        for (final file in directory.listSync(recursive: true))
          if (file is File)
            if (p.split(p.relative(file.path, from: _root.path)).join('/')
                case final path when !expected.containsKey(path))
              '$path is not generated any more. Delete it.',
  ]..sort();

  /// Everything that is missing, different, or left over.
  List<String> get problems => [
    ...leftovers,
    for (final path in expected.keys) ?difference(path),
  ];
}
