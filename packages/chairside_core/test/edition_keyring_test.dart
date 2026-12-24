import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:test/test.dart';

import 'support/repository.dart';

Future<String> _publicKey(int seed) async => encodeStandardBase64(
  (await Ed25519Signer.fromSeed(Uint8List.fromList(List.filled(32, seed))))
      .publicKey,
);

Future<Map<String, Object?>> _keys() async => {
  'format': 'chairside.edition-keys',
  'version': 1,
  'active_key_id': '2027-01',
  'next_key_id': '2027-02',
  'placeholder_key_ids': <String>[],
  'keys': {'2027-01': await _publicKey(1), '2027-02': await _publicKey(2)},
};

void _refuses(Map<String, Object?> json, String path) => expect(
  () => EditionKeyring.parse(jsonEncode(json)),
  throwsA(
    isA<EditionFormatException>().having((error) => error.path, 'path', path),
  ),
);

void main() {
  test('trusts both the active key and the next one', () async {
    final ring = EditionKeyring.parse(jsonEncode(await _keys()));
    expect(ring.trustedKeys.keys, ['2027-01', '2027-02']);
    expect(
      encodeStandardBase64(ring.trustedKeys['2027-01']!),
      await _publicKey(1),
    );
    expect((ring.activeKeyId, ring.nextKeyId), ('2027-01', '2027-02'));
    expect(ring.isReady, isTrue);
  });

  test('never trusts a marked placeholder', () async {
    final json = await _keys()
      ..['placeholder_key_ids'] = ['2027-01'];
    final ring = EditionKeyring.parse(jsonEncode(json));
    expect(ring.trustedKeys.keys, ['2027-02']);
    expect(ring.isReady, isFalse);
  });

  test('a placeholder may hold bytes that are not a real key', () async {
    final json = await _keys()
      ..['placeholder_key_ids'] = ['2027-01']
      ..['keys'] = {
        '2027-01': encodeStandardBase64(
          utf8.encode('PLACEHOLDER 2027-01 AWAITS OWNER'),
        ),
        '2027-02': await _publicKey(2),
      };
    expect(EditionKeyring.parse(jsonEncode(json)).trustedKeys, hasLength(1));
  });

  test('refuses keys that are broken, repeated, or missing', () async {
    final good = await _keys();
    _refuses({
      ...good,
      'keys': {'2027-01': 'AAAA', '2027-02': await _publicKey(2)},
    }, 'keys.2027-01');
    _refuses({
      ...good,
      'keys': {'2027-01': await _publicKey(1), '2027-02': await _publicKey(1)},
    }, 'keys.2027-02');
    _refuses({
      ...good,
      'keys': {'2027-01': await _publicKey(1)},
    }, 'next_key_id');
    _refuses({
      ...good,
      'keys': {...good['keys']! as Map, 'spring': await _publicKey(3)},
    }, 'keys.spring');
    _refuses({
      ...good,
      'placeholder_key_ids': ['2031-01'],
    }, 'placeholder_key_ids');
  });

  test('refuses the public test key under any name', () async {
    final testKey = encodeStandardBase64(
      (await sampleEditionSigner()).publicKey,
    );
    final good = await _keys();
    _refuses({
      ...good,
      'keys': {...good['keys']! as Map, sampleKeyId: await _publicKey(3)},
    }, 'keys.$sampleKeyId');
    _refuses({
      ...good,
      'keys': {'2027-01': testKey, '2027-02': await _publicKey(2)},
    }, 'keys.2027-01');
  });

  group('the committed keys', () {
    final ring = EditionKeyring.parse(
      File('${repositoryRoot()}/config/edition_keys.json').readAsStringSync(),
    );

    test('are the two planned for launch', () {
      expect((ring.activeKeyId, ring.nextKeyId), ('2027-01', '2027-02'));
      expect(ring.placeholderKeyIds, isEmpty);
      expect(ring.isReady, isTrue);
    });

    test('match the generated trusted keys', () {
      expect(trustedEditionKeys.keys, ring.trustedKeys.keys);
      for (final id in trustedEditionKeys.keys) {
        expect(trustedEditionKeys[id], ring.trustedKeys[id]);
      }
    });

    test('never include the test key', () async {
      final testKey = (await sampleEditionSigner()).publicKey;
      expect(sampleKeyId, '2000-01');
      expect(trustedEditionKeys, isNot(contains(sampleKeyId)));
      for (final key in trustedEditionKeys.values) {
        expect(key, isNot(testKey));
      }
    });
  });
}
