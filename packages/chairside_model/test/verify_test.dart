import 'dart:convert';
import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

import 'support/files.dart';

final Map<String, String> _testKeys = {
  '2000-01':
      (decodeGolden('test_public_key.json')!
              as Map<String, Object?>)['public_key']!
          as String,
};

/// RFC 8032 test 1's public key: a real key that did not sign the golden.
const _otherKey = '11qYAYKxCrfVS/7TyWQHOg7hcvPapiMlrwIaaPcHURo=';

Map<String, Object?> _golden() =>
    copyJson(decodeGolden('signed_edition.json'))! as Map<String, Object?>;

Matcher _rejectedAt(String path) =>
    throwsA(isA<EditionFormatException>().having((e) => e.path, 'path', path));

String _withPayloadByteFlipped(int index) {
  final envelope = _golden();
  final payload = base64.decode(envelope['payload']! as String);
  payload[index] ^= 0x01;
  envelope['payload'] = base64.encode(payload);
  return jsonEncode(envelope);
}

void main() {
  final text = readGolden('signed_edition.json');

  group('readSignedEdition', () {
    test('reads the golden edition with the test key', () {
      final edition = readSignedEdition(text, keys: _testKeys);
      expect(edition.toPrettyJson(), readGolden('edition_full.json'));
    });

    test('rejects a tampered payload, wherever the change is', () {
      final length = base64.decode(_golden()['payload']! as String).length;
      for (final index in [0, 1, 100, length ~/ 2, length - 2, length - 1]) {
        expect(
          () => readSignedEdition(
            _withPayloadByteFlipped(index),
            keys: _testKeys,
          ),
          _rejectedAt(r'$.signature'),
          reason: 'payload byte $index',
        );
      }
    });

    test('rejects a story changed to say something else', () {
      // The kind of tampering that matters: same shape, different words.
      final envelope = _golden();
      final payload = utf8.decode(
        base64.decode(envelope['payload']! as String),
      );
      final edition = jsonDecode(payload) as Map<String, Object?>;
      final story =
          (edition['stories']! as List<Object?>).first! as Map<String, Object?>;
      story['headline'] = 'A new medicine helped everyone in a trial.';
      envelope['payload'] = base64.encode(utf8.encode(jsonEncode(edition)));
      final tampered = jsonEncode(envelope);
      // The payload is still a valid edition; only the signature catches it.
      expect(
        Edition.fromBytes(
          base64.decode((jsonDecode(tampered) as Map)['payload'] as String),
        ),
        isA<Edition>(),
      );
      expect(
        () => readSignedEdition(tampered, keys: _testKeys),
        _rejectedAt(r'$.signature'),
      );
    });

    test('rejects a changed signature', () {
      final envelope = _golden();
      final signature = base64.decode(envelope['signature']! as String);
      signature[40] ^= 0x10;
      envelope['signature'] = base64.encode(signature);
      expect(
        () => readSignedEdition(jsonEncode(envelope), keys: _testKeys),
        _rejectedAt(r'$.signature'),
      );
    });

    test('rejects a signature from a key the app does not trust', () {
      expect(
        () => readSignedEdition(text, keys: {'2000-01': _otherKey}),
        _rejectedAt(r'$.signature'),
      );
    });

    test('rejects a key ID the app does not know', () {
      final envelope = _golden()..['key_id'] = '2000-02';
      expect(
        () => readSignedEdition(jsonEncode(envelope), keys: _testKeys),
        _rejectedAt(r'$.key_id'),
      );
    });

    test(
      'rejects everything with the shipped keys, which exclude the test key',
      () {
        expect(() => readSignedEdition(text), _rejectedAt(r'$.key_id'));
      },
    );

    test('checks the envelope before the signature', () {
      final envelope = _golden()..['format'] = 'something-else';
      expect(
        () => readSignedEdition(jsonEncode(envelope), keys: _testKeys),
        _rejectedAt(r'$.format'),
      );
    });
  });

  group('trustedEditionKeys', () {
    test('never includes the test key', () {
      expect(trustedEditionKeys.keys, isNot(contains('2000-01')));
      expect(trustedEditionKeys.values, isNot(contains(_testKeys['2000-01'])));
    });

    test('equals config/edition_keys.json', () {
      final config = jsonDecode(
        File('../../config/edition_keys.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect(trustedEditionKeys, config['keys']);
    });

    test('holds valid key IDs and 32-byte keys', () {
      for (final MapEntry(:key, :value) in trustedEditionKeys.entries) {
        expect(keyIdPattern.hasMatch(key), isTrue, reason: key);
        expect(decodeEditionPublicKey(value), hasLength(32), reason: key);
      }
    });
  });

  group('decodeEditionPublicKey', () {
    test('rejects text that is not base64 of 32 bytes', () {
      expect(() => decodeEditionPublicKey('not base64!'), throwsArgumentError);
      expect(
        () => decodeEditionPublicKey(base64.encode(List.filled(31, 1))),
        throwsArgumentError,
      );
    });
  });
}
