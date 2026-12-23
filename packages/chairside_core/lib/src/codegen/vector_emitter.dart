import 'dart:convert';

import '../design/design_tokens.dart';
import 'design_vectors.dart';
import 'edition_vectors.dart';
import 'reader_vectors.dart';
import 'signature_vectors.dart';

/// Writes the shared test vectors, by path.
///
/// The same files are read by `vectors_test.dart` and by
/// `ChairsideCoreParityTests.swift`, which is how two languages are held to
/// one contract.
Future<Map<String, String>> emitTestVectors(DesignTokens tokens) async {
  final files = <String, Map<String, Object?>>{
    'ed25519_rfc8032': signatureVectors(),
    'edition_valid_full': await validEditionVectors(),
    'edition_retracted': await retractedEditionVectors(),
    'edition_invalid_cases': await invalidEditionVectors(),
    'reader_filter_visit_prep': await readerVectors(),
    'design_wcag_vectors': designVectors(tokens),
  };
  return {
    for (final MapEntry(key: name, value: json) in files.entries)
      'test_vectors/$name.json':
          '${const JsonEncoder.withIndent('  ').convert(json)}\n',
  };
}
