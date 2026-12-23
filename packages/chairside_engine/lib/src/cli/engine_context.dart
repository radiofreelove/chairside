import 'dart:io';

import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// Everything outside the program that a command may touch.
///
/// Tests pass their own folder, variables, and output, so no command reads the
/// real environment behind their back.
@immutable
final class EngineContext {
  /// Creates a context.
  const EngineContext({
    required this.root,
    required this.environment,
    required this.out,
    required this.err,
  });

  /// The context of the running process.
  factory EngineContext.fromProcess() => EngineContext(
    root: findRepositoryRoot(Directory.current),
    environment: Platform.environment,
    out: stdout,
    err: stderr,
  );

  /// The top folder of the repository.
  final Directory root;

  /// The environment variables.
  final Map<String, String> environment;

  /// Where results go.
  final StringSink out;

  /// Where problems go.
  final StringSink err;

  /// The file at [path], which is relative to [root] and uses `/`.
  File file(String path) => File(p.joinAll([root.path, ...path.split('/')]));

  /// The folder at [path], which is relative to [root] and uses `/`.
  Directory folder(String path) =>
      Directory(p.joinAll([root.path, ...path.split('/')]));
}

/// The repository that holds [from], or [from] itself when there is none.
Directory findRepositoryRoot(Directory from) {
  for (var folder = from.absolute; ; folder = folder.parent) {
    if (File(p.join(folder.path, 'config', 'design_tokens.json'))
        .existsSync()) {
      return folder;
    }
    if (folder.parent.path == folder.path) return from.absolute;
  }
}
