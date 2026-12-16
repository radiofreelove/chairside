import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A snapshot of the files in a repository working tree.
///
/// Generated and tool directories (`.git`, `.dart_tool`, `build`, `Pods` and
/// similar) are skipped, so checks see only what a contributor wrote.
final class Repo {
  Repo._(this.root, this.files, this.directories);

  /// Lists every file under [root], skipping generated directories.
  factory Repo.scan(String root) {
    final rootDir = Directory(root).absolute;
    if (!rootDir.existsSync()) {
      throw FileSystemException('Repository root not found', root);
    }
    final files = <String>[];
    final directories = <String>[];
    void walk(Directory dir) {
      final entries = dir.listSync(followLinks: false)
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final entry in entries) {
        final name = p.basename(entry.path);
        final relative = p
            .relative(entry.path, from: rootDir.path)
            .replaceAll(r'\', '/');
        if (entry is Directory) {
          if (skippedDirectories.contains(name) ||
              skippedDirectorySuffixes.any(name.endsWith)) {
            continue;
          }
          directories.add(relative);
          walk(entry);
        } else if (entry is File) {
          files.add(relative);
        }
      }
    }

    walk(rootDir);
    return Repo._(
      rootDir.path,
      List.unmodifiable(files),
      List.unmodifiable(directories),
    );
  }

  /// Directory names never scanned.
  static const skippedDirectories = {
    '.git',
    '.dart_tool',
    '.idea',
    '.vscode',
    '.symlinks',
    '.fvm',
    '.swiftpm',
    '.build',
    '.wrangler',
    '.branches',
    '.temp',
    'build',
    'coverage',
    'ephemeral',
    'node_modules',
    'Pods',
    'DerivedData',
    'xcuserdata',
  };

  /// Directory name suffixes never scanned (built Apple bundles and archives).
  static const skippedDirectorySuffixes = {'.framework', '.xcarchive', '.dSYM'};

  /// File extensions treated as binary without reading them.
  static const binaryExtensions = {
    '.ttf',
    '.otf',
    '.ttc',
    '.woff',
    '.woff2',
    '.png',
    '.jpg',
    '.jpeg',
    '.gif',
    '.webp',
    '.ico',
    '.icns',
    '.pdf',
    '.zip',
    '.gz',
    '.car',
  };

  /// Absolute path of the repository root.
  final String root;

  /// Every scanned file, relative to [root], with forward slashes, sorted.
  final List<String> files;

  /// Every scanned directory, relative to [root], with forward slashes.
  final List<String> directories;

  final Map<String, String?> _textCache = {};

  /// Whether [relative] exists as a file or directory.
  bool exists(String relative) {
    final full = p.join(root, relative);
    return File(full).existsSync() || Directory(full).existsSync();
  }

  /// Raw bytes of [relative].
  List<int> bytes(String relative) =>
      File(p.join(root, relative)).readAsBytesSync();

  /// The file as UTF-8 text, or null if it is binary or not valid UTF-8.
  String? text(String relative) {
    return _textCache.putIfAbsent(relative, () {
      if (binaryExtensions.contains(p.extension(relative).toLowerCase())) {
        return null;
      }
      final data = bytes(relative);
      final probe = data.length < 8000 ? data.length : 8000;
      for (var i = 0; i < probe; i++) {
        if (data[i] == 0) {
          return null;
        }
      }
      try {
        return utf8.decode(data);
      } on FormatException {
        return null;
      }
    });
  }

  /// Files that read as text.
  Iterable<String> get textFiles => files.where((file) => text(file) != null);
}
