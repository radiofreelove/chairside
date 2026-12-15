/// Versioned prompt files in tools/pipeline/prompts.
library;

import 'dart:convert';
import 'dart:io';

import 'package:chairside_rules/chairside_rules.dart' show sha256Hex;

/// One prompt file with the output schema it is used with.
final class PromptFile {
  PromptFile({
    required this.version,
    required this.text,
    required this.schema,
  }) {
    if (!RegExp(r'^[a-z_]+\.v[1-9][0-9]*$').hasMatch(version)) {
      throw ArgumentError.value(version, 'version', 'must look like draft.v1');
    }
    if (text.trim().isEmpty) {
      throw ArgumentError.value(version, 'version', 'prompt text is empty');
    }
  }

  /// For example `draft.v1`, from the file name.
  final String version;

  /// The system instruction.
  final String text;

  /// The JSON schema the model's answer must follow.
  final Map<String, Object?> schema;

  /// The version plus the first 12 hex digits of a SHA-256 over the text
  /// and the schema, for example `draft.v1+3f9a0c1d2b4e`. Stored with every
  /// draft, so a changed prompt or schema is always visible even when the
  /// version number was not bumped.
  String get id =>
      '$version+${sha256Hex('$text\n${jsonEncode(schema)}').substring(0, 12)}';
}

/// Reads `<version>.md` from [directory].
PromptFile loadPrompt(
  Directory directory,
  String version,
  Map<String, Object?> schema,
) {
  final file = File('${directory.path}/$version.md');
  if (!file.existsSync()) {
    throw FileSystemException('Prompt file is missing', file.path);
  }
  return PromptFile(
    version: version,
    text: file.readAsStringSync().trim(),
    schema: schema,
  );
}
