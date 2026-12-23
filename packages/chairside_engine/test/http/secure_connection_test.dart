@Tags(['loopback'])
library;

import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Makes a throwaway certificate for `feed.example.org`.
///
/// The key exists only in a temporary folder while the test runs.
Future<({SecurityContext server, SecurityContext client})> _contexts(
  Directory folder,
) async {
  final certificate = p.join(folder.path, 'certificate.pem');
  final key = p.join(folder.path, 'key.pem');
  final result = await Process.run('openssl', [
    ...['req', '-x509', '-newkey', 'ec', '-pkeyopt'],
    ...['ec_paramgen_curve:prime256v1', '-nodes', '-days', '2'],
    ...['-subj', '/CN=feed.example.org'],
    ...['-addext', 'subjectAltName=DNS:feed.example.org'],
    ...['-keyout', key, '-out', certificate],
  ]);
  if (result.exitCode != 0) throw StateError('${result.stderr}');
  return (
    server: SecurityContext()
      ..useCertificateChain(certificate)
      ..usePrivateKey(key),
    client: SecurityContext()..setTrustedCertificates(certificate),
  );
}

void main() {
  late HttpServer server;
  late SecurityContext trusting;

  setUpAll(() async {
    final folder = Directory.systemTemp.createTempSync('chairside_tls_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final contexts = await _contexts(folder);
    trusting = contexts.client;
    server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      contexts.server,
    );
    server.listen((request) async {
      request.response.write('for ${request.headers.host}');
      await request.response.close();
    });
  });

  tearDownAll(() => server.close(force: true));

  SafeHttpClient client({SecurityContext? context}) => SafeHttpClient(
    lookup: (_) async => [InternetAddress('93.184.215.14')],
    connect: (address, host) => connectSecurely(
      server.address,
      host,
      port: server.port,
      context: context,
    ),
  );

  test('opens when the certificate is for the host in the link', () async {
    final page = await client(context: trusting)
        .fetch(Uri.parse('https://feed.example.org/'));
    expect(page.text, 'for feed.example.org');
  });

  test('fails when the certificate is for another host', () async {
    await expectLater(
      client(context: trusting).fetch(Uri.parse('https://www.example.org/')),
      throwsA(isA<PageFetchException>()),
    );
  });

  test('fails when nobody vouches for the certificate', () async {
    await expectLater(
      client().fetch(Uri.parse('https://feed.example.org/')),
      throwsA(isA<PageFetchException>()),
    );
  });
}
