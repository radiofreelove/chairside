import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../models/content_models.dart';

/// Error thrown when cryptographic edition or audio verification fails.
final class EditionVerificationException implements Exception {
  /// Creates a verification exception with a clear diagnostic message.
  const EditionVerificationException(this.message);

  /// Human-readable reason verification failed.
  final String message;

  @override
  String toString() => 'EditionVerificationException: $message';
}

/// Computes lowercase hex SHA-256 of [bytes].
Future<String> sha256Hex(List<int> bytes) async {
  final digest = await Sha256().hash(bytes);
  final buffer = StringBuffer();
  for (final byte in digest.bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

/// Constant-time byte or ASCII string comparison to prevent timing leaks.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// Verifies Ed25519-signed editions and SHA-256 audio clips fail-closed.
final class EditionVerifier {
  /// Creates a verifier bound to a trusted [keySet].
  EditionVerifier({required this.keySet, Ed25519? algorithm})
    : _ed25519 = algorithm ?? Ed25519();

  /// Trusted public key ring.
  final EditionKeySet keySet;
  final Ed25519 _ed25519;

  /// Verifies the Ed25519 signature over raw payload bytes BEFORE JSON decoding,
  /// then checks the monotonic [lastAcceptedPublishedAt] anti-rollback watermark.
  Future<EditionPayload> verifyAndDecode({
    required Uint8List rawEnvelopeBytes,
    DateTime? lastAcceptedPublishedAt,
  }) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(rawEnvelopeBytes));
    } catch (_) {
      throw const EditionVerificationException(
        'Envelope is not valid UTF-8 JSON.',
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw const EditionVerificationException(
        'Envelope must be a JSON object.',
      );
    }
    final envelope = EditionEnvelope.fromJson(decoded);
    final pubKeyBase64 = keySet.keys[envelope.keyId];
    if (pubKeyBase64 == null) {
      throw EditionVerificationException(
        'Unknown signing key_id: ${envelope.keyId}.',
      );
    }

    final Uint8List pubKeyBytes;
    final Uint8List payloadBytes;
    final Uint8List sigBytes;
    try {
      pubKeyBytes = base64Decode(pubKeyBase64);
      payloadBytes = base64Decode(envelope.payloadBase64);
      sigBytes = base64Decode(envelope.signatureBase64);
    } catch (_) {
      throw const EditionVerificationException(
        'Base64 decoding failed on envelope fields.',
      );
    }
    if (pubKeyBytes.length != 32 || sigBytes.length != 64) {
      throw const EditionVerificationException(
        'Unexpected Ed25519 key or signature length.',
      );
    }

    final ok = await _ed25519.verify(
      payloadBytes,
      signature: Signature(
        sigBytes,
        publicKey: SimplePublicKey(pubKeyBytes, type: KeyPairType.ed25519),
      ),
    );
    if (!ok) {
      throw const EditionVerificationException(
        'Ed25519 signature verification failed.',
      );
    }

    final Object? payloadJson;
    try {
      payloadJson = jsonDecode(utf8.decode(payloadBytes));
    } catch (_) {
      throw const EditionVerificationException(
        'Signed payload is not valid UTF-8 JSON.',
      );
    }
    if (payloadJson is! Map<String, Object?>) {
      throw const EditionVerificationException(
        'Signed payload must be a JSON object.',
      );
    }

    final payload = EditionPayload.fromJson(payloadJson);
    if (lastAcceptedPublishedAt != null &&
        payload.publishedAt.isBefore(lastAcceptedPublishedAt.toUtc())) {
      throw EditionVerificationException(
        'Anti-rollback rejected ${payload.publishedAt.toIso8601String()} '
        'earlier than ${lastAcceptedPublishedAt.toUtc().toIso8601String()}.',
      );
    }
    return payload;
  }

  /// Verifies that downloaded `.m4a` bytes match [expectedSha256Hex] before playback.
  Future<bool> verifyAudioBytes(
    List<int> audioBytes,
    String expectedSha256Hex,
  ) async {
    final normalized = expectedSha256Hex.toLowerCase();
    if (normalized.length != 64) return false;
    final actual = await sha256Hex(audioBytes);
    return constantTimeEquals(utf8.encode(actual), utf8.encode(normalized));
  }
}

/// Signs edition payloads using an Ed25519 seed or OpenSSL PKCS#8 PEM key.
final class EditionSigner {
  /// Creates a signer from a 32-byte raw seed.
  EditionSigner._({required this.keyId, required List<int> seedBytes})
    : _seedBytes = Uint8List.fromList(seedBytes);

  /// Creates a signer directly from a raw 32-byte Ed25519 seed.
  factory EditionSigner.fromSeed({
    required String keyId,
    required List<int> seedBytes,
  }) {
    if (seedBytes.length != 32) {
      throw ArgumentError.value(
        seedBytes.length,
        'seedBytes',
        'Must be 32 bytes.',
      );
    }
    return EditionSigner._(keyId: keyId, seedBytes: seedBytes);
  }

  /// Creates a signer from an OpenSSL PKCS#8 Ed25519 PEM private key string.
  factory EditionSigner.fromPkcs8Pem({
    required String keyId,
    required String pem,
  }) {
    final body = pem
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty && !line.startsWith('-----'))
        .join();
    final Uint8List der;
    try {
      der = base64Decode(body);
    } catch (_) {
      throw const FormatException(
        'Invalid RFC 8410 Ed25519 PKCS#8 private key.',
      );
    }
    // RFC 8410 Ed25519 PKCS#8 v1 (48 bytes) or v2 with optional attributes/publicKey:
    // 30 <len> 02 01 <00|01> 30 05 06 03 2b 65 70 04 22 04 20 <32-byte seed>
    if (der.length < 48 ||
        der[0] != 0x30 ||
        der[2] != 0x02 ||
        der[3] != 0x01 ||
        (der[4] != 0x00 && der[4] != 0x01)) {
      throw const FormatException(
        'Invalid RFC 8410 Ed25519 PKCS#8 private key.',
      );
    }
    const ed25519AlgIdAndKeyHeader = <int>[
      0x30,
      0x05,
      0x06,
      0x03,
      0x2b,
      0x65,
      0x70,
      0x04,
      0x22,
      0x04,
      0x20,
    ];
    for (var i = 0; i < ed25519AlgIdAndKeyHeader.length; i++) {
      if (der[5 + i] != ed25519AlgIdAndKeyHeader[i]) {
        throw const FormatException(
          'Invalid RFC 8410 Ed25519 PKCS#8 private key.',
        );
      }
    }
    const seedOffset = 16;
    if (der.length < seedOffset + 32) {
      throw const FormatException(
        'Invalid RFC 8410 Ed25519 PKCS#8 private key.',
      );
    }
    final seed = der.sublist(seedOffset, seedOffset + 32);
    return EditionSigner._(keyId: keyId, seedBytes: seed);
  }

  /// Identifier matching `config/edition_keys.json`.
  final String keyId;
  final Uint8List _seedBytes;
  final Ed25519 _ed25519 = Ed25519();

  /// Returns the base64-encoded 32-byte Ed25519 public key.
  Future<String> publicKeyBase64() async {
    final kp = await _ed25519.newKeyPairFromSeed(_seedBytes);
    final pub = await kp.extractPublicKey();
    return base64Encode(pub.bytes);
  }

  /// Signs [payload] bytes deterministically and returns an [EditionEnvelope].
  Future<EditionEnvelope> signPayload(EditionPayload payload) async {
    final payloadBytes = utf8.encode(jsonEncode(payload.toJson()));
    return signBytes(payloadBytes);
  }

  /// Signs raw [payloadBytes] and returns an [EditionEnvelope].
  Future<EditionEnvelope> signBytes(List<int> payloadBytes) async {
    final kp = await _ed25519.newKeyPairFromSeed(_seedBytes);
    final sig = await _ed25519.sign(payloadBytes, keyPair: kp);
    return EditionEnvelope(
      keyId: keyId,
      payloadBase64: base64Encode(payloadBytes),
      signatureBase64: base64Encode(sig.bytes),
    );
  }
}
