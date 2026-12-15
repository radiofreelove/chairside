/// The signed envelope that carries an edition, format version 1.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'format_exception.dart';
import 'json_reader.dart';

/// The largest decoded payload allowed: 512 KB.
const int maxPayloadBytes = 512 * 1024;

/// The length of an Ed25519 signature in bytes.
const int signatureBytes = 64;

/// A key ID: the year and month the key was made, for example `2026-12`.
final keyIdPattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

final _standardBase64 = RegExp(
  r'^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$',
);

/// The longest base64 text that can decode to [maxPayloadBytes].
final int _maxPayloadBase64Length = ((maxPayloadBytes + 2) ~/ 3) * 4;

/// The file served at `/edition/v1/latest.json`.
///
/// Reading an envelope checks its shape only. The signature is verified
/// separately (by the app's Swift bridge, and by the publish job after it
/// uploads), and only verified payload bytes are passed to
/// `Edition.fromBytes`.
final class SignedEditionEnvelope {
  SignedEditionEnvelope({
    required this.keyId,
    required List<int> payload,
    required List<int> signature,
  }) : payload = Uint8List.fromList(payload),
       signature = Uint8List.fromList(signature) {
    if (!keyIdPattern.hasMatch(keyId)) {
      throw ArgumentError.value(keyId, 'keyId', 'must be YYYY-MM');
    }
    if (this.payload.isEmpty || this.payload.length > maxPayloadBytes) {
      throw ArgumentError('The payload must be 1 to $maxPayloadBytes bytes');
    }
    if (this.signature.length != signatureBytes) {
      throw ArgumentError('The signature must be $signatureBytes bytes');
    }
  }

  /// Reads a decoded envelope JSON value.
  ///
  /// Throws [EditionFormatException] naming the first field that breaks the
  /// format. Unknown fields are ignored.
  factory SignedEditionEnvelope.fromJson(Object? json) {
    final reader = JsonObjectReader(json, r'$');
    reader.constant('format', format);
    reader.constant('version', version);
    final keyId = reader.matching('key_id', keyIdPattern, 'YYYY-MM');
    final payload = _decode(
      reader.text('payload'),
      r'$.payload',
      maxLength: _maxPayloadBase64Length,
    );
    if (payload.length > maxPayloadBytes) {
      throw const EditionFormatException(
        r'$.payload',
        'must decode to at most $maxPayloadBytes bytes',
      );
    }
    final signature = _decode(reader.text('signature'), r'$.signature');
    if (signature.length != signatureBytes) {
      throw EditionFormatException(
        r'$.signature',
        'must decode to $signatureBytes bytes, found ${signature.length}',
      );
    }
    return SignedEditionEnvelope(
      keyId: keyId,
      payload: payload,
      signature: signature,
    );
  }

  /// Reads envelope JSON text.
  factory SignedEditionEnvelope.fromJsonText(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      throw EditionFormatException(r'$', 'is not JSON: ${error.message}');
    }
    return SignedEditionEnvelope.fromJson(decoded);
  }

  /// The value of the `format` field.
  static const String format = 'chairside.signed-edition';

  /// The value of the `version` field.
  static const int version = 1;

  final String keyId;

  /// The exact edition JSON bytes that were signed.
  final Uint8List payload;

  /// The Ed25519 signature over [payload].
  final Uint8List signature;

  static Uint8List _decode(String text, String path, {int? maxLength}) {
    if (maxLength != null && text.length > maxLength) {
      throw EditionFormatException(
        path,
        'must decode to at most $maxPayloadBytes bytes',
      );
    }
    if (text.length % 4 != 0 || !_standardBase64.hasMatch(text)) {
      throw EditionFormatException(path, 'must be standard padded base64');
    }
    try {
      return base64.decode(text);
    } on FormatException {
      throw EditionFormatException(path, 'must be standard padded base64');
    }
  }

  /// The JSON value, with fields in a fixed order.
  Map<String, Object?> toJson() => {
    'format': format,
    'version': version,
    'key_id': keyId,
    'payload': base64.encode(payload),
    'signature': base64.encode(signature),
  };

  /// Indented JSON, ending with a newline, as published.
  String toPrettyJson() =>
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';
}
