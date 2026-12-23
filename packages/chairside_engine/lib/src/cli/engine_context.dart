import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../http/api_client.dart';
import '../http/safe_http.dart';
import '../logging/public_exception.dart';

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
    required this.newPages,
    required this.wait,
    required this.now,
    required this.elapsed,
    required this.newId,
  });

  /// The context of the running process.
  factory EngineContext.fromProcess() {
    final sinceStart = Stopwatch()..start();
    return EngineContext(
      root: findRepositoryRoot(Directory.current),
      environment: Platform.environment,
      out: stdout,
      err: stderr,
      newClient: http.Client.new,
      newPages: SafeHttpClient.new,
      wait: Future<void>.delayed,
      now: DateTime.timestamp,
      elapsed: () => sinceStart.elapsed,
      newId: randomUuid,
    );
  }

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

  /// Opens a reader for the public pages that a command needs.
  final PageFetcher Function() newPages;

  /// Pauses between two tries.
  final Wait wait;

  /// The time in UTC.
  final DateTime Function() now;

  /// How long the program has been running.
  final Duration Function() elapsed;

  /// Makes an id that nothing else has.
  final String Function() newId;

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
final class MissingVariableException implements PublicException {
  /// Creates an exception for the variable [name].
  const MissingVariableException(this.name);

  /// The variable.
  final String name;

  @override
  String toString() => 'Set the environment variable $name.';
}

/// A random version 4 UUID in lowercase.
String randomUuid() {
  final random = Random.secure();
  final bytes = [for (var i = 0; i < 16; i++) random.nextInt(256)];
  bytes[6] = bytes[6] & 0x0f | 0x40;
  bytes[8] = bytes[8] & 0x3f | 0x80;
  final hex = [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')]
      .join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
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
