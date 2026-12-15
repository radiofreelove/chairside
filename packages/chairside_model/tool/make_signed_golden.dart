// Makes test/goldens/signed_edition.json and test/goldens/test_public_key.json
// from test/goldens/edition_full.json.
//
// Uses a throwaway Ed25519 key made by openssl in a temporary folder. The
// private key is deleted when the script ends and is never committed. Run
// from packages/chairside_model:
//
//   dart run tool/make_signed_golden.dart

import 'dart:convert';
import 'dart:io';

import 'package:chairside_model/chairside_model.dart';

/// The key ID for test keys. No real key can have this ID.
const testKeyId = '2000-01';

Future<void> main() async {
  final edition = Edition.fromJsonText(
    File('test/goldens/edition_full.json').readAsStringSync(),
  );
  final work = Directory.systemTemp.createTempSync('chairside_golden_');
  try {
    final key = '${work.path}/key.pem';
    final payload = File('${work.path}/payload.bin')
      ..writeAsBytesSync(edition.toPayloadBytes());
    final signature = '${work.path}/signature.bin';
    final publicKey = '${work.path}/public.der';
    await _openssl(['genpkey', '-algorithm', 'ed25519', '-out', key]);
    await _openssl([
      'pkeyutl',
      '-sign',
      '-inkey',
      key,
      '-rawin',
      '-in',
      payload.path,
      '-out',
      signature,
    ]);
    await _openssl([
      'pkey',
      '-in',
      key,
      '-pubout',
      '-outform',
      'DER',
      '-out',
      publicKey,
    ]);
    final der = File(publicKey).readAsBytesSync();
    final envelope = SignedEditionEnvelope(
      keyId: testKeyId,
      payload: payload.readAsBytesSync(),
      signature: File(signature).readAsBytesSync(),
    );
    File('test/goldens/signed_edition.json')
        .writeAsStringSync(envelope.toPrettyJson());
    const encoder = JsonEncoder.withIndent('  ');
    File('test/goldens/test_public_key.json').writeAsStringSync(
      '${encoder.convert({'key_id': testKeyId, 'algorithm': 'Ed25519', 'public_key': base64.encode(der.sublist(der.length - 32)), 'note': 'Throwaway test key. The private key was deleted after '
          'signing signed_edition.json. Never trust this key in the app.'})}\n',
    );
    stdout.writeln('Wrote signed_edition.json and test_public_key.json');
  } finally {
    work.deleteSync(recursive: true);
  }
}

Future<void> _openssl(List<String> arguments) async {
  final result = await Process.run('openssl', arguments);
  if (result.exitCode != 0) {
    stderr.writeln(result.stderr);
    exit(1);
  }
}
