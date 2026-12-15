/// The real network transport, built on dart:io.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'safe_fetch.dart';

/// Sends requests with dart:io, connecting to the address the fetcher
/// checked.
///
/// The address passed in came from a lookup of the URL's host, so it carries
/// that host name; TLS uses the name for SNI and certificate checks while the
/// TCP connection goes to the checked address. With [useEnvironmentProxy]
/// the request goes through the proxy named in the environment instead (a
/// development mode; see [SafeFetcher.resolveLocally]).
final class IoTransport implements Transport {
  const IoTransport({this.useEnvironmentProxy = false});

  final bool useEnvironmentProxy;

  @override
  Future<TransportResponse> get(
    Uri uri, {
    required InternetAddress? address,
    required Map<String, String> headers,
    required int maxBytes,
    required Duration timeout,
  }) async {
    if (address == null && !useEnvironmentProxy) {
      throw FetchException(uri, 'No checked address to connect to');
    }
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 5)
      ..autoUncompress = true
      ..userAgent = null
      ..findProxy = (useEnvironmentProxy
          ? HttpClient.findProxyFromEnvironment
          : (_) => 'DIRECT')
      ..connectionFactory = (Uri url, String? proxyHost, int? proxyPort) {
        if (proxyHost != null && proxyPort != null) {
          return Socket.startConnect(proxyHost, proxyPort);
        }
        if (address == null) {
          throw FetchException(url, 'No checked address to connect to');
        }
        return SecureSocket.startConnect(address, 443);
      };
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.followRedirects = false;
      request.persistentConnection = false;
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(timeout);
      final collected = <String, String>{};
      response.headers.forEach((name, values) {
        collected[name.toLowerCase()] = values.join(', ');
      });
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        builder.add(chunk);
        if (builder.length > maxBytes) {
          throw FetchException(uri, 'Response is larger than $maxBytes bytes');
        }
      }
      return TransportResponse(
        statusCode: response.statusCode,
        headers: collected,
        body: builder.takeBytes(),
      );
    } finally {
      client.close(force: true);
    }
  }
}
