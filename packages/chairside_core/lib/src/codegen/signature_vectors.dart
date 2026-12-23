import 'dart:typed_data';

import '../crypto/encoding.dart';
import 'number_text.dart';
import 'rfc8032_vectors.dart';

/// The Ed25519 vectors from RFC 8032, and copies that must be refused.
Map<String, Object?> signatureVectors() => {
  'about': generatedNotice,
  'source': 'RFC 8032, section 7.1. The refused copies are made from it.',
  'cases': [
    for (final vector in rfc8032Vectors)
      _case(
        vector.name,
        publicKey: decodeHex(vector.publicKey),
        message: decodeHex(vector.message),
        signature: decodeHex(vector.signature),
        isValid: true,
      ),
    ..._refused(),
  ],
};

List<Map<String, Object?>> _refused() {
  final vector = rfc8032Vectors[2];
  final key = decodeHex(vector.publicKey);
  final message = decodeHex(vector.message);
  final signature = decodeHex(vector.signature);
  final otherKey = decodeHex(rfc8032Vectors[1].publicKey);

  Map<String, Object?> refused(
    String name, {
    Uint8List? publicKey,
    Uint8List? message_,
    Uint8List? signature_,
  }) => _case(
    name,
    publicKey: publicKey ?? key,
    message: message_ ?? message,
    signature: signature_ ?? signature,
    isValid: false,
  );

  return [
    refused('one message bit flipped', message_: _flipped(message, 0)),
    refused(
      'one byte added to the message',
      message_: Uint8List.fromList([...message, 0]),
    ),
    refused('one bit of R flipped', signature_: _flipped(signature, 5)),
    refused('one bit of S flipped', signature_: _flipped(signature, 40)),
    refused(
      'S raised by the group order, which a loose check accepts',
      signature_: _withRaisedScalar(signature),
    ),
    refused(
      'a signature that is one byte short',
      signature_: Uint8List.sublistView(signature, 0, 63),
    ),
    refused(
      'a signature that is one byte long',
      signature_: Uint8List.fromList([...signature, 0]),
    ),
    refused('an empty signature', signature_: Uint8List(0)),
    refused('the key of another vector', publicKey: otherKey),
    refused(
      'a key that is one byte short',
      publicKey: Uint8List.sublistView(key, 0, 31),
    ),
    refused(
      'a key whose y value is not below the field prime',
      publicKey: decodeHex('ee${'ff' * 30}7f'),
    ),
    refused(
      'a key that sets the sign of a zero x value',
      publicKey: decodeHex('01${'00' * 30}80'),
    ),
    refused(
      'an R value that is not below the field prime',
      signature_: Uint8List.fromList([
        ...decodeHex('ee${'ff' * 30}7f'),
        ...signature.skip(32),
      ]),
    ),
  ];
}

Map<String, Object?> _case(
  String name, {
  required Uint8List publicKey,
  required Uint8List message,
  required Uint8List signature,
  required bool isValid,
}) => {
  'name': name,
  'public_key': encodeHex(publicKey),
  'message': encodeHex(message),
  'signature': encodeHex(signature),
  'valid': isValid,
};

Uint8List _flipped(Uint8List bytes, int index) =>
    Uint8List.fromList(bytes)..[index] ^= 1;

/// The same signature with the group order added to its scalar.
Uint8List _withRaisedScalar(Uint8List signature) {
  final order = decodeHex(
    'edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010',
  );
  final result = Uint8List.fromList(signature);
  var carry = 0;
  for (var i = 0; i < 32; i++) {
    final sum = result[32 + i] + order[i] + carry;
    result[32 + i] = sum & 0xff;
    carry = sum >> 8;
  }
  return result;
}
