/// Checking a signed edition before anything in it is used.
library;

import 'dart:convert';

import 'ed25519.dart';
import 'edition.dart';
import 'envelope.dart';
import 'format_exception.dart';

/// The public keys the app trusts, by key ID, as standard base64 of the raw
/// 32-byte Ed25519 key.
///
/// The app compiles in the current key and the next one, so a rotation needs
/// no emergency release (docs/operations.md, rotating the signing key). The
/// publish job refuses to sign with a key that is not listed here, because
/// the app would reject the edition. This map must equal the `keys` in
/// config/edition_keys.json; a test checks it. The test key `2000-01` must
/// never appear here.
///
/// The first key, `2026-12`, was made on 16 December 2026 (UTC); its private
/// half is only in the `EDITION_SIGNING_KEY` repository secret.
const Map<String, String> trustedEditionKeys = {
  '2026-12': 'zp8r7wjaS+141q+GaOkhepl4BCts8mK4PY5OLPNAWG8=',
};

/// Decodes a public key from [trustedEditionKeys] or a test file.
///
/// Throws [ArgumentError] when the text is not base64 of 32 bytes.
List<int> decodeEditionPublicKey(String base64Text) {
  final List<int> bytes;
  try {
    bytes = base64.decode(base64Text);
  } on FormatException {
    throw ArgumentError.value(base64Text, 'base64Text', 'is not base64');
  }
  if (bytes.length != ed25519PublicKeyBytes) {
    throw ArgumentError.value(
      base64Text,
      'base64Text',
      'must decode to $ed25519PublicKeyBytes bytes',
    );
  }
  return bytes;
}

/// Whether [envelope] carries a valid signature by the key its `key_id`
/// names in [keys].
///
/// Throws [EditionFormatException] at `$.key_id` when [keys] has no such key,
/// and at `$.signature` when the signature does not verify.
void checkEditionSignature(
  SignedEditionEnvelope envelope, {
  Map<String, String> keys = trustedEditionKeys,
}) {
  final keyText = keys[envelope.keyId];
  if (keyText == null) {
    throw EditionFormatException(
      r'$.key_id',
      'names a key the app does not trust: ${envelope.keyId}',
    );
  }
  final verified = ed25519Verify(
    publicKey: decodeEditionPublicKey(keyText),
    message: envelope.payload,
    signature: envelope.signature,
  );
  if (!verified) {
    throw const EditionFormatException(
      r'$.signature',
      'does not verify against the payload',
    );
  }
}

/// Reads the file served at `/edition/v1/latest.json`: checks the envelope,
/// verifies the signature with a trusted key, and only then parses the
/// payload.
///
/// This is the one way the app reads an edition. Any failure throws
/// [EditionFormatException] and the whole file is rejected; nothing from it
/// is used.
Edition readSignedEdition(
  String text, {
  Map<String, String> keys = trustedEditionKeys,
}) {
  final envelope = SignedEditionEnvelope.fromJsonText(text);
  checkEditionSignature(envelope, keys: keys);
  return Edition.fromBytes(envelope.payload);
}
