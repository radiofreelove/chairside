/// Signing an edition with the Ed25519 key in the EDITION_SIGNING_KEY secret.
///
/// OpenSSL does the signing, so the private key is only ever read by
/// OpenSSL from a file the workflow writes with owner-only permissions and
/// deletes after use. Dart code never holds the private key. The signature
/// is then checked with the same verification code the app runs
/// (`checkEditionSignature` in chairside_model) before anything is written.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_model/chairside_model.dart';

/// Signing went wrong. The message names the step, never key material.
final class SigningException implements Exception {
  const SigningException(this.message);

  final String message;

  @override
  String toString() => 'SigningException: $message';
}

/// Something that holds an Ed25519 private key.
abstract interface class EditionSigner {
  /// The raw 32-byte public key.
  Future<Uint8List> publicKey();

  /// The 64-byte Ed25519 signature of [message].
  Future<Uint8List> sign(List<int> message);
}

/// The length of a raw Ed25519 public key.
const int _publicKeyBytes = 32;

/// The DER prefix of an Ed25519 public key (SubjectPublicKeyInfo, RFC 8410).
const List<int> _ed25519SpkiPrefix = [
  0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, //
  0x70, 0x03, 0x21, 0x00,
];

/// Signs with the OpenSSL command line (OpenSSL 3), from a PEM private key
/// file.
final class OpenSslSigner implements EditionSigner {
  OpenSslSigner(this.keyPath, {this.openssl = 'openssl'});

  /// The PEM private key file.
  final String keyPath;

  /// The OpenSSL program.
  final String openssl;

  Future<Uint8List> _run(List<String> arguments, String step) async {
    final ProcessResult result;
    try {
      result = await Process.run(openssl, arguments, stdoutEncoding: null);
    } on ProcessException {
      throw SigningException('OpenSSL could not be started to $step');
    }
    if (result.exitCode != 0) {
      throw SigningException(
        'OpenSSL could not $step (exit ${result.exitCode})',
      );
    }
    return Uint8List.fromList(result.stdout as List<int>);
  }

  @override
  Future<Uint8List> publicKey() async {
    if (!File(keyPath).existsSync()) {
      throw const SigningException('The signing key file is missing');
    }
    final der = await _run([
      'pkey',
      '-in',
      keyPath,
      '-pubout',
      '-outform',
      'DER',
    ], 'read the signing key');
    final prefixLength = _ed25519SpkiPrefix.length;
    if (der.length != prefixLength + _publicKeyBytes) {
      throw const SigningException('The signing key is not an Ed25519 key');
    }
    for (var i = 0; i < prefixLength; i++) {
      if (der[i] != _ed25519SpkiPrefix[i]) {
        throw const SigningException('The signing key is not an Ed25519 key');
      }
    }
    return Uint8List.sublistView(der, prefixLength);
  }

  @override
  Future<Uint8List> sign(List<int> message) async {
    if (message.isEmpty) {
      throw const SigningException('There is nothing to sign');
    }
    final dir = await Directory.systemTemp.createTemp('chairside_sign_');
    try {
      final input = File('${dir.path}/payload.json');
      await input.writeAsBytes(message, flush: true);
      final signature = await _run([
        'pkeyutl',
        '-sign',
        '-inkey',
        keyPath,
        '-rawin',
        '-in',
        input.path,
      ], 'sign the edition');
      if (signature.length != signatureBytes) {
        throw const SigningException(
          'OpenSSL returned a signature of the wrong length',
        );
      }
      return signature;
    } finally {
      await dir.delete(recursive: true);
    }
  }
}

/// The key ID under which [keys] lists [publicKey].
///
/// Throws [SigningException] when the app does not trust the key: an
/// edition signed with it would be rejected by every reader.
String keyIdFor(List<int> publicKey, Map<String, String> keys) {
  final encoded = base64.encode(publicKey);
  final ids = [
    for (final MapEntry(:key, :value) in keys.entries)
      if (value == encoded) key,
  ]..sort();
  if (ids.isEmpty) {
    throw const SigningException(
      'The signing key is not one the app trusts. Add its public key to '
      'trustedEditionKeys and config/edition_keys.json and ship the app '
      'first (docs/operations.md, rotating the signing key).',
    );
  }
  // A key listed twice is a mistake; the newest ID is the one to use.
  return ids.last;
}

/// Signs [edition] and wraps it in the envelope, then checks the signature
/// with the app's own code against [keys].
Future<SignedEditionEnvelope> signEdition(
  Edition edition,
  EditionSigner signer, {
  Map<String, String> keys = trustedEditionKeys,
}) async {
  final payload = edition.toPayloadBytes();
  final keyId = keyIdFor(await signer.publicKey(), keys);
  final envelope = SignedEditionEnvelope(
    keyId: keyId,
    payload: payload,
    signature: await signer.sign(payload),
  );
  try {
    checkEditionSignature(envelope, keys: keys);
  } on EditionFormatException {
    throw const SigningException(
      'The new signature does not verify; nothing was written',
    );
  }
  return envelope;
}
