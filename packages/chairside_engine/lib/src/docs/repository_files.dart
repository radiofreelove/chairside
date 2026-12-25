import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

import '../logging/public_exception.dart';
import 'markdown_page.dart';

/// The files that belong to a repository.
///
/// That is everything that git keeps, and everything new that it would keep.
/// Build output and private files that `.gitignore` names are not part of it.
final class RepositoryFiles {
  /// Lists the files of the repository in [root].
  ///
  /// Throws a [RepositoryException] when git cannot tell.
  factory RepositoryFiles.of(Directory root) {
    final listed = Process.runSync(
      'git',
      const [
        'ls-files',
        '-z',
        '--cached',
        '--others',
        '--exclude-standard',
        '--deduplicate',
      ],
      workingDirectory: root.path,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    if (listed.exitCode != 0) {
      throw RepositoryException(
        'git could not list the files of ${root.path}.',
      );
    }
    final paths = [
      for (final path in (listed.stdout as String).split('\u0000'))
        // A file that somebody deleted a moment ago is still in git's list.
        if (path.isNotEmpty &&
            FileSystemEntity.isFileSync(p.join(root.path, path)))
          path,
    ]..sort();
    return RepositoryFiles._(root, paths);
  }

  RepositoryFiles._(this._root, this.paths);

  final Directory _root;
  final _bytes = <String, Uint8List>{};
  final _texts = <String, String>{};
  final _pages = <String, MarkdownPage>{};

  /// The path of every file, from the top folder and with `/`, in order.
  final List<String> paths;

  late final Set<String> _files = paths.toSet();
  late final Set<String> _folders = {
    for (final path in paths)
      for (
        var folder = p.posix.dirname(path);
        folder != '.';
        folder = p.posix.dirname(folder)
      )
        folder,
  };

  /// Whether there is a file at [path].
  bool hasFile(String path) => _files.contains(path);

  /// Whether there is a folder at [path].
  bool hasFolder(String path) => path == '.' || _folders.contains(path);

  /// The files that [test] picks by path.
  Iterable<String> where(bool Function(String path) test) => paths.where(test);

  /// Everything in the file at [path].
  ///
  /// Throws a [RepositoryException] when there is no such file.
  Uint8List bytes(String path) {
    if (!hasFile(path)) throw RepositoryException('$path is missing.');
    return _bytes[path] ??= File(p.join(_root.path, path)).readAsBytesSync();
  }

  /// The text in the file at [path].
  String text(String path) =>
      _texts[path] ??= utf8.decode(bytes(path), allowMalformed: true);

  /// The settings in the JSON file at [path], as [read] understands them.
  ///
  /// Throws a [RepositoryException] that names the file when it is missing or
  /// broken.
  T settings<T>(String path, T Function(String text) read) {
    try {
      return read(text(path));
    } on EditionFormatException catch (error) {
      final EditionFormatException(path: place, :problem) = error;
      throw RepositoryException(
        '$path: ${place.isEmpty ? '' : '$place: '}$problem',
      );
    } on FormatException {
      throw RepositoryException('$path is not JSON.');
    }
  }

  /// The Markdown page at [path].
  MarkdownPage page(String path) => _pages[path] ??= MarkdownPage(text(path));
}

/// Something is wrong with the repository itself.
final class RepositoryException implements PublicException {
  /// Creates an exception that says [message].
  const RepositoryException(this.message);

  /// What is wrong.
  final String message;

  @override
  String toString() => message;
}
