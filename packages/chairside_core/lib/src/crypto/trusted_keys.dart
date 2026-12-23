import 'dart:typed_data';

import 'encoding.dart';
import 'trusted_keys.g.dart';

/// The public keys that may sign an edition, by key id.
///
/// Code generation writes them from `config/edition_keys.json`.
final Map<String, Uint8List> trustedEditionKeys = Map.unmodifiable({
  for (final MapEntry(key: id, value: key) in trustedEditionKeysBase64.entries)
    id: decodeStrictBase64(key)!,
});
