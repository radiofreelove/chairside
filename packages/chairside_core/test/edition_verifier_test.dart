import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import 'support/story_fixtures.dart';

Matcher rejectedAs(EditionRejection reason) => throwsA(
  isA<EditionVerificationException>().having((e) => e.reason, 'reason', reason),
);

void main() {
  late Ed25519Signer signer;
  late Map<String, Uint8List> trusted;
  final now = DateTime.utc(2027, 1, 15, 9);

  setUpAll(() async {
    signer = await Ed25519Signer.fromSeed(
      Uint8List.fromList(List.generate(32, (i) => i)),
    );
    trusted = {'2027-01': signer.publicKey};
  });

  Future<Uint8List> sign(
    Object? payload, {
    String keyId = '2027-01',
    void Function(Map<String, Object?> envelope)? damage,
  }) async {
    final bytes = payload is Uint8List
        ? payload
        : Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    final envelope = (await signEditionPayload(
      payload: bytes,
      keyId: keyId,
      signer: signer,
    )).toJson();
    damage?.call(envelope);
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  Future<VerifiedEdition> verify(Uint8List raw) =>
      verifyAndParseEdition(raw, trusted, now: now);

  test('a correctly signed edition verifies and parses', () async {
    final raw = await sign(specificationEdition());
    final verified = await verify(raw);
    expect(verified.edition, Edition.fromJson(specificationEdition()));
    expect(verified.envelope.keyId, '2027-01');
    expect(
      utf8.decode(verified.payloadBytes),
      jsonEncode(specificationEdition()),
    );
  });

  test('one changed payload byte is rejected', () async {
    final raw = await sign(
      specificationEdition(),
      damage: (envelope) {
        final bytes = decodeStrictBase64(envelope['payload']! as String)!;
        bytes[bytes.length ~/ 2] ^= 1;
        envelope['payload'] = encodeStandardBase64(bytes);
      },
    );
    await expectLater(verify(raw), rejectedAs(EditionRejection.badSignature));
  });

  test('a payload swapped in from another edition is rejected', () async {
    final other = specificationEdition()..['edition_date'] = '2027-01-14';
    final raw = await sign(
      specificationEdition(),
      damage: (envelope) => envelope['payload'] = encodeStandardBase64(
        utf8.encode(jsonEncode(other)),
      ),
    );
    await expectLater(verify(raw), rejectedAs(EditionRejection.badSignature));
  });

  test('the signature is checked before the payload is read as JSON', () async {
    final raw = await sign(
      Uint8List.fromList(utf8.encode('not json')),
      damage: (envelope) =>
          envelope['signature'] = encodeStandardBase64(List.filled(64, 0)),
    );
    await expectLater(verify(raw), rejectedAs(EditionRejection.badSignature));
  });

  test('an unknown key id is rejected', () async {
    final raw = await sign(specificationEdition(), keyId: '2028-01');
    await expectLater(verify(raw), rejectedAs(EditionRejection.unknownKey));
  });

  test('a key id alone does not make a key trusted', () async {
    final raw = await sign(specificationEdition());
    final stranger = await Ed25519Signer.fromSeed(
      Uint8List.fromList(List.filled(32, 9)),
    );
    await expectLater(
      verifyAndParseEdition(raw, {'2027-01': stranger.publicKey}, now: now),
      rejectedAs(EditionRejection.badSignature),
    );
    await expectLater(
      verifyAndParseEdition(raw, const {}, now: now),
      rejectedAs(EditionRejection.unknownKey),
    );
  });

  test('damaged envelopes are rejected', () async {
    await expectLater(
      verify(Uint8List.fromList(utf8.encode('{'))),
      rejectedAs(EditionRejection.malformedEnvelope),
    );
    await expectLater(
      verify(Uint8List.fromList(utf8.encode('[]'))),
      rejectedAs(EditionRejection.malformedEnvelope),
    );
    await expectLater(
      verify(Uint8List.fromList([0xff, 0xfe, 0x00])),
      rejectedAs(EditionRejection.malformedEnvelope),
    );
    await expectLater(
      verify(
        await sign(
          specificationEdition(),
          damage: (envelope) => envelope['version'] = 2,
        ),
      ),
      rejectedAs(EditionRejection.malformedEnvelope),
    );
    await expectLater(
      verify(Uint8List(maxEnvelopeBytes + 1)),
      rejectedAs(EditionRejection.malformedEnvelope),
    );
  });

  test(
    'base64 with line breaks or the URL-safe alphabet is rejected',
    () async {
      await expectLater(
        verify(
          await sign(
            specificationEdition(),
            damage: (envelope) => envelope['payload'] =
                '${(envelope['payload']! as String).substring(0, 76)}\n'
                '${(envelope['payload']! as String).substring(76)}',
          ),
        ),
        rejectedAs(EditionRejection.badBase64),
      );
      await expectLater(
        verify(
          await sign(
            specificationEdition(),
            damage: (envelope) => envelope['signature'] = '-_${'A' * 84}==',
          ),
        ),
        rejectedAs(EditionRejection.badBase64),
      );
    },
  );

  test('a signature of the wrong length is rejected', () async {
    final raw = await sign(
      specificationEdition(),
      damage: (envelope) =>
          envelope['signature'] = encodeStandardBase64(List.filled(63, 1)),
    );
    await expectLater(verify(raw), rejectedAs(EditionRejection.badSignature));
  });

  test('payloads over 524,288 bytes are rejected', () async {
    final json = utf8.encode(jsonEncode(specificationEdition()));
    final atLimit = Uint8List(maxPayloadBytes)
      ..fillRange(0, maxPayloadBytes, 0x20)
      ..setAll(0, json);
    expect(atLimit, hasLength(maxPayloadBytes));
    expect((await verify(await sign(atLimit))).edition.stories, hasLength(1));

    final overLimit = Uint8List(maxPayloadBytes + 1)
      ..fillRange(0, maxPayloadBytes + 1, 0x20)
      ..setAll(0, json);
    await expectLater(
      signEditionPayload(payload: overLimit, keyId: '2027-01', signer: signer),
      throwsArgumentError,
    );
    final raw = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': SignedEditionEnvelope.formatName,
          'version': 1,
          'key_id': '2027-01',
          'payload': encodeStandardBase64(overLimit),
          'signature': encodeStandardBase64(await signer.sign(overLimit)),
        }),
      ),
    );
    await expectLater(
      verify(raw),
      rejectedAs(EditionRejection.payloadTooLarge),
    );
  });

  test('a signed payload that breaks the format is rejected', () async {
    final raw = await sign(specificationEdition()..remove('stories'));
    await expectLater(
      verify(raw),
      rejectedAs(EditionRejection.malformedPayload),
    );
    final notUtf8 = await sign(Uint8List.fromList([0x7b, 0xff, 0x7d]));
    await expectLater(
      verify(notUtf8),
      rejectedAs(EditionRejection.malformedPayload),
    );
  });

  test('an edition dated more than 48 hours ahead is rejected', () async {
    final raw = await sign(specificationEdition());
    final published = DateTime.utc(2027, 1, 15, 8, 21, 4);
    await expectLater(
      verifyAndParseEdition(
        raw,
        trusted,
        now: published.subtract(const Duration(hours: 48, seconds: 1)),
      ),
      rejectedAs(EditionRejection.futureDated),
    );
    final edge = await verifyAndParseEdition(
      raw,
      trusted,
      now: published.subtract(const Duration(hours: 48)),
    );
    expect(edge.edition.stories, hasLength(1));
  });

  group('WatermarkGuard', () {
    EditionWatermark mark(String date, String at) => EditionWatermark(
      editionDate: CalendarDate.parse(date),
      publishedAt: parseUtcTimestamp(at)!,
    );

    test('accepts the first edition and anything at or after the mark', () {
      final seen = mark('2027-01-15', '2027-01-15T08:21:04Z');
      expect(WatermarkGuard.accepts(persisted: null, incoming: seen), isTrue);
      expect(WatermarkGuard.accepts(persisted: seen, incoming: seen), isTrue);
      expect(
        WatermarkGuard.accepts(
          persisted: seen,
          incoming: mark('2027-01-15', '2027-01-15T10:00:00Z'),
        ),
        isTrue,
      );
      expect(
        WatermarkGuard.accepts(
          persisted: seen,
          incoming: mark('2027-01-16', '2027-01-16T08:20:00Z'),
        ),
        isTrue,
      );
    });

    test('rejects an older date or an older signing time', () {
      final seen = mark('2027-01-15', '2027-01-15T08:21:04Z');
      expect(
        WatermarkGuard.accepts(
          persisted: seen,
          incoming: mark('2027-01-14', '2027-01-15T09:00:00Z'),
        ),
        isFalse,
      );
      expect(
        WatermarkGuard.accepts(
          persisted: seen,
          incoming: mark('2027-01-15', '2027-01-15T08:21:03Z'),
        ),
        isFalse,
      );
    });

    test('reads the mark from an edition and survives storage', () {
      final edition = Edition.fromJson(specificationEdition());
      final watermark = EditionWatermark.of(edition);
      expect(EditionWatermark.fromJson(watermark.toJson()), watermark);
      expect(
        () => EditionWatermark.fromJson({'edition_date': 'x'}),
        throwsA(isA<EditionFormatException>()),
      );
    });
  });
}
