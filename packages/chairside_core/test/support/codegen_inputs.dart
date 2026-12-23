import 'dart:io';

import 'package:chairside_core/codegen.dart';

import 'repository.dart';

/// The committed inputs of code generation.
CodegenInputs committedInputs() {
  final root = repositoryRoot();
  return CodegenInputs(
    designTokens: File('$root/$designTokensPath').readAsStringSync(),
    editionKeys: File('$root/$editionKeysPath').readAsStringSync(),
    fonts: {
      for (final path in fontFilePaths(
        File('$root/$designTokensPath').readAsStringSync(),
      ))
        path: File('$root/$path').readAsBytesSync(),
    },
  );
}
