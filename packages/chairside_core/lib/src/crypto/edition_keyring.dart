import 'dart:convert';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../model/edition_format_exception.dart';
import '../model/json_object.dart';
import '../model/wire_patterns.dart';
import 'ed25519.dart';
import 'encoding.dart';

/// The id of the key that signs test files.
///
/// Its private half is printed in this repository, so nothing may ever trust
/// it.
const testEditionKeyId = '2000-01';

/// The public half of the test key, in standard base64.
const testEditionPublicKey = 'Q/I7RXw4VTFLQ9PTerITLxGGBz117fj99Jy35nSXaEM=';

/// The planned signing keys, read from `config/edition_keys.json`.
@immutable
final class EditionKeyring {
  const EditionKeyring._({
    required this.activeKeyId,
    required this.nextKeyId,
    required this.placeholderKeyIds,
    required this.trustedKeys,
  });

  /// Reads the key file.
  ///
  /// Throws an [EditionFormatException] for a broken, repeated, or missing key,
  /// and for the public test key under any name.
  factory EditionKeyring.parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw EditionFormatException('', 'not JSON: ${error.message}');
    }
    final json = JsonObject.of(decoded)
      ..constantText('format', 'chairside.edition-keys')
      ..constantInteger('version', 1);
    final activeKeyId = json.text('active_key_id');
    final nextKeyId = json.text('next_key_id');
    final placeholders = json.texts('placeholder_key_ids').toSet();
    final entries = json.object('keys');

    final keys = <String, Uint8List>{};
    for (final id in entries.raw.keys) {
      if (!isKeyId(id)) entries.fail(id, 'not a YYYY-MM key id');
      if (id == testEditionKeyId) entries.fail(id, 'the public test key');
      final encoded = entries.text(id);
      if (encoded == testEditionPublicKey) {
        entries.fail(id, 'the public test key');
      }
      final key = decodeStrictBase64(encoded);
      if (key == null || key.length != ed25519PublicKeyLength) {
        entries.fail(id, 'not a 32-byte key in standard base64');
      }
      if (!placeholders.contains(id) && !isCanonicalPointEncoding(key)) {
        entries.fail(id, 'not an Ed25519 public key');
      }
      if (keys.values.any((other) => _sameBytes(other, key))) {
        entries.fail(id, 'repeats another key');
      }
      keys[id] = key;
    }

    if (!keys.containsKey(activeKeyId)) json.fail('active_key_id', 'no key');
    if (!keys.containsKey(nextKeyId)) json.fail('next_key_id', 'no key');
    if (!placeholders.every(keys.containsKey)) {
      json.fail('placeholder_key_ids', 'names a key that is not listed');
    }
    return EditionKeyring._(
      activeKeyId: activeKeyId,
      nextKeyId: nextKeyId,
      placeholderKeyIds: Set.unmodifiable(placeholders),
      trustedKeys: Map.unmodifiable({
        for (final MapEntry(key: id, value: key) in keys.entries)
          if (!placeholders.contains(id)) id: key,
      }),
    );
  }

  /// The key that signs editions now.
  final String activeKeyId;

  /// The key that takes over next, already trusted by released apps.
  final String nextKeyId;

  /// Slots that still wait for the owner's real public key.
  final Set<String> placeholderKeyIds;

  /// The keys that may sign an edition, without any placeholder.
  final Map<String, Uint8List> trustedKeys;

  /// Whether the active key is a real one.
  bool get isReady => trustedKeys.containsKey(activeKeyId);
}

bool _sameBytes(Uint8List a, Uint8List b) =>
    const ListEquality<int>().equals(a, b);
