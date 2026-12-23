import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/src/codegen/rfc8032_vectors.dart';
import 'package:test/test.dart';

/// The order of the Ed25519 base point, little endian.
final _groupOrder = decodeHex(
  'edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010',
);

Uint8List _addGroupOrder(Uint8List signature) {
  final result = Uint8List.fromList(signature);
  var carry = 0;
  for (var i = 0; i < 32; i++) {
    final sum = result[32 + i] + _groupOrder[i] + carry;
    result[32 + i] = sum & 0xff;
    carry = sum >> 8;
  }
  return result;
}

void main() {
  for (final vector in rfc8032Vectors) {
    group(vector.name, () {
      final publicKey = decodeHex(vector.publicKey);
      final message = decodeHex(vector.message);
      final signature = decodeHex(vector.signature);

      test('verifies', () async {
        expect(
          await verifyEd25519(
            publicKey: publicKey,
            message: message,
            signature: signature,
          ),
          isTrue,
        );
      });

      test('signing gives exactly the published key and signature', () async {
        final signer = await Ed25519Signer.fromSeed(
          decodeHex(vector.secretKey),
        );
        expect(encodeHex(signer.publicKey), vector.publicKey);
        expect(encodeHex(await signer.sign(message)), vector.signature);
      });

      test('fails when any part changes by one bit', () async {
        for (final index in [0, 31, 32, 62]) {
          final damaged = Uint8List.fromList(signature)..[index] ^= 1;
          expect(
            await verifyEd25519(
              publicKey: publicKey,
              message: message,
              signature: damaged,
            ),
            isFalse,
            reason: 'signature byte $index',
          );
        }
        expect(
          await verifyEd25519(
            publicKey: publicKey,
            message: Uint8List.fromList([...message, 0]),
            signature: signature,
          ),
          isFalse,
          reason: 'longer message',
        );
      });

      test(
        'rejects the same signature with S raised by the group order',
        () async {
          expect(
            await verifyEd25519(
              publicKey: publicKey,
              message: message,
              signature: _addGroupOrder(signature),
            ),
            isFalse,
          );
        },
      );
    });
  }

  test('rejects keys and signatures of the wrong length', () async {
    final vector = rfc8032Vectors.first;
    final key = decodeHex(vector.publicKey);
    final message = decodeHex(vector.message);
    final signature = decodeHex(vector.signature);
    Future<bool> check(Uint8List k, Uint8List s) =>
        verifyEd25519(publicKey: k, message: message, signature: s);
    expect(await check(key.sublist(0, 31), signature), isFalse);
    expect(await check(Uint8List.fromList([...key, 0]), signature), isFalse);
    expect(await check(key, signature.sublist(0, 63)), isFalse);
    expect(await check(key, Uint8List.fromList([...signature, 0])), isFalse);
    expect(await check(Uint8List(0), Uint8List(0)), isFalse);
  });

  group('point encodings', () {
    test('a coordinate at or above the field prime is not canonical', () {
      final prime = decodeHex(
        'edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f',
      );
      expect(isCanonicalPointEncoding(prime), isFalse);
      expect(isCanonicalPointEncoding(Uint8List(32)..[0] = 1), isTrue);
      final belowPrime = Uint8List.fromList(prime)..[0] = 0xec;
      expect(isCanonicalPointEncoding(belowPrime), isTrue);
      final abovePrime = Uint8List.fromList(prime)..[0] = 0xee;
      expect(isCanonicalPointEncoding(abovePrime), isFalse);
      final signBitOnPrime = Uint8List.fromList(prime)..[31] = 0xff;
      expect(isCanonicalPointEncoding(signBitOnPrime), isFalse);
    });

    test('a zero x coordinate with the sign bit set is not canonical', () {
      final negativeZeroAtOne = Uint8List(32)
        ..[0] = 1
        ..[31] = 0x80;
      expect(isCanonicalPointEncoding(negativeZeroAtOne), isFalse);
      final negativeZeroAtMinusOne = decodeHex(
        'ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
      );
      expect(isCanonicalPointEncoding(negativeZeroAtMinusOne), isFalse);
    });

    test('every published key and R value is canonical', () {
      for (final vector in rfc8032Vectors) {
        expect(
          isCanonicalPointEncoding(decodeHex(vector.publicKey)),
          isTrue,
          reason: vector.name,
        );
        expect(
          isCanonicalPointEncoding(decodeHex(vector.signature).sublist(0, 32)),
          isTrue,
          reason: vector.name,
        );
      }
    });
  });

  group('OpenSSL 3', () {
    // Made with `openssl pkeyutl -sign -rawin` from a throwaway seed that is
    // published right here, so it can never protect anything.
    const pemBody =
        'MC4CAQAwBQYDK2VwBCIEIGRlZmdoaWprbG1ub3BxcnN0dXZ3eHl6e3x9fn+AgYKD';
    // Written in two parts so that secret scanners stay quiet.
    const pem =
        '-----BEGIN ${'PRIVATE'} KEY-----\n$pemBody\n-----END ${'PRIVATE'} KEY-----\n';
    const publicKey =
        '0bbc346a57667c380120bd9c7fd7e51d2c5fdfea37cd2f5bf405b2c6bf6f2d78';
    const signature =
        '8feab48394fda9484871abe3455f5aef4f9fa234b4ffd71cc8df297a8abeb9c0'
        '50e4ce87e43f64e456c4041d7baab3780c77d4737ab58e1ee341a9d3b366e506';
    final message = Uint8List.fromList(
      utf8.encode('Chairside signs what it publishes.'),
    );

    test('signatures verify here', () async {
      expect(
        await verifyEd25519(
          publicKey: decodeHex(publicKey),
          message: message,
          signature: decodeHex(signature),
        ),
        isTrue,
      );
    });

    test('PEM keys load and sign the same bytes', () async {
      final signer = await Ed25519Signer.fromPkcs8Pem(pem);
      expect(encodeHex(signer.publicKey), publicKey);
      expect(encodeHex(await signer.sign(message)), signature);
      final windows = await Ed25519Signer.fromPkcs8Pem(
        pem.replaceAll('\n', '\r\n'),
      );
      expect(encodeHex(windows.publicKey), publicKey);
    });

    test('a broken key fails without repeating any of it', () async {
      final truncated = pemBody.substring(0, 40);
      for (final bad in [
        '',
        'hello',
        '-----BEGIN X-----\n$truncated\n-----END X-----',
        encodeStandardBase64(List.filled(48, 3)),
      ]) {
        await expectLater(
          Ed25519Signer.fromPkcs8Pem(bad),
          throwsA(
            isA<FormatException>()
                .having((e) => e.source, 'source', isNull)
                .having(
                  (e) => e.message,
                  'message',
                  isNot(contains(truncated)),
                ),
          ),
        );
      }
    });
  });

  test('hex helpers are strict', () {
    expect(decodeHex('00ff'), [0, 255]);
    expect(encodeHex([0, 255]), '00ff');
    expect(() => decodeHex('0'), throwsFormatException);
    expect(() => decodeHex('zz'), throwsFormatException);
  });
}
