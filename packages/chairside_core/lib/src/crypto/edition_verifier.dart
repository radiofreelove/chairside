import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../model/calendar_date.dart';
import '../model/edition.dart';
import '../model/edition_format_exception.dart';
import '../model/signed_edition_envelope.dart';
import '../model/wire_patterns.dart';
import 'ed25519.dart';
import 'encoding.dart';

/// How far ahead of the clock an edition may be dated.
///
/// A signed edition from far in the future would move the rollback watermark
/// past every real edition, so it is refused. Two days leaves room for time
/// zones and slow clocks.
const maxClockSkew = Duration(hours: 48);

/// Why an edition was refused.
enum EditionRejection {
  /// The outer file is not a valid envelope.
  malformedEnvelope('malformed_envelope'),

  /// No trusted key has this id.
  unknownKey('unknown_key'),

  /// The payload or signature is not canonical standard base64.
  badBase64('bad_base64'),

  /// The decoded payload is larger than [maxPayloadBytes].
  payloadTooLarge('payload_too_large'),

  /// The signature does not match the payload and key.
  badSignature('bad_signature'),

  /// The payload was signed but breaks the edition format.
  malformedPayload('malformed_payload'),

  /// The edition is dated too far in the future.
  futureDated('future_dated'),

  /// The edition is older than one this device already accepted.
  rolledBack('rolled_back');

  const EditionRejection(this.wire);

  /// The name used in the shared test vectors.
  final String wire;
}

/// Thrown when an edition cannot be trusted.
final class EditionVerificationException implements Exception {
  /// Creates an exception for [reason].
  const EditionVerificationException(this.reason, [this.detail]);

  /// Why the edition was refused.
  final EditionRejection reason;

  /// Extra detail for logs, without any edition text.
  final String? detail;

  @override
  String toString() =>
      'Edition refused: ${reason.wire}${detail == null ? '' : ' ($detail)'}.';
}

/// An edition whose signature was checked, with the exact bytes that were
/// signed.
@immutable
final class VerifiedEdition {
  /// Creates a verified edition. Only [verifyAndParseEdition] should do this.
  @internal
  const VerifiedEdition({
    required this.envelope,
    required this.payloadBytes,
    required this.edition,
  });

  /// The outer file.
  final SignedEditionEnvelope envelope;

  /// The signed bytes.
  final Uint8List payloadBytes;

  /// The parsed edition.
  final Edition edition;
}

/// Verifies a signed edition file and reads it.
///
/// The order matters. The envelope is read, the key is looked up in
/// [trustedKeys], the base64 is decoded, and the Ed25519 signature is checked
/// before a single byte of the payload is treated as JSON.
///
/// Throws an [EditionVerificationException] when anything is wrong. [now]
/// defaults to the current time.
Future<VerifiedEdition> verifyAndParseEdition(
  Uint8List rawJson,
  Map<String, Uint8List> trustedKeys, {
  DateTime? now,
}) async {
  final envelope = _readEnvelope(rawJson);

  final publicKey = trustedKeys[envelope.keyId];
  if (publicKey == null) {
    throw const EditionVerificationException(EditionRejection.unknownKey);
  }

  if (envelope.payload.length > _maxPayloadCharacters) {
    throw const EditionVerificationException(EditionRejection.payloadTooLarge);
  }
  final payload = decodeStrictBase64(envelope.payload);
  final signature = decodeStrictBase64(envelope.signature);
  if (payload == null || signature == null) {
    throw const EditionVerificationException(EditionRejection.badBase64);
  }
  if (payload.length > maxPayloadBytes) {
    throw const EditionVerificationException(EditionRejection.payloadTooLarge);
  }

  final matches = await verifyEd25519(
    publicKey: publicKey,
    message: payload,
    signature: signature,
  );
  if (!matches) {
    throw const EditionVerificationException(EditionRejection.badSignature);
  }

  final Edition edition;
  try {
    edition = Edition.fromJson(jsonDecode(utf8.decode(payload)));
  } on EditionFormatException catch (error) {
    throw EditionVerificationException(
      EditionRejection.malformedPayload,
      '${error.path}: ${error.problem}',
    );
  } on FormatException {
    throw const EditionVerificationException(EditionRejection.malformedPayload);
  }

  final latest = (now ?? DateTime.now()).toUtc().add(maxClockSkew);
  if (edition.publishedAt.isAfter(latest) ||
      edition.editionDate.startUtc.isAfter(latest)) {
    throw const EditionVerificationException(EditionRejection.futureDated);
  }

  return VerifiedEdition(
    envelope: envelope,
    payloadBytes: payload,
    edition: edition,
  );
}

/// The base64 length of a payload of exactly [maxPayloadBytes].
const _maxPayloadCharacters = (maxPayloadBytes + 2) ~/ 3 * 4;

SignedEditionEnvelope _readEnvelope(Uint8List rawJson) {
  if (rawJson.length > maxEnvelopeBytes) {
    throw const EditionVerificationException(
      EditionRejection.malformedEnvelope,
      'too large',
    );
  }
  try {
    return SignedEditionEnvelope.fromJson(jsonDecode(utf8.decode(rawJson)));
  } on EditionFormatException catch (error) {
    throw EditionVerificationException(
      EditionRejection.malformedEnvelope,
      '${error.path}: ${error.problem}',
    );
  } on FormatException {
    throw const EditionVerificationException(
      EditionRejection.malformedEnvelope,
      'not JSON',
    );
  }
}

/// Signs [payload] and wraps it in an envelope for [keyId].
Future<SignedEditionEnvelope> signEditionPayload({
  required Uint8List payload,
  required String keyId,
  required Ed25519Signer signer,
}) async {
  if (payload.isEmpty || payload.length > maxPayloadBytes) {
    throw ArgumentError(
      'A payload has 1 to $maxPayloadBytes bytes, not ${payload.length}.',
    );
  }
  if (!isKeyId(keyId)) throw ArgumentError('Not a key id: $keyId');
  return SignedEditionEnvelope(
    keyId: keyId,
    payload: encodeStandardBase64(payload),
    signature: encodeStandardBase64(await signer.sign(payload)),
  );
}

/// The newest edition a device has accepted.
@immutable
final class EditionWatermark implements Comparable<EditionWatermark> {
  /// Creates a watermark.
  const EditionWatermark({
    required this.editionDate,
    required this.publishedAt,
  });

  /// The watermark of [edition].
  factory EditionWatermark.of(Edition edition) => EditionWatermark(
    editionDate: edition.editionDate,
    publishedAt: edition.publishedAt,
  );

  /// Reads a stored watermark.
  factory EditionWatermark.fromJson(Map<String, Object?> json) {
    final date = json['edition_date'];
    final at = json['published_at'];
    final editionDate = date is String ? CalendarDate.tryParse(date) : null;
    final publishedAt = at is String ? parseUtcTimestamp(at) : null;
    if (editionDate == null) {
      throw const EditionFormatException('edition_date', 'not a date');
    }
    if (publishedAt == null) {
      throw const EditionFormatException('published_at', 'not a timestamp');
    }
    return EditionWatermark(editionDate: editionDate, publishedAt: publishedAt);
  }

  /// The edition's day.
  final CalendarDate editionDate;

  /// When the edition was signed.
  final DateTime publishedAt;

  /// The stored form.
  Map<String, Object?> toJson() => {
    'edition_date': editionDate.toString(),
    'published_at': formatUtcTimestamp(publishedAt),
  };

  @override
  int compareTo(EditionWatermark other) {
    final byDate = editionDate.compareTo(other.editionDate);
    return byDate != 0 ? byDate : publishedAt.compareTo(other.publishedAt);
  }

  @override
  bool operator ==(Object other) =>
      other is EditionWatermark &&
      other.editionDate == editionDate &&
      other.publishedAt == publishedAt;

  @override
  int get hashCode => Object.hash(editionDate, publishedAt);
}

/// Stops an attacker from replaying an old, validly signed edition.
abstract final class WatermarkGuard {
  /// Whether [incoming] is the same as or newer than [persisted].
  static bool accepts({
    required EditionWatermark? persisted,
    required EditionWatermark incoming,
  }) => persisted == null || incoming.compareTo(persisted) >= 0;
}
