import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../http/api_client.dart';

/// Everything outside the program that a command may touch.
///
/// Tests pass their own folder, variables, network, and output, so no command
/// reaches the real ones behind their back.
@immutable
final class EngineContext {
  /// Creates a context.
  const EngineContext({
    required this.root,
    required this.environment,
    required this.out,
    required this.err,
    required this.newClient,
    required this.wait,
  });

  /// The context of the running process.
  factory EngineContext.fromProcess() => EngineContext(
    root: findRepositoryRoot(Directory.current),
    environment: Platform.environment,
    out: stdout,
    err: stderr,
    newClient: http.Client.new,
    wait: Future<void>.delayed,
  );

  /// The top folder of the repository.
  final Directory root;

  /// The environment variables.
  final Map<String, String> environment;

  /// Where results go.
  final StringSink out;

  /// Where problems go.
  final StringSink err;

  /// Opens a connection pool for the APIs that a command calls.
  final http.Client Function() newClient;

  /// Pauses between two tries.
  final Wait wait;

  /// The value of the environment variable [name].
  ///
  /// Throws a [MissingVariableException] when it is empty or not set.
  String require(String name) {
    final value = environment[name]?.trim() ?? '';
    if (value.isEmpty) throw MissingVariableException(name);
    return value;
  }

  /// The file at [path], which is relative to [root] and uses `/`.
  File file(String path) => File(p.joinAll([root.path, ...path.split('/')]));

  /// The folder at [path], which is relative to [root] and uses `/`.
  Directory folder(String path) =>
      Directory(p.joinAll([root.path, ...path.split('/')]));
}

/// A command needs an environment variable that is not set.
final class MissingVariableException implements Exception {
  /// Creates an exception for the variable [name].
  const MissingVariableException(this.name);

  /// The variable.
  final String name;

  @override
  String toString() => 'Set the environment variable $name.';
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
