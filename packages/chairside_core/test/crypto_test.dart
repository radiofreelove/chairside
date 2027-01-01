import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

Uint8List _hexToBytes(String hex) {
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String _repoPath(String rel) => File(rel).existsSync() ? rel : '../../$rel';

void main() {
  test('verifies SHA-256 shared test vectors', () async {
    final json = jsonDecode(
      File(_repoPath('test_vectors/sha256_vectors.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    for (final raw in json['vectors']! as List<Object?>) {
      final v = raw! as Map<String, Object?>;
      final digest = await sha256Hex(utf8.encode(v['input_utf8']! as String));
      expect(digest, equals(v['sha256_hex']));
    }
  });

  test('matches RFC 8032 Ed25519 Test Vector 1', () async {
    final json = jsonDecode(
      File(_repoPath('test_vectors/ed25519_vectors.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    final v =
        (json['vectors']! as List<Object?>).first! as Map<String, Object?>;
    final signer = EditionSigner.fromSeed(
      keyId: 'rfc-1',
      seedBytes: _hexToBytes(v['seed_hex']! as String),
    );
    expect(await signer.publicKeyBase64(), equals(v['public_key_base64']));
    final env = await signer.signBytes(
      base64Decode(v['message_base64']! as String),
    );
    expect(
      base64Decode(env.signatureBase64),
      equals(_hexToBytes(v['signature_hex']! as String)),
    );
  });

  test(
    'rejects tampered signature and rollback timestamp before trusting payload',
    () async {
      final seed = List<int>.generate(32, (i) => i + 1);
      final signer = EditionSigner.fromSeed(keyId: '2027-01', seedBytes: seed);
      final pub = await signer.publicKeyBase64();
      final verifier = EditionVerifier(
        keySet: EditionKeySet(activeKeyId: '2027-01', keys: {'2027-01': pub}),
      );

      final payload = EditionPayload(
        editionDate: '2026-12-27',
        publishedAt: DateTime.utc(2026, 12, 27, 8, 17),
        summary: 'Calm daily reading.',
        stories: const [],
        drops: const [],
        lifelines: const [],
        resets: const [],
        corrections: const [],
      );
      final envelope = await signer.signPayload(payload);
      final raw = Uint8List.fromList(
        utf8.encode(jsonEncode(envelope.toJson())),
      );

      final decoded = await verifier.verifyAndDecode(rawEnvelopeBytes: raw);
      expect(decoded.editionDate, equals('2026-12-27'));

      await expectLater(
        () => verifier.verifyAndDecode(
          rawEnvelopeBytes: raw,
          lastAcceptedPublishedAt: DateTime.utc(2026, 12, 28),
        ),
        throwsA(isA<EditionVerificationException>()),
      );

      final badSig = base64Decode(envelope.signatureBase64);
      badSig[0] ^= 0xff;
      final tampered = EditionEnvelope(
        keyId: envelope.keyId,
        payloadBase64: envelope.payloadBase64,
        signatureBase64: base64Encode(badSig),
      );
      await expectLater(
        () => verifier.verifyAndDecode(
          rawEnvelopeBytes: Uint8List.fromList(
            utf8.encode(jsonEncode(tampered.toJson())),
          ),
        ),
        throwsA(isA<EditionVerificationException>()),
      );
    },
  );

  test('verifies audio SHA-256 bytes fail-closed', () async {
    final verifier = EditionVerifier(
      keySet: const EditionKeySet(activeKeyId: '2027-01', keys: {}),
    );
    final bytes = utf8.encode('chairside');
    final expected = await sha256Hex(bytes);
    expect(await verifier.verifyAudioBytes(bytes, expected), isTrue);
    expect(
      await verifier.verifyAudioBytes(utf8.encode('tampered'), expected),
      isFalse,
    );
  });

  test(
    'EditionSigner rejects non-Ed25519 PKCS#8 PEM without echoing raw secret',
    () {
      final bogusDer = List<int>.filled(48, 0x11)
        ..[0] = 0x30
        ..[1] = 0x2e
        ..[2] = 0x02
        ..[3] = 0x01
        ..[4] = 0x00;
      final bogusB64 = base64Encode(bogusDer);
      final bogusPem =
          '-----BEGIN PRIVATE KEY-----\n$bogusB64\n-----END PRIVATE KEY-----\n';
      expect(
        () => EditionSigner.fromPkcs8Pem(keyId: 'bad-oid', pem: bogusPem),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('RFC 8410'),
              isNot(contains(bogusB64.substring(0, 12))),
            ),
          ),
        ),
      );
    },
  );

  test('PracticalDrop round-trips optional published_date cleanly', () {
    final withoutDate = PracticalDrop.fromJson({
      'id': 'drop-legacy',
      'badge': 'Bills',
      'headline': 'Legacy drop headline.',
      'body': 'Helpful note.',
      'skeptic_note': 'Limits apply.',
      'source_url': 'https://triagecancer.org/',
    });
    expect(withoutDate.publishedDate, isNull);
    expect(withoutDate.toJson().containsKey('published_date'), isFalse);

    final withDate = PracticalDrop.fromJson({
      'id': 'drop-dated',
      'badge': 'Bills',
      'headline': 'Dated drop headline.',
      'body': 'Helpful note.',
      'skeptic_note': 'Limits apply.',
      'source_url': 'https://triagecancer.org/',
      'published_date': '2027-01-01',
    });
    expect(withDate.publishedDate, equals('2027-01-01'));
    expect(withDate.toJson()['published_date'], equals('2027-01-01'));
  });

  test('EditionPayload formats US Pacific time across midnight, noon, PST, and PDT', () {
    expect(
      EditionPayload.formatPacificTime(DateTime.utc(2027, 1, 1, 8, 5)),
      equals('12:05 a.m. PT'),
    );
    expect(
      EditionPayload.formatPacificTime(DateTime.utc(2027, 1, 1, 20, 15)),
      equals('12:15 p.m. PT'),
    );
    expect(
      EditionPayload.formatPacificTime(DateTime.utc(2027, 1, 2, 11, 30)),
      equals('3:30 a.m. PT'),
    );
    expect(
      EditionPayload.formatPacificTime(DateTime.utc(2027, 6, 15, 11, 30)),
      equals('4:30 a.m. PT'),
    );
  });

  test('EditionPayload detects carryover quiet days accurately', () {
    ResearchStory makeStory(
      String id, {
      String? publishedDate,
      bool retracted = false,
    }) => ResearchStory(
      id: id,
      badge: 'Phase 3 trial',
      headline: 'Trial headline $id.',
      whyItMatters: 'Plain summary.',
      evidenceStage: EvidenceStage.phase3Rct,
      takeaways: const [],
      howItWorks: 'Randomized study.',
      whatsMissing: 'Long-term follow-up ongoing.',
      sourceUrl: 'https://www.cancer.gov/',
      sourceCredit: 'NCI',
      glossary: const [],
      retracted: retracted,
      publishedDate: publishedDate,
    );

    PracticalDrop makeDrop(
      String id, {
      String? publishedDate,
      bool retracted = false,
    }) => PracticalDrop(
      id: id,
      badge: 'Bills',
      headline: 'Drop headline $id.',
      body: 'Body.',
      skepticNote: 'Note.',
      sourceUrl: 'https://triagecancer.org/',
      retracted: retracted,
      publishedDate: publishedDate,
    );

    EditionPayload makeEdition({
      required List<ResearchStory> stories,
      required List<PracticalDrop> drops,
    }) => EditionPayload(
      editionDate: '2027-01-01',
      publishedAt: DateTime.utc(2027, 1, 1, 11, 32),
      summary: 'Summary.',
      stories: stories,
      drops: drops,
      lifelines: const [],
      resets: const [],
      corrections: const [],
    );

    // Carried-forward stories + legacy undated drop -> carryover quiet day.
    final carryover = makeEdition(
      stories: [makeStory('s1', publishedDate: '2026-12-31')],
      drops: [makeDrop('d1')],
    );
    expect(carryover.pacificCheckTimeLabel, equals('3:32 a.m. PT'));
    expect(carryover.activeStoryCount, equals(1));
    expect(carryover.activeDropCount, equals(1));
    expect(carryover.newTodayStoryCount, equals(0));
    expect(carryover.newTodayDropCount, equals(0));
    expect(carryover.isCarryoverQuietDay, isTrue);

    // Same-day story -> not quiet day.
    final withNewStory = makeEdition(
      stories: [makeStory('s1', publishedDate: '2027-01-01')],
      drops: const [],
    );
    expect(withNewStory.newTodayStoryCount, equals(1));
    expect(withNewStory.isCarryoverQuietDay, isFalse);

    // Zero new stories + 1 same-day drop -> not quiet day.
    final withNewDrop = makeEdition(
      stories: [makeStory('s1', publishedDate: '2026-12-30')],
      drops: [makeDrop('d1', publishedDate: '2027-01-01')],
    );
    expect(withNewDrop.newTodayStoryCount, equals(0));
    expect(withNewDrop.newTodayDropCount, equals(1));
    expect(withNewDrop.isCarryoverQuietDay, isFalse);

    // Empty stories and drops -> handled by empty-window quiet card, not carryover.
    final empty = makeEdition(stories: const [], drops: const []);
    expect(empty.isCarryoverQuietDay, isFalse);

    // Only retracted items -> active counts are 0, so not carryover.
    final retractedOnly = makeEdition(
      stories: [makeStory('s1', publishedDate: '2026-12-30', retracted: true)],
      drops: [makeDrop('d1', publishedDate: '2026-12-30', retracted: true)],
    );
    expect(retractedOnly.activeStoryCount, equals(0));
    expect(retractedOnly.activeDropCount, equals(0));
    expect(retractedOnly.isCarryoverQuietDay, isFalse);
  });
}
