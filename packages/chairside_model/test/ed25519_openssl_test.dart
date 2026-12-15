@TestOn('vm')
library;

import 'dart:io';

import 'package:chairside_model/src/ed25519.dart';
import 'package:test/test.dart';

bool _hasOpenssl() {
  try {
    return Process.runSync('openssl', ['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  group('signatures made by OpenSSL', () {
    final skip = _hasOpenssl() ? false : 'openssl is not installed';

    test('verify, and fail after any change', () {
      final work = Directory.systemTemp.createTempSync('chairside_ed25519_');
      try {
        final key = '${work.path}/key.pem';
        final made = Process.runSync('openssl', [
          'genpkey',
          '-algorithm',
          'ed25519',
          '-out',
          key,
        ]);
        expect(made.exitCode, 0, reason: '${made.stderr}');
        final der = Process.runSync('openssl', [
          'pkey',
          '-in',
          key,
          '-pubout',
          '-outform',
          'DER',
        ], stdoutEncoding: null);
        final publicKey = (der.stdout as List<int>).sublist(12);
        expect(publicKey, hasLength(32));

        for (final length in [1, 2, 127, 128, 129, 1000, 70000]) {
          final message = [for (var i = 0; i < length; i++) (i * 7) % 256];
          File('${work.path}/m.bin').writeAsBytesSync(message);
          final signed = Process.runSync('openssl', [
            'pkeyutl',
            '-sign',
            '-inkey',
            key,
            '-rawin',
            '-in',
            '${work.path}/m.bin',
            '-out',
            '${work.path}/s.bin',
          ]);
          expect(signed.exitCode, 0, reason: '${signed.stderr}');
          final signature = File('${work.path}/s.bin').readAsBytesSync();
          expect(
            ed25519Verify(
              publicKey: publicKey,
              message: message,
              signature: signature,
            ),
            isTrue,
            reason: '$length bytes',
          );
          final changed = [...message]..[length ~/ 2] ^= 0x04;
          expect(
            ed25519Verify(
              publicKey: publicKey,
              message: changed,
              signature: signature,
            ),
            isFalse,
            reason: '$length bytes, changed',
          );
        }
      } finally {
        work.deleteSync(recursive: true);
      }
    }, skip: skip);
  });
}
