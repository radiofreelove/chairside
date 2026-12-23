import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../crypto/edition_keyring.dart';
import '../design/design_tokens.dart';
import '../design/token_validator.dart';
import 'color_set_emitter.dart';
import 'css_emitter.dart';
import 'flutter_emitter.dart';
import 'icon_emitter.dart';
import 'swift_emitter.dart';
import 'trusted_keys_emitter.dart';
import 'vector_emitter.dart';

/// The one file that holds every color, size, and duration.
const designTokensPath = 'config/design_tokens.json';

/// The planned signing keys.
const editionKeysPath = 'config/edition_keys.json';

/// The color that the iOS launch screen shows.
const launchBackgroundPath =
    'ios/Chairside/Resources/Assets.xcassets/LaunchBackground.colorset/'
    'Contents.json';

/// Folders that hold generated files and nothing else.
const generatedFolders = [
  'apps/chairside_flutter/fonts',
  'apps/chairside_flutter/lib/generated',
  'apps/chairside_site/web/fonts',
  'ios/Chairside/Generated',
  'ios/Chairside/Resources/Assets.xcassets/LaunchBackground.colorset',
  'ios/Chairside/Resources/Fonts',
  'test_vectors',
];

/// Everything that code generation reads.
@immutable
final class CodegenInputs {
  /// Creates the inputs from file contents.
  const CodegenInputs({
    required this.designTokens,
    required this.editionKeys,
    required this.fonts,
  });

  /// The text of [designTokensPath].
  final String designTokens;

  /// The text of [editionKeysPath].
  final String editionKeys;

  /// The font files, by the paths that [fontFilePaths] lists.
  final Map<String, Uint8List> fonts;
}

/// Thrown when the inputs must not be turned into code.
final class CodegenException implements Exception {
  /// Creates an exception.
  const CodegenException(this.message);

  /// What is wrong and where.
  final String message;

  @override
  String toString() => message;
}

/// The paths of the font files that [designTokens] names.
List<String> fontFilePaths(String designTokens) => [
  for (final font in DesignTokens.parse(designTokens).fonts.values)
    for (final extension in ['ttf', 'woff2'])
      'assets/fonts/${font.file}.$extension',
];

/// Every generated file, by its path in the repository.
///
/// The same inputs always give the same bytes. Throws a [CodegenException]
/// when the tokens break a design rule or a font is missing.
Future<Map<String, Uint8List>> generateFiles(CodegenInputs inputs) async {
  final tokens = DesignTokens.parse(inputs.designTokens);
  final problems = validateDesignTokens(tokens);
  if (problems.isNotEmpty) {
    throw CodegenException('$designTokensPath: ${problems.join(' ')}');
  }
  final keyring = EditionKeyring.parse(inputs.editionKeys);

  final texts = <String, String>{
    'apps/chairside_site/web/styles/tokens.g.css': emitCss(tokens),
    'apps/chairside_site/web/assets/favicon.svg': emitIconSvg(
      tokens.icon,
      IconLook.standard,
    ),
    'apps/chairside_flutter/lib/generated/design_tokens.g.dart':
        emitFlutterTokens(tokens),
    'ios/Chairside/Generated/ChairsideContract.swift': emitSwiftContract(
      tokens,
      keyring,
    ),
    launchBackgroundPath: emitLaunchBackground(tokens),
    'packages/chairside_core/lib/src/crypto/trusted_keys.g.dart':
        emitTrustedKeys(keyring),
    ...await emitTestVectors(tokens),
  };

  Uint8List font(String path) =>
      inputs.fonts[path] ?? (throw CodegenException('$path is missing.'));
  return {
    for (final MapEntry(key: path, value: text) in texts.entries)
      path: utf8.encode(text),
    for (final token in tokens.fonts.values)
      for (final (folder, extension) in [
        ('apps/chairside_site/web/fonts', 'woff2'),
        ('apps/chairside_flutter/fonts', 'ttf'),
        ('ios/Chairside/Resources/Fonts', 'ttf'),
      ])
        '$folder/${token.file.split('/').last}.$extension': font(
          'assets/fonts/${token.file}.$extension',
        ),
  };
}
