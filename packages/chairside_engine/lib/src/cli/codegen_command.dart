import 'dart:io';
import 'dart:typed_data';

import 'package:args/command_runner.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/codegen.dart';
import 'package:collection/collection.dart';
import 'package:path/path.dart' as p;

import 'engine_context.dart';

/// Writes the code, styles, fonts, and test vectors that come from
/// `config/` and `chairside_core`, or checks that they are up to date.
final class CodegenCommand extends Command<int> {
  /// Creates the command.
  CodegenCommand(this._context) {
    argParser.addFlag(
      'check',
      negatable: false,
      help: 'Change nothing, and fail when a generated file is out of date.',
    );
  }

  final EngineContext _context;

  @override
  String get name => 'codegen';

  @override
  String get description =>
      'Write the generated CSS, Dart, Swift, fonts, and test vectors.';

  @override
  Future<int> run() async {
    final Map<String, Uint8List> files;
    try {
      files = await generateFiles(_readInputs());
    } on CodegenException catch (error) {
      _context.err.writeln(error.message);
      return 1;
    } on EditionFormatException catch (error) {
      _context.err.writeln('A file in config/ is broken: $error');
      return 1;
    }

    final leftovers = _leftovers(files.keys.toSet());
    for (final path in leftovers) {
      _context.err.writeln('$path is not generated any more. Delete it.');
    }
    if (argResults!.flag('check')) {
      final problems = [
        for (final MapEntry(key: path, value: bytes) in files.entries)
          ?_difference(path, bytes),
      ];
      problems.forEach(_context.err.writeln);
      if (problems.isNotEmpty) {
        _context.err.writeln(
          'Run `dart run chairside_engine codegen` and commit the result.',
        );
      }
      if (problems.isNotEmpty || leftovers.isNotEmpty) return 1;
      _context.out.writeln('${files.length} generated files are up to date.');
      return 0;
    }

    var written = 0;
    for (final MapEntry(key: path, value: bytes) in files.entries) {
      if (_difference(path, bytes) == null) continue;
      _context.file(path)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(bytes);
      _context.out.writeln('Wrote $path.');
      written++;
    }
    _context.out.writeln(
      '$written of ${files.length} generated files changed.',
    );
    return leftovers.isEmpty ? 0 : 1;
  }

  CodegenInputs _readInputs() {
    final tokens = _context.file(designTokensPath).readAsStringSync();
    return CodegenInputs(
      designTokens: tokens,
      editionKeys: _context.file(editionKeysPath).readAsStringSync(),
      fonts: {
        for (final path in fontFilePaths(tokens))
          if (_context.file(path) case final file when file.existsSync())
            path: file.readAsBytesSync(),
      },
    );
  }

  /// What is wrong with the file at [path], or null when it holds [expected].
  String? _difference(String path, Uint8List expected) {
    final file = _context.file(path);
    if (!file.existsSync()) return '$path is missing.';
    final actual = file.readAsBytesSync();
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

  /// Files in folders that only code generation writes to, but that it did not
  /// write this time.
  List<String> _leftovers(Set<String> generated) => [
    for (final folder in generatedFolders)
      if (_context.folder(folder) case final directory
          when directory.existsSync())
        for (final file in directory.listSync(recursive: true))
          if (file is File)
            if (p
                    .split(p.relative(file.path, from: _context.root.path))
                    .join('/')
                case final path when !generated.contains(path))
              path,
  ]..sort();
}
