import 'package:meta/meta.dart';

import 'json_object.dart';
import 'wire_patterns.dart';

/// The largest decoded payload that any reader accepts, in bytes.
const maxPayloadBytes = 524288;

/// The largest signed envelope that any reader will look at, in bytes.
const maxEnvelopeBytes = 1048576;

/// The outer file: a base64 payload, a signature, and the id of the key.
///
/// Holding one of these proves nothing. Use `verifyAndParseEdition` to check
/// the signature before reading the payload.
@immutable
final class SignedEditionEnvelope {
  /// Creates an envelope.
  const SignedEditionEnvelope({
    required this.keyId,
    required this.payload,
    required this.signature,
  });

  /// Reads an envelope from its wire form.
  factory SignedEditionEnvelope.fromJson(Object? value) {
    final json = JsonObject.of(value)
      ..constantText('format', formatName)
      ..constantInteger('version', formatVersion);
    final keyId = json.text('key_id');
    if (!isKeyId(keyId)) json.fail('key_id', 'not a YYYY-MM key id');
    return SignedEditionEnvelope(
      keyId: keyId,
      payload: json.text('payload'),
      signature: json.text('signature'),
    );
  }

  /// The value of the `format` field.
  static const formatName = 'chairside.signed-edition';

  /// The value of the `version` field.
  static const formatVersion = 1;

  /// Which trusted key signed the payload, such as `2027-01`.
  final String keyId;

  /// The edition JSON in standard base64.
  final String payload;

  /// The 64-byte Ed25519 signature in standard base64.
  final String signature;

  /// The wire form.
  Map<String, Object?> toJson() => {
    'format': formatName,
    'version': formatVersion,
    'key_id': keyId,
    'payload': payload,
    'signature': signature,
  };
}
