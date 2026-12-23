import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'encoding.dart';

/// The length of an Ed25519 public key, in bytes.
const ed25519PublicKeyLength = 32;

/// The length of an Ed25519 signature, in bytes.
const ed25519SignatureLength = 64;

final _algorithm = DartEd25519(sha512: const DartSha512());

/// Checks an Ed25519 signature under the strict reading of RFC 8032.
///
/// Returns false, and never throws, for a wrong length, a public key or `R`
/// value that is not in canonical form, an `S` value that is not below the
/// group order, or a signature that does not match.
Future<bool> verifyEd25519({
  required Uint8List publicKey,
  required Uint8List message,
  required Uint8List signature,
}) async {
  if (publicKey.length != ed25519PublicKeyLength ||
      signature.length != ed25519SignatureLength) {
    return false;
  }
  final r = Uint8List.sublistView(signature, 0, 32);
  final s = Uint8List.sublistView(signature, 32);
  if (!isCanonicalPointEncoding(publicKey) ||
      !isCanonicalPointEncoding(r) ||
      !_isBelowGroupOrder(s)) {
    return false;
  }
  return _algorithm.verify(
    message,
    signature: Signature(
      signature,
      publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519),
    ),
  );
}

/// Whether [encoded] is the one canonical way to write its curve point.
///
/// The `y` coordinate must be below the field prime, 2^255 - 19, and a point
/// whose `x` coordinate is zero must not set the sign bit.
bool isCanonicalPointEncoding(Uint8List encoded) {
  if (encoded.length != 32) return false;
  final signBit = encoded[31] >> 7;
  final y = Uint8List.fromList(encoded)..[31] &= 0x7f;
  if (_compareLittleEndian(y, _fieldPrime) >= 0) return false;
  if (signBit == 0) return true;
  // x is zero exactly when y is 1 or -1.
  return _compareLittleEndian(y, _one) != 0 &&
      _compareLittleEndian(y, _fieldPrimeMinusOne) != 0;
}

bool _isBelowGroupOrder(Uint8List scalar) =>
    _compareLittleEndian(scalar, _groupOrder) < 0;

int _compareLittleEndian(Uint8List a, Uint8List b) {
  for (var i = 31; i >= 0; i--) {
    if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
  }
  return 0;
}

final _one = Uint8List(32)..[0] = 1;
final _fieldPrime = decodeHex('ed${'ff' * 30}7f');
final _fieldPrimeMinusOne = decodeHex('ec${'ff' * 30}7f');
final _groupOrder = decodeHex(
  'edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010',
);

/// Signs messages with an Ed25519 key that stays in memory.
final class Ed25519Signer {
  Ed25519Signer._(this._keyPair, this.publicKey);

  /// Creates a signer from a raw 32-byte secret seed.
  static Future<Ed25519Signer> fromSeed(Uint8List seed) async {
    if (seed.length != 32) {
      throw ArgumentError('An Ed25519 seed has 32 bytes.');
    }
    final keyPair = await _algorithm.newKeyPairFromSeed(seed);
    final publicKey = await keyPair.extractPublicKey();
    return Ed25519Signer._(keyPair, Uint8List.fromList(publicKey.bytes));
  }

  /// Creates a signer from a PKCS #8 PEM file, the form OpenSSL writes.
  ///
  /// Throws a [FormatException] that never repeats any part of the file.
  static Future<Ed25519Signer> fromPkcs8Pem(String pem) async {
    final body = pem
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('-----'))
        .join();
    final Uint8List der;
    try {
      der = base64.decode(body);
    } on FormatException {
      throw const FormatException('The signing key is not valid PEM.');
    }
    if (der.length != _pkcs8Prefix.length + 32) {
      throw const FormatException('The signing key is not an Ed25519 key.');
    }
    for (var i = 0; i < _pkcs8Prefix.length; i++) {
      if (der[i] != _pkcs8Prefix[i]) {
        throw const FormatException('The signing key is not an Ed25519 key.');
      }
    }
    return fromSeed(Uint8List.sublistView(der, _pkcs8Prefix.length));
  }

  /// The fixed DER bytes that come before the seed in an Ed25519 PKCS #8 file.
  static final _pkcs8Prefix = decodeHex('302e020100300506032b657004220420');

  final SimpleKeyPair _keyPair;

  /// The raw 32-byte public key that matches the secret.
  final Uint8List publicKey;

  /// Signs [message] and returns the 64-byte signature.
  Future<Uint8List> sign(Uint8List message) async {
    final signature = await _algorithm.sign(message, keyPair: _keyPair);
    return Uint8List.fromList(signature.bytes);
  }
}
