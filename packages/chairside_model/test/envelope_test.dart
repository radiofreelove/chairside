import 'dart:convert';
import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

import 'support/files.dart';

Map<String, Object?> _golden() =>
    copyJson(decodeGolden('signed_edition.json'))! as Map<String, Object?>;

/// The DER prefix that turns a raw Ed25519 public key into a
/// SubjectPublicKeyInfo openssl can read.
const _ed25519SpkiPrefix = [
  0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00, //
];

bool _hasOpenssl() {
  try {
    return Process.runSync('openssl', ['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// Verifies with openssl, the way the app's Swift bridge will with CryptoKit.
bool _verify(List<int> payload, List<int> signature) {
  final key = decodeGolden('test_public_key.json')! as Map<String, Object?>;
  final raw = base64.decode(key['public_key']! as String);
  final work = Directory.systemTemp.createTempSync('chairside_verify_');
  try {
    File('${work.path}/key.der')
        .writeAsBytesSync([..._ed25519SpkiPrefix, ...raw]);
    File('${work.path}/payload.bin').writeAsBytesSync(payload);
    File('${work.path}/signature.bin').writeAsBytesSync(signature);
    final result = Process.runSync('openssl', [
      'pkeyutl',
      '-verify',
      '-pubin',
      '-keyform',
      'DER',
      '-inkey',
      '${work.path}/key.der',
      '-rawin',
      '-in',
      '${work.path}/payload.bin',
      '-sigfile',
      '${work.path}/signature.bin',
    ]);
    return result.exitCode == 0;
  } finally {
    work.deleteSync(recursive: true);
  }
}

void main() {
  group('golden envelope', () {
    final text = readGolden('signed_edition.json');
    final envelope = SignedEditionEnvelope.fromJsonText(text);

    test('follows the schema', () {
      expect(envelopeSchema.validate(jsonDecode(text)), isEmpty);
    });

    test('writes back byte for byte', () {
      expect(envelope.toPrettyJson(), text);
    });

    test('uses the test key ID, which no real key can have', () {
      expect(envelope.keyId, '2000-01');
      final key = decodeGolden('test_public_key.json')! as Map<String, Object?>;
      expect(key['key_id'], envelope.keyId);
      expect(base64.decode(key['public_key']! as String), hasLength(32));
    });

    test('carries the full golden edition as compact payload bytes', () {
      final golden = Edition.fromJsonText(readGolden('edition_full.json'));
      expect(envelope.payload, golden.toPayloadBytes());
      expect(
        Edition.fromBytes(envelope.payload).toPrettyJson(),
        readGolden('edition_full.json'),
      );
    });

    final skip = _hasOpenssl() ? false : 'openssl is not installed';

    test('has a signature that verifies', () {
      expect(_verify(envelope.payload, envelope.signature), isTrue);
    }, skip: skip);

    test('fails verification when one payload byte changes', () {
      final tampered = [...envelope.payload];
      tampered[100] ^= 0x01;
      expect(_verify(tampered, envelope.signature), isFalse);
    }, skip: skip);

    test('fails verification with a different signature', () {
      final other = [...envelope.signature];
      other[0] ^= 0x01;
      expect(_verify(envelope.payload, other), isFalse);
    }, skip: skip);
  });

  group('rejects', () {
    // The longest payload text the schema allows decodes to one byte more
    // than the limit, so only the parser sees that one.
    final tooManyBytes = 'A' * 699052;
    final rejected =
        <String, (void Function(Map<String, Object?>), String, {bool schema})>{
          'a different format': (
            (e) => e['format'] = 'chairside.edition',
            r'$.format',
            schema: true,
          ),
          'a different version': (
            (e) => e['version'] = 2,
            r'$.version',
            schema: true,
          ),
          'a key ID with month 13': (
            (e) => e['key_id'] = '2026-13',
            r'$.key_id',
            schema: true,
          ),
          'a key ID with a two-digit year': (
            (e) => e['key_id'] = '26-12',
            r'$.key_id',
            schema: true,
          ),
          'a missing payload': (
            (e) => e.remove('payload'),
            r'$.payload',
            schema: true,
          ),
          'a payload that is not base64': (
            (e) => e['payload'] = '****',
            r'$.payload',
            schema: true,
          ),
          'a payload in the URL-safe alphabet': (
            (e) => e['payload'] = 'ab-_',
            r'$.payload',
            schema: true,
          ),
          'a payload without padding': (
            (e) => e['payload'] = 'YWI',
            r'$.payload',
            schema: true,
          ),
          'a payload text past the limit': (
            (e) => e['payload'] = 'AAAA' * 174764,
            r'$.payload',
            schema: true,
          ),
          'a payload that decodes past 512 KB': (
            (e) => e['payload'] = tooManyBytes,
            r'$.payload',
            schema: false,
          ),
          'a signature of 63 bytes': (
            (e) => e['signature'] = base64.encode(List.filled(63, 1)),
            r'$.signature',
            schema: true,
          ),
          'a signature of 65 bytes': (
            (e) => e['signature'] = base64.encode(List.filled(65, 1)),
            r'$.signature',
            schema: true,
          ),
        };
    for (final MapEntry(key: name, value: (mutate, path, :schema))
        in rejected.entries) {
      test(name, () {
        final json = _golden();
        mutate(json);
        expect(
          () => SignedEditionEnvelope.fromJson(json),
          throwsA(
            isA<EditionFormatException>().having((e) => e.path, 'path', path),
          ),
        );
        final errors = envelopeSchema.validate(json);
        expect(errors, schema ? isNotEmpty : isEmpty);
      });
    }

    test('text that is not JSON', () {
      expect(
        () => SignedEditionEnvelope.fromJsonText('nope'),
        throwsA(isA<EditionFormatException>()),
      );
    });
  });

  test('accepts unknown fields', () {
    final json = _golden()..['future_field'] = true;
    expect(envelopeSchema.validate(json), isEmpty);
    expect(() => SignedEditionEnvelope.fromJson(json), returnsNormally);
  });

  test('the constructor checks sizes and the key ID', () {
    final signature = List.filled(signatureBytes, 0);
    expect(
      () => SignedEditionEnvelope(
        keyId: '2026-12',
        payload: const [],
        signature: signature,
      ),
      throwsArgumentError,
    );
    expect(
      () => SignedEditionEnvelope(
        keyId: '2026-12',
        payload: List.filled(maxPayloadBytes + 1, 0x20),
        signature: signature,
      ),
      throwsArgumentError,
    );
    expect(
      () => SignedEditionEnvelope(
        keyId: '2026-12',
        payload: const [0x7B],
        signature: const [1, 2],
      ),
      throwsArgumentError,
    );
    expect(
      () => SignedEditionEnvelope(
        keyId: 'December',
        payload: const [0x7B],
        signature: signature,
      ),
      throwsArgumentError,
    );
    expect(
      SignedEditionEnvelope(
        keyId: '2026-12',
        payload: List.filled(maxPayloadBytes, 0x20),
        signature: signature,
      ).payload,
      hasLength(maxPayloadBytes),
    );
  });
}
