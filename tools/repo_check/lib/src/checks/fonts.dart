import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../check.dart';
import '../repo.dart';

/// Every font file is listed in `assets/fonts/fonts.json` with a matching
/// checksum and an allowed license, and nothing in the list is missing.
final class FontsCheck implements Check {
  static const manifestPath = 'assets/fonts/fonts.json';
  static const fontExtensions = {'.ttf', '.otf', '.ttc', '.woff', '.woff2'};
  static const allowedLicenses = {'OFL-1.1'};
  static const requiredKeys = [
    'family',
    'file',
    'sha256',
    'license',
    'license_file',
    'license_sha256',
    'source_url',
    'upstream',
    'retrieved',
  ];

  @override
  String get name => 'fonts';

  @override
  String get description =>
      'Font files match assets/fonts/fonts.json checksums and licenses.';

  @override
  List<Finding> run(Repo repo) {
    final findings = <Finding>[];
    void add(String path, String message) =>
        findings.add(Finding(name, path, message));

    final fontFiles = repo.files
        .where((f) => fontExtensions.contains(p.extension(f).toLowerCase()))
        .toSet();
    final source = repo.files.contains(manifestPath)
        ? repo.text(manifestPath)
        : null;
    if (source == null) {
      for (final font in fontFiles) {
        add(font, 'Font file present but $manifestPath is missing');
      }
      if (fontFiles.isEmpty) {
        add(manifestPath, 'Font manifest is missing');
      }
      return findings;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      add(manifestPath, 'Not valid JSON: ${error.message}');
      return findings;
    }
    final entries = decoded is Map<String, Object?> ? decoded['fonts'] : null;
    if (entries is! List<Object?>) {
      add(manifestPath, 'Expected an object with a "fonts" list');
      return findings;
    }

    final listed = <String>{};
    for (final (index, entry) in entries.indexed) {
      final label = '$manifestPath fonts[$index]';
      if (entry is! Map<String, Object?>) {
        add(manifestPath, '$label is not an object');
        continue;
      }
      final missing = requiredKeys.where(
        (k) => entry[k] is! String || (entry[k]! as String).isEmpty,
      );
      if (missing.isNotEmpty) {
        add(manifestPath, '$label is missing ${missing.join(', ')}');
        continue;
      }
      final file = entry['file']! as String;
      final licenseFile = entry['license_file']! as String;
      final license = entry['license']! as String;
      listed.add(file);
      if (!allowedLicenses.contains(license)) {
        add(
          manifestPath,
          '$label has license $license; allowed: ${allowedLicenses.join(', ')}',
        );
      }
      if (!(entry['source_url']! as String).startsWith('https://')) {
        add(manifestPath, '$label source_url must be https');
      }
      _verify(repo, file, entry['sha256']! as String, add);
      _verify(repo, licenseFile, entry['license_sha256']! as String, add);
    }
    for (final font in fontFiles.difference(listed)) {
      add(font, 'Font file is not listed in $manifestPath');
    }
    return findings;
  }

  void _verify(
    Repo repo,
    String path,
    String expected,
    void Function(String, String) add,
  ) {
    if (!repo.files.contains(path)) {
      add(path, 'Listed in $manifestPath but missing');
      return;
    }
    final actual = sha256.convert(repo.bytes(path)).toString();
    if (actual != expected.toLowerCase()) {
      add(path, 'sha256 is $actual but $manifestPath says $expected');
    }
  }
}
