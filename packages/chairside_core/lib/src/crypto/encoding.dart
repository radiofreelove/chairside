import 'dart:convert';
import 'dart:typed_data';

import '../model/wire_patterns.dart';

final _base64 = RegExp(base64Pattern);

/// Decodes canonical standard base64, or returns null.
///
/// Dart's own decoder also accepts the URL-safe alphabet and stray bits at the
/// end. Both are rejected here so that one signature has one written form.
Uint8List? decodeStrictBase64(String value) {
  if (value.isEmpty || !_base64.hasMatch(value)) return null;
  final Uint8List bytes;
  try {
    bytes = base64.decode(value);
  } on FormatException {
    return null;
  }
  return base64.encode(bytes) == value ? bytes : null;
}

/// Encodes [bytes] as standard base64 with padding and no line breaks.
String encodeStandardBase64(List<int> bytes) => base64.encode(bytes);

/// Decodes lowercase or uppercase hex.
///
/// Throws a [FormatException] for an odd length or a character that is not a
/// hex digit.
Uint8List decodeHex(String value) {
  if (value.length.isOdd) throw const FormatException('Odd hex length');
  final bytes = Uint8List(value.length ~/ 2);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] =
        (_nibble(value.codeUnitAt(i * 2)) << 4) |
        _nibble(value.codeUnitAt(i * 2 + 1));
  }
  return bytes;
}

/// Writes [bytes] as lowercase hex.
String encodeHex(List<int> bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

int _nibble(int unit) => switch (unit) {
  >= 0x30 && <= 0x39 => unit - 0x30,
  >= 0x61 && <= 0x66 => unit - 0x61 + 10,
  >= 0x41 && <= 0x46 => unit - 0x41 + 10,
  _ => throw const FormatException('Not a hex digit'),
};
