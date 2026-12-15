import 'package:chairside_model/src/ed25519.dart';
import 'package:test/test.dart';

List<int> _bytes(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

/// RFC 8032, section 7.1, tests 1 to 3.
const _vectors = [
  (
    publicKey:
        'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a',
    message: '',
    signature:
        'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
        '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b',
  ),
  (
    publicKey:
        '3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c',
    message: '72',
    signature:
        '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da'
        '085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00',
  ),
  (
    publicKey:
        'fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025',
    message: 'af82',
    signature:
        '6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac'
        '18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a',
  ),
];

/// The group order L, little-endian, for building a malleable signature.
final BigInt _order =
    (BigInt.one << 252) +
    BigInt.parse('27742317777372353535851937790883648493');

List<int> _littleEndianBytes(BigInt value, int length) => [
  for (var i = 0; i < length; i++)
    ((value >> (8 * i)) & BigInt.from(0xff)).toInt(),
];

BigInt _fromLittleEndian(List<int> bytes) {
  var value = BigInt.zero;
  for (var i = bytes.length - 1; i >= 0; i--) {
    value = (value << 8) | BigInt.from(bytes[i]);
  }
  return value;
}

void main() {
  group('RFC 8032 test vectors', () {
    for (final (index, v) in _vectors.indexed) {
      test('test ${index + 1} verifies', () {
        expect(
          ed25519Verify(
            publicKey: _bytes(v.publicKey),
            message: _bytes(v.message),
            signature: _bytes(v.signature),
          ),
          isTrue,
        );
      });

      test('test ${index + 1} fails with any one bit changed', () {
        final publicKey = _bytes(v.publicKey);
        final message = _bytes(v.message);
        final signature = _bytes(v.signature);
        for (final position in [0, 17, 31, 32, 45, 63]) {
          final changed = [...signature];
          changed[position] ^= 0x01;
          expect(
            ed25519Verify(
              publicKey: publicKey,
              message: message,
              signature: changed,
            ),
            isFalse,
            reason: 'signature byte $position',
          );
        }
        if (message.isNotEmpty) {
          final changed = [...message];
          changed[0] ^= 0x80;
          expect(
            ed25519Verify(
              publicKey: publicKey,
              message: changed,
              signature: signature,
            ),
            isFalse,
          );
        }
        final otherKey = [...publicKey];
        otherKey[0] ^= 0x01;
        expect(
          ed25519Verify(
            publicKey: otherKey,
            message: message,
            signature: signature,
          ),
          isFalse,
        );
      });
    }

    test('a signature checked against another vector\'s key fails', () {
      expect(
        ed25519Verify(
          publicKey: _bytes(_vectors[1].publicKey),
          message: _bytes(_vectors[0].message),
          signature: _bytes(_vectors[0].signature),
        ),
        isFalse,
      );
    });
  });

  group('malformed input', () {
    final v = _vectors[1];
    final publicKey = _bytes(v.publicKey);
    final message = _bytes(v.message);
    final signature = _bytes(v.signature);

    test('is rejected for wrong lengths without throwing', () {
      expect(
        ed25519Verify(
          publicKey: publicKey.sublist(1),
          message: message,
          signature: signature,
        ),
        isFalse,
      );
      expect(
        ed25519Verify(
          publicKey: publicKey,
          message: message,
          signature: signature.sublist(1),
        ),
        isFalse,
      );
      expect(
        ed25519Verify(
          publicKey: publicKey,
          message: message,
          signature: [...signature, 0],
        ),
        isFalse,
      );
    });

    test('rejects S plus the group order (a malleable copy)', () {
      final s = _fromLittleEndian(signature.sublist(32));
      final bigger = s + _order;
      expect(bigger.bitLength, lessThanOrEqualTo(256));
      expect(
        ed25519Verify(
          publicKey: publicKey,
          message: message,
          signature: [
            ...signature.sublist(0, 32),
            ..._littleEndianBytes(bigger, 32),
          ],
        ),
        isFalse,
      );
    });

    test('rejects an R or key whose y is not below the field prime', () {
      final notCanonical = List.filled(32, 0xff)..[31] = 0x7f;
      expect(
        ed25519Verify(
          publicKey: publicKey,
          message: message,
          signature: [...notCanonical, ...signature.sublist(32)],
        ),
        isFalse,
      );
      expect(
        ed25519Verify(
          publicKey: notCanonical,
          message: message,
          signature: signature,
        ),
        isFalse,
      );
    });

    test('rejects an all-zero signature and key', () {
      expect(
        ed25519Verify(
          publicKey: List.filled(32, 0),
          message: message,
          signature: List.filled(64, 0),
        ),
        isFalse,
      );
    });
  });
}
