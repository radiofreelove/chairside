import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Error raised when an outbound request violates SSRF, HTTPS, or size policy.
final class SafeHttpException implements Exception {
  /// Creates a safe HTTP exception.
  const SafeHttpException(this.message);

  /// Human-readable error message.
  final String message;

  @override
  String toString() => 'SafeHttpException: $message';
}

/// Validates whether [address] is a globally routable public IP address.
bool isGlobalIpAddress(InternetAddress address) {
  if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
    return false;
  }
  final raw = address.rawAddress;
  if (address.type == InternetAddressType.IPv4 && raw.length == 4) {
    final a = raw[0];
    final b = raw[1];
    if (a == 0) return false;
    if (a == 10) return false;
    if (a == 100 && b >= 64 && b <= 127) return false;
    if (a == 127) return false;
    if (a == 169 && b == 254) return false;
    if (a == 172 && b >= 16 && b <= 31) return false;
    if (a == 192 && b == 168) return false;
    if (a == 192 && b == 0 && raw[2] == 2) return false;
    if (a == 198 && (b == 18 || b == 19)) return false;
    if (a >= 224) return false;
    return true;
  }
  if (address.type == InternetAddressType.IPv6 && raw.length == 16) {
    // Reject unique local addresses (fc00::/7) and unspecified ::.
    if ((raw[0] & 0xfe) == 0xfc) return false;
    if (raw.every((byte) => byte == 0)) return false;
    if (raw[0] == 0xfe && (raw[1] & 0xc0) == 0x80) return false;
    if (raw[0] == 0xff) return false;
    return true;
  }
  return false;
}

/// Result returned from [SafeHttpClient.getText].
final class SafeHttpResponse {
  /// Creates a safe HTTP response.
  const SafeHttpResponse({
    required this.statusCode,
    required this.finalUrl,
    required this.body,
    required this.headers,
  });

  /// HTTP status code.
  final int statusCode;

  /// Canonical URL after safe redirects.
  final Uri finalUrl;

  /// Response body text capped at configured byte/char bounds.
  final String body;

  /// Response headers.
  final Map<String, String> headers;
}

/// Hardened HTTPS-only HTTP client enforcing SSRF, redirect, rate, and size caps.
final class SafeHttpClient {
  /// Creates a safe HTTP client with injectable DNS lookup and transport.
  SafeHttpClient({
    http.Client? client,
    Future<List<InternetAddress>> Function(String host)? lookup,
    this.maxRedirects = 5,
    this.maxBodyBytes = 5 * 1024 * 1024,
    this.timeout = const Duration(seconds: 30),
    this.maxSourceChars = 12000,
    Set<String>? blockedHosts,
  }) : _client = client ?? http.Client(),
       _lookup = lookup ?? InternetAddress.lookup,
       _blockedHosts =
           blockedHosts ??
           const {
             'prnewswire.com',
             'businesswire.com',
             'globenewswire.com',
             'accesswire.com',
             'newswire.ca',
             'einpresswire.com',
             'prweb.com',
             'newsfilecorp.com',
             'newsdirect.com',
           };

  final http.Client _client;
  final Future<List<InternetAddress>> Function(String host) _lookup;
  final Set<String> _blockedHosts;

  /// Maximum manual redirect hops.
  final int maxRedirects;

  /// Maximum raw response body size in bytes (`5 MiB`).
  final int maxBodyBytes;

  /// Per-request timeout (`30s`).
  final Duration timeout;

  /// Character cap applied when reading public source text (`12,000` chars).
  final int maxSourceChars;

  /// Validates [uri] against HTTPS port 443, blocked hosts, and global IP DNS rules.
  Future<void> validateUri(Uri uri) async {
    if (uri.scheme.toLowerCase() != 'https') {
      throw SafeHttpException('Blocked non-HTTPS scheme: ${uri.scheme}.');
    }
    final port = uri.hasPort ? uri.port : 443;
    if (port != 443) {
      throw SafeHttpException('Blocked non-443 port: $port.');
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty || host == 'localhost') {
      throw SafeHttpException('Blocked invalid or local host: "$host".');
    }
    if (_blockedHosts.any((b) => host == b || host.endsWith('.$b'))) {
      throw SafeHttpException('Blocked commercial wire host: $host.');
    }
    final literal = InternetAddress.tryParse(host);
    if (literal != null) {
      if (!isGlobalIpAddress(literal)) {
        throw SafeHttpException('Blocked non-global IP literal: $host.');
      }
      return;
    }
    final addresses = await _lookup(host);
    if (addresses.isEmpty) {
      throw SafeHttpException('DNS returned no addresses for $host.');
    }
    for (final addr in addresses) {
      if (!isGlobalIpAddress(addr)) {
        throw SafeHttpException(
          'Blocked non-global DNS address ${addr.address} for $host.',
        );
      }
    }
  }

  /// Fetches UTF-8 text from [initialUrl] with manual redirect re-validation.
  Future<SafeHttpResponse> getText(
    Uri initialUrl, {
    bool enforceSourceCharCap = false,
  }) async {
    var current = initialUrl;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      await validateUri(current);
      final req = http.Request('GET', current)..followRedirects = false;
      req.headers['User-Agent'] =
          'ChairsideBot/1.0 (+https://readchairside.com/support)';
      final streamed = await _client.send(req).timeout(timeout);
      if (streamed.statusCode >= 300 && streamed.statusCode < 400) {
        final loc = streamed.headers['location'];
        if (loc == null || loc.isEmpty) {
          throw SafeHttpException(
            'Redirect without Location header from $current.',
          );
        }
        current = current.resolve(loc);
        continue;
      }
      final bytes = <int>[];
      await for (final chunk in streamed.stream.timeout(timeout)) {
        bytes.addAll(chunk);
        if (bytes.length > maxBodyBytes) {
          throw SafeHttpException('Response exceeded $maxBodyBytes byte cap.');
        }
      }
      var text = utf8.decode(bytes, allowMalformed: true);
      if (enforceSourceCharCap && text.length > maxSourceChars) {
        text = text.substring(0, maxSourceChars);
      }
      return SafeHttpResponse(
        statusCode: streamed.statusCode,
        finalUrl: current,
        body: text,
        headers: streamed.headers,
      );
    }
    throw SafeHttpException(
      'Exceeded max redirects ($maxRedirects) for $initialUrl.',
    );
  }

  /// Fetches raw bytes from [initialUrl] with manual redirect re-validation.
  Future<
    ({
      int statusCode,
      Uri finalUrl,
      List<int> bytes,
      Map<String, String> headers,
    })
  >
  getBytes(Uri initialUrl) async {
    var current = initialUrl;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      await validateUri(current);
      final req = http.Request('GET', current)..followRedirects = false;
      req.headers['User-Agent'] =
          'ChairsideBot/1.0 (+https://readchairside.com/support)';
      final streamed = await _client.send(req).timeout(timeout);
      if (streamed.statusCode >= 300 && streamed.statusCode < 400) {
        final loc = streamed.headers['location'];
        if (loc == null || loc.isEmpty) {
          throw SafeHttpException(
            'Redirect without Location header from $current.',
          );
        }
        current = current.resolve(loc);
        continue;
      }
      final bytes = <int>[];
      await for (final chunk in streamed.stream.timeout(timeout)) {
        bytes.addAll(chunk);
        if (bytes.length > maxBodyBytes) {
          throw SafeHttpException('Response exceeded $maxBodyBytes byte cap.');
        }
      }
      return (
        statusCode: streamed.statusCode,
        finalUrl: current,
        bytes: bytes,
        headers: streamed.headers,
      );
    }
    throw SafeHttpException(
      'Exceeded max redirects ($maxRedirects) for $initialUrl.',
    );
  }

  /// Closes the underlying HTTP client.
  void close() => _client.close();
}
