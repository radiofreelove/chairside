import 'dart:convert';
import 'dart:typed_data';

import '../crypto/ed25519.dart';
import '../crypto/edition_verifier.dart';
import '../crypto/encoding.dart';
import '../design/app_copy.dart';
import '../enums/evidence_labels.dart';
import '../model/calendar_date.dart';
import '../model/edition.dart';
import '../model/story.dart';
import '../reader/comparison.dart';
import '../reader/dates.dart';
import '../reader/model_names.dart';
import '../reader/visit_prep.dart';
import 'number_text.dart';
import 'reader_script.dart';
import 'sample_edition.dart';

/// A full signed edition, and what a reader sees and hears.
Future<Map<String, Object?>> validEditionVectors() async => {
  'about': generatedNotice,
  'now': formatUtcTimestamp(sampleNow),
  'trusted_keys': await sampleTrustedKeys(),
  'envelope': await signedSampleEdition(),
  'edition': sampleEdition.toJson(),
  'display': {
    'date': formatEditionDate(sampleEdition.editionDate),
    'stories': [
      for (final (index, story) in sampleEdition.stories.indexed)
        _display(story, index + 1, sampleEdition.stories.length),
    ],
  },
};

Map<String, Object?> _display(Story story, int position, int total) {
  final certainty = evidenceCertainty(
    story.evidenceStage,
    pathway: story.approvalPathway,
  );
  return {
    'position': AppCopy.storyPosition(position, total),
    'certainty': AppCopy.evidenceStep(
      certainty.label,
      certainty.steps,
      EvidenceCertainty.maxSteps,
    ),
    'published': AppCopy.published(
      formatLongDate(story.primarySource.publishedOn),
    ),
    'citation': formatSourceCitation(story.primarySource),
    'citation_non_breaking': formatSourceCitation(
      story.primarySource,
      nonBreakingDots: true,
    ),
    'audit': auditLine(story.audit),
    'comparison': comparisonJson(findComparison(story.whyItMatters)),
    'listen': listenScript(story, withNotes: false, isRetracted: false),
    'listen_with_notes': listenScript(
      story,
      withNotes: true,
      isRetracted: false,
    ),
    'listen_retracted': listenScript(
      story,
      withNotes: false,
      isRetracted: true,
    ),
  };
}

/// A saved story that is retracted, and another that is corrected.
Future<Map<String, Object?>> retractedEditionVectors() async {
  final later = DateTime.utc(2027, 1, 15, 8, 55);
  final second = Edition(
    editionDate: sampleEdition.editionDate,
    publishedAt: later,
    stories: [
      lungApprovalStory,
      scalpCoolingStory.withCorrection(
        note: 'An earlier version gave the wrong number of centers.',
        updatedAt: later,
      ),
      dpdTestingStory,
    ],
    retractedIds: [exerciseColonStory.id, exerciseGuidelineStory.id],
  );
  const day = '2027-01-15';
  final trustedKeys = await sampleTrustedKeys();
  final script = ReaderScript(
    trustedKeys: {
      for (final MapEntry(key: id, value: key) in trustedKeys.entries)
        id: decodeStrictBase64(key)!,
    },
    envelopes: {
      'first': await signedSampleEdition(),
      'second': await signedSample(second.toJson()),
    },
  );
  await script.edition('first');
  script
    ..save(exerciseColonStory.id, on: day)
    ..question(exerciseColonStory.id, 'Would a program like this suit me?')
    ..save(scalpCoolingStory.id, on: day)
    ..save(mouthCoolingStory.id, on: day);
  await script.edition('second');
  return {
    'about': generatedNotice,
    'now': formatUtcTimestamp(sampleNow),
    'trusted_keys': trustedKeys,
    'envelopes': script.envelopes,
    'steps': script.steps,
    'expected': script.expected(today: day),
  };
}

/// Files that must be refused, with the reason, and a few at the edge that
/// must not be.
Future<Map<String, Object?>> invalidEditionVectors() async {
  final story = mouthCoolingStory;
  Map<String, Object?> edition() => jsonDecode(
    jsonEncode(
      Edition(
        editionDate: sampleEdition.editionDate,
        publishedAt: samplePublishedAt,
        stories: [story],
        retractedIds: const [],
      ).toJson(),
    ),
  ) as Map<String, Object?>;
  Map<String, Object?> empty() => {...edition(), 'stories': <Object?>[]};

  final envelope = await signedSample(empty());
  final payload = envelope['payload']! as String;
  final signature = decodeStrictBase64(envelope['signature']! as String)!;

  Map<String, Object?> file(
    String name,
    EditionRejection? reason,
    Object? file, {
    DateTime? now,
    EditionWatermark? watermark,
  }) => {
    'name': name,
    'expected': reason?.wire ?? 'accepted',
    'now': ?(now == null ? null : formatUtcTimestamp(now)),
    'watermark': ?watermark?.toJson(),
    'file': file is String ? file : jsonEncode(file),
  };
  Future<Map<String, Object?>> signed(
    String name,
    EditionRejection? reason,
    Object? payload, {
    DateTime? now,
    EditionWatermark? watermark,
  }) async => file(
    name,
    reason,
    await signedSample(payload),
    now: now,
    watermark: watermark,
  );

  // Each of these damages one field of a correctly signed edition.
  Future<Map<String, Object?>> damaged(
    String name,
    void Function(Map<String, Object?> edition, Map<String, Object?> story)
    damage, {
    EditionRejection? reason = EditionRejection.malformedPayload,
  }) {
    final json = edition();
    damage(
      json,
      (json['stories']! as List<Object?>).first! as Map<String, Object?>,
    );
    return signed(name, reason, json);
  }

  final urlSafe = Uint8List.fromList([0xfb, 0xff, 0xbf, ...signature.skip(3)]);
  final watermark = EditionWatermark.of(sampleEdition);
  final second = samplePublishedAt.add(const Duration(seconds: 1));
  final latest = samplePublishedAt.subtract(maxClockSkew);
  return {
    'about': generatedNotice,
    'now': formatUtcTimestamp(sampleNow),
    'trusted_keys': await sampleTrustedKeys(),
    'cases': [
      // At the edge, and fine.
      file('a small signed edition', null, envelope),
      await signed('fields added in a later release', null, {
        ...empty(),
        'mood': 'calm',
      }),
      file('an extra field in the outer file', null, {
        ...envelope,
        'mirror': 'none',
      }),
      await damaged('an optional field that is missing', (_, story) {
        story.remove('correction_note');
      }, reason: null),
      file('the same edition again', null, envelope, watermark: watermark),
      file(
        'an edition from exactly 48 hours ahead',
        null,
        envelope,
        now: latest,
      ),

      // The outer file.
      file('a file that is not JSON', EditionRejection.malformedEnvelope, '{'),
      file('an empty file', EditionRejection.malformedEnvelope, ''),
      file('a list', EditionRejection.malformedEnvelope, '[]'),
      file(
        'an edition without its envelope',
        EditionRejection.malformedEnvelope,
        empty(),
      ),
      file('another format', EditionRejection.malformedEnvelope, {
        ...envelope,
        'format': 'chairside.edition',
      }),
      file('a later version', EditionRejection.malformedEnvelope, {
        ...envelope,
        'version': 2,
      }),
      file('a version written as text', EditionRejection.malformedEnvelope, {
        ...envelope,
        'version': '1',
      }),
      file(
        'no signature',
        EditionRejection.malformedEnvelope,
        {...envelope}..remove('signature'),
      ),
      file('an empty signature', EditionRejection.malformedEnvelope, {
        ...envelope,
        'signature': '',
      }),
      file('a key id with a month 13', EditionRejection.malformedEnvelope, {
        ...envelope,
        'key_id': '2000-13',
      }),
      file(
        'a key id with a line break after it',
        EditionRejection.malformedEnvelope,
        {...envelope, 'key_id': '2000-01\n'},
      ),
      {
        'name': 'a file over one megabyte',
        'expected': EditionRejection.malformedEnvelope.wire,
        'file_size': 1048577,
      },

      // The key and the encoding.
      file('a key that nobody trusts', EditionRejection.unknownKey, {
        ...envelope,
        'key_id': '2031-05',
      }),
      file('base64 with a line break in it', EditionRejection.badBase64, {
        ...envelope,
        'payload': '${payload.substring(0, 76)}\n${payload.substring(76)}',
      }),
      file('a signature without its padding', EditionRejection.badBase64, {
        ...envelope,
        'signature': (envelope['signature']! as String).replaceAll('=', ''),
      }),
      file('the alphabet for web addresses', EditionRejection.badBase64, {
        ...envelope,
        'signature': base64Url.encode(urlSafe),
      }),
      file('stray bits after the last byte', EditionRejection.badBase64, {
        ...envelope,
        'signature': _withStrayBits(envelope['signature']! as String),
      }),
      {
        'name': 'a payload one byte over the limit',
        'expected': EditionRejection.payloadTooLarge.wire,
        'payload_size': 524289,
      },
      {
        'name': 'a payload exactly at the limit, with no real signature',
        'expected': EditionRejection.badSignature.wire,
        'payload_size': 524288,
      },

      // The signature.
      file('one changed byte', EditionRejection.badSignature, {
        ...envelope,
        'payload': _withChangedByte(payload),
      }),
      file(
        'the payload of another signed edition',
        EditionRejection.badSignature,
        {...envelope, 'payload': (await signedSample(edition()))['payload']},
      ),
      file('one flipped signature bit', EditionRejection.badSignature, {
        ...envelope,
        'signature': encodeStandardBase64(
          Uint8List.fromList(signature)..[10] ^= 1,
        ),
      }),
      file('a signature of 63 bytes', EditionRejection.badSignature, {
        ...envelope,
        'signature': encodeStandardBase64(signature.take(63).toList()),
      }),
      file(
        'a signature by another key under the trusted id',
        EditionRejection.badSignature,
        (await signEditionPayload(
          payload: utf8.encode(jsonEncode(empty())),
          keyId: sampleKeyId,
          signer: await Ed25519Signer.fromSeed(
            Uint8List.fromList(List.filled(32, 7)),
          ),
        )).toJson(),
      ),

      // Correctly signed, but not an edition.
      await signed('a signed list', EditionRejection.malformedPayload, [1]),
      await damaged('another format inside', (edition, _) {
        edition['format'] = 'chairside.signed-edition';
      }),
      await damaged('no stories field', (edition, _) {
        edition.remove('stories');
      }),
      await damaged('a day that does not exist', (edition, _) {
        edition['edition_date'] = '2027-02-29';
      }),
      await damaged('a date in another order', (edition, _) {
        edition['edition_date'] = '15-01-2027';
      }),
      await damaged('a time zone other than UTC', (edition, _) {
        edition['published_at'] = '2027-01-15T08:21:04+00:00';
      }),
      await damaged('a time with fractions of a second', (_, story) {
        story['updated_at'] = '2027-01-15T08:20:00.5Z';
      }),
      await damaged('a story listed twice', (edition, story) {
        edition['stories'] = [story, story];
      }),
      await damaged('a story that is also retracted', (edition, story) {
        edition['retracted_ids'] = [story['id']];
      }),
      await damaged('a retracted id listed twice', (edition, _) {
        const id = '00000000-0000-4000-8000-000000000001';
        edition['retracted_ids'] = [id, id];
      }),
      await damaged('a retracted id that is not a UUID', (edition, _) {
        edition['retracted_ids'] = ['story-1'];
      }),
      await damaged('an uppercase id', (_, story) {
        story['id'] = (story['id']! as String).toUpperCase();
      }),
      await damaged('an unknown topic', (_, story) {
        story['cancer_tag'] = 'Lifestyle';
      }),
      await damaged('an unknown evidence stage', (_, story) {
        story['evidence_stage'] = 'press_release';
      }),
      await damaged('an empty headline', (_, story) {
        story['headline'] = '';
      }),
      await damaged('a missing headline', (_, story) {
        story.remove('headline');
      }),
      await damaged('a flag written as text', (_, story) {
        story['is_supportive_care'] = 'true';
      }),
      await damaged('an empty correction note', (_, story) {
        story['correction_note'] = '';
      }),
      await damaged('a source link without https', (_, story) {
        _source(story)['url'] = 'http://doi.org/10.5555/example';
      }),
      await damaged('a source link with a user name', (_, story) {
        _source(story)['url'] = 'https://doi.org@example.com/10.5555/example';
      }),
      await damaged('a source link that runs a script', (_, story) {
        _source(story)['url'] = 'javascript:alert(1)';
      }),
      await damaged('a source link with a line break after it', (_, story) {
        _source(story)['url'] = 'https://doi.org/10.5555/example\n';
      }),
      await damaged('a negative count', (_, story) {
        (story['audit']! as Map<String, Object?>)['verified_claims'] = -1;
      }),
      await damaged('an auditor without a name', (_, story) {
        (story['audit']! as Map<String, Object?>)['auditor_models'] = [''];
      }),
      await damaged('a takeaway without its text', (_, story) {
        story['key_takeaways'] = [
          {'label': 'The catch'},
        ];
      }),

      // Correct in every way, but at the wrong time.
      file(
        'an edition more than 48 hours ahead',
        EditionRejection.futureDated,
        envelope,
        now: latest.subtract(const Duration(seconds: 1)),
      ),
      await signed('a day far in the future', EditionRejection.futureDated, {
        ...empty(),
        'edition_date': '2031-01-01',
      }),
      file(
        'an edition one second older than the last one',
        EditionRejection.rolledBack,
        envelope,
        watermark: EditionWatermark(
          editionDate: sampleEdition.editionDate,
          publishedAt: second,
        ),
      ),
      file(
        'an edition for an earlier day, signed later',
        EditionRejection.rolledBack,
        envelope,
        watermark: EditionWatermark(
          editionDate: sampleEdition.editionDate.addDays(1),
          publishedAt: samplePublishedAt.subtract(const Duration(days: 1)),
        ),
      ),
    ],
  };
}

Map<String, Object?> _source(Map<String, Object?> story) =>
    story['primary_source']! as Map<String, Object?>;

/// Changes one letter of the signed text and keeps the base64 correct.
String _withChangedByte(String payload) {
  final bytes = decodeStrictBase64(payload)!;
  bytes[bytes.length ~/ 2] ^= 1;
  return encodeStandardBase64(bytes);
}

/// Sets bits that decode to nothing, so two texts would give the same bytes.
String _withStrayBits(String signature) {
  const alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  // The last group holds one byte in two letters, so the second letter has
  // four bits to spare.
  final last = signature.lastIndexOf(RegExp('[^=]'));
  final next = alphabet[alphabet.indexOf(signature[last]) + 1];
  return signature.replaceRange(last, last + 1, next);
}
