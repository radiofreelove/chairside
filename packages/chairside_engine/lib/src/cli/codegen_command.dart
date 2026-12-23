import '../docs/codegen_files.dart';
import 'engine_command.dart';

/// Writes the code, styles, fonts, and test vectors that come from
/// `config/` and `chairside_core`, or checks that they are up to date.
final class CodegenCommand extends EngineCommand {
  /// Creates the command.
  CodegenCommand(super.context) {
    argParser.addFlag(
      'check',
      negatable: false,
      help: 'Change nothing, and fail when a generated file is out of date.',
    );
  }

  @override
  String get name => 'codegen';

  @override
  String get description =>
      'Write the generated CSS, Dart, Swift, fonts, and test vectors.';

  @override
  Future<int> run() async {
    final files = await CodegenFiles.of(context.root);
    final count = files.expected.length;
    if (argResults!.flag('check')) {
      final problems = files.problems;
      problems.forEach(context.err.writeln);
      if (problems.isNotEmpty) {
        context.err.writeln(
          'Run `dart run chairside_engine codegen` and commit the result.',
        );
        return 1;
      }
      context.out.writeln('$count generated files are up to date.');
      return 0;
    }

    var written = 0;
    for (final MapEntry(key: path, value: bytes) in files.expected.entries) {
      if (files.difference(path) == null) continue;
      files.file(path)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(bytes);
      context.out.writeln('Wrote $path.');
      written++;
    }
    context.out.writeln('$written of $count generated files changed.');
    files.leftovers.forEach(context.err.writeln);
    return files.leftovers.isEmpty ? 0 : 1;
  }
}
