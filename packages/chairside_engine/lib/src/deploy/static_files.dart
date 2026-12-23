import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:hashlib/hashlib.dart';
import 'package:path/path.dart' as p;

import '../logging/public_exception.dart';

/// Something about a deploy is wrong, so nothing new goes live.
final class DeployException implements PublicException {
  /// Creates an exception with a [message] that is safe to print.
  const DeployException(this.message);

  /// What is wrong.
  final String message;

  @override
  String toString() => message;
}

/// The content type of every kind of file that Chairside publishes.
///
/// There is no type for JavaScript, because the website has none.
const _contentTypes = {
  '.css': 'text/css; charset=utf-8',
  '.html': 'text/html; charset=utf-8',
  '.json': 'application/json',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.txt': 'text/plain; charset=utf-8',
  '.woff2': 'font/woff2',
  '.xml': 'application/xml',
};

/// The largest file that Workers static assets accept.
const maxAssetBytes = 25 * 1024 * 1024;

/// The files of one static Worker and the header rules that go with them.
final class StaticFiles {
  /// Creates a set of files.
  ///
  /// Each key of [files] is an absolute path such as `/index.html`. Throws a
  /// [DeployException] when a file has a type that Chairside never publishes,
  /// or when [headers] is empty: no page may go live without its security
  /// headers.
  StaticFiles({required this.files, required this.headers}) {
    if (files.isEmpty) throw const DeployException('There are no files.');
    if (headers.trim().isEmpty) {
      throw const DeployException('The header rules are empty.');
    }
    for (final MapEntry(key: path, value: bytes) in files.entries) {
      if (!path.startsWith('/')) {
        throw DeployException('$path does not start with "/".');
      }
      if (!_contentTypes.containsKey(p.url.extension(path))) {
        throw DeployException('$path is not a type of file that is published.');
      }
      if (bytes.length > maxAssetBytes) {
        throw DeployException('$path is larger than $maxAssetBytes bytes.');
      }
    }
  }

  /// Reads everything in [folder]. Its `_headers` file holds the header rules
  /// and is not published as a page.
  factory StaticFiles.readFolder(Directory folder) {
    String? headers;
    final files = <String, Uint8List>{};
    final entries = folder.listSync(recursive: true, followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entry in entries) {
      final path =
          '/${p.split(p.relative(entry.path, from: folder.path)).join('/')}';
      switch (entry) {
        case File() when path == '/_headers':
          headers = entry.readAsStringSync();
        case File():
          files[path] = entry.readAsBytesSync();
        case Link():
          throw DeployException('$path is a link. Publish real files only.');
      }
    }
    if (headers == null) {
      throw const DeployException('The folder has no _headers file.');
    }
    return StaticFiles(files: files, headers: headers);
  }

  /// The files by path.
  final Map<String, Uint8List> files;

  /// The text of the `_headers` file.
  final String headers;

  /// The content type of the file at [path].
  static String contentTypeOf(String path) =>
      _contentTypes[p.url.extension(path)]!;
}

/// The name Cloudflare uses for a file with these [bytes] at [path].
///
/// It is the start of the BLAKE3 hash of the base64 text and the extension,
/// the same as Wrangler computes, so files that Cloudflare already holds are
/// not sent again.
String assetHash(String path, Uint8List bytes) {
  final extension = p.url.extension(path);
  final text =
      '${base64Encode(bytes)}'
      '${extension.isEmpty ? '' : extension.substring(1)}';
  return blake3.convert(ascii.encode(text)).hex().substring(0, 32);
}
