import 'dart:convert';

import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

String _hex(List<int> bytes) =>
    [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

void main() {
  // NIST FIPS 180-4 example vectors and well-known digests.
  test('hashes the empty string', () {
    expect(
      sha256Hex(''),
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    );
  });

  test('hashes "abc"', () {
    expect(
      sha256Hex('abc'),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
  });

  test('hashes the two-block NIST message', () {
    expect(
      sha256Hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
      '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
    );
  });

  test('hashes one million a characters', () {
    expect(
      sha256Hex('a' * 1000000),
      'cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0',
    );
  });

  test('handles messages at the padding boundaries', () {
    // 55 bytes fit in one block with padding; 56 need a second block.
    expect(
      sha256Hex('a' * 55),
      '9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318',
    );
    expect(
      sha256Hex('a' * 56),
      'b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a',
    );
    expect(
      sha256Hex('a' * 64),
      'ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb',
    );
  });

  test('hashes UTF-8 bytes', () {
    expect(_hex(sha256(utf8.encode('abc'))), sha256Hex('abc'));
    expect(sha256Hex('caf\u00E9'), isNot(sha256Hex('cafe')));
  });
}
