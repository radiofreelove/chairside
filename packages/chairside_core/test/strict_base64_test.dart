import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  test('decodes canonical standard base64 with padding', () {
    expect(decodeStrictBase64('AAEC'), [0, 1, 2]);
    expect(decodeStrictBase64('/+8='), [255, 239]);
    expect(decodeStrictBase64('/w=='), [255]);
  });

  test('round-trips every byte value', () {
    final bytes = Uint8List.fromList(List.generate(256, (i) => i));
    expect(decodeStrictBase64(encodeStandardBase64(bytes)), bytes);
  });

  test('rejects anything that is not canonical standard base64', () {
    const bad = {
      '': 'empty',
      'AAE': 'missing padding',
      'AAE==': 'wrong padding',
      '_-8=': 'URL-safe alphabet',
      'AA\nEC': 'line break',
      ' AAEC': 'leading space',
      'AAEC\n': 'trailing line break',
      'A===': 'impossible length',
      '=AAA': 'padding first',
      'AA=A': 'padding in the middle',
      '/x==': 'leftover bits set, one byte',
      '/+9=': 'leftover bits set, two bytes',
    };
    bad.forEach((value, reason) {
      expect(decodeStrictBase64(value), isNull, reason: reason);
    });
  });
}
