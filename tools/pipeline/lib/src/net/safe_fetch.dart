/// HTTPS fetching with address checks on every hop, redirect limits, size
/// and time limits, polite pacing and bounded retries.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'address_policy.dart';

/// Why a fetch failed. The message never contains response bodies.
final class FetchException implements Exception {
  const FetchException(this.uri, this.message, {this.statusCode});

  final Uri uri;
  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'FetchException: $message (${statusCode == null ? '' : 'HTTP $statusCode, '}$uri)';
}

/// Resolves a host name to addresses.
abstract interface class Resolver {
  Future<List<InternetAddress>> lookup(String host);
}

/// The system resolver.
final class SystemResolver implements Resolver {
  const SystemResolver();

  @override
  Future<List<InternetAddress>> lookup(String host) =>
      InternetAddress.lookup(host);
}

/// One HTTP response as the transport saw it.
final class TransportResponse {
  const TransportResponse({
    required this.statusCode,
    required this.headers,
    required this.body,
  });

  final int statusCode;

  /// Header names in lower case. Repeated headers are joined with commas.
  final Map<String, String> headers;
  final Uint8List body;
}

/// Sends one GET request without following redirects.
abstract interface class Transport {
  /// Requests [uri], connecting to [address] when it is not null, so the
  /// connection goes to the address that was checked. Must stop reading and
  /// throw a [FetchException] once the body passes [maxBytes].
  Future<TransportResponse> get(
    Uri uri, {
    required InternetAddress? address,
    required Map<String, String> headers,
    required int maxBytes,
    required Duration timeout,
  });
}

/// Limits and identity for fetches.
final class FetchPolicy {
  const FetchPolicy({
    required this.userAgent,
    this.maxBytes = 5 * 1024 * 1024,
    this.timeout = const Duration(seconds: 30),
    this.maxRedirects = 5,
    this.maxRetries = 2,
    this.maxRetryWait = const Duration(seconds: 30),
    this.minInterval = const Duration(milliseconds: 250),
    this.hostIntervals = const {},
  });

  /// Sent with every request so sites can tell who is asking.
  final String userAgent;
  final int maxBytes;
  final Duration timeout;
  final int maxRedirects;

  /// Retries after HTTP 429, 502, 503 or 504, or a network error.
  final int maxRetries;

  /// The longest wait honored from a Retry-After header.
  final Duration maxRetryWait;

  /// The default gap between two requests to the same host.
  final Duration minInterval;

  /// Longer gaps for particular hosts, for example NCBI's three requests a
  /// second.
  final Map<String, Duration> hostIntervals;

  Duration intervalFor(String host) => hostIntervals[host] ?? minInterval;
}

/// A successful response.
final class FetchResult {
  const FetchResult({
    required this.requested,
    required this.finalUri,
    required this.statusCode,
    required this.contentType,
    required this.bytes,
    this.charset,
  });

  final Uri requested;

  /// Where the content came from after redirects.
  final Uri finalUri;
  final int statusCode;

  /// The media type in lower case, without parameters, or empty.
  final String contentType;
  final Uint8List bytes;

  /// The charset parameter of the content type, if any.
  final String? charset;

  /// The body as text. UTF-8 unless the response names Latin-1.
  String get text => _decode(bytes, charset);

  /// The body parsed as a JSON object.
  Map<String, Object?> get jsonObject {
    final value = json.decode(text);
    if (value is Map<String, Object?>) return value;
    throw FetchException(finalUri, 'Expected a JSON object');
  }
}

String _decode(Uint8List bytes, String? charset) {
  final name = charset?.toLowerCase();
  if (name == 'iso-8859-1' || name == 'latin1' || name == 'latin-1') {
    return latin1.decode(bytes);
  }
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xef &&
      bytes[1] == 0xbb &&
      bytes[2] == 0xbf) {
    start = 3;
  }
  return utf8.decode(Uint8List.sublistView(bytes, start), allowMalformed: true);
}

/// Waits so that requests to one host are spaced out.
final class HostPacer {
  HostPacer({DateTime Function()? now, Future<void> Function(Duration)? sleep})
    : _now = now ?? DateTime.now,
      _sleep = sleep ?? Future<void>.delayed;

  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleep;
  final Map<String, DateTime> _next = {};

  Future<void> wait(String host, Duration interval) async {
    final now = _now();
    final next = _next[host];
    if (next != null && next.isAfter(now)) {
      _next[host] = next.add(interval);
      await _sleep(next.difference(now));
    } else {
      _next[host] = now.add(interval);
    }
  }

  Future<void> sleep(Duration duration) => _sleep(duration);
}

/// Fetches public HTTPS resources safely.
///
/// Every hop, including each redirect, must be `https` on port 443 to a host
/// name (not an address literal) whose every resolved address is public.
/// The connection then goes to the checked address, so a second DNS answer
/// cannot redirect it. Bodies over the size limit are refused.
///
/// When [resolveLocally] is false the address checks are skipped. That mode
/// exists only for development behind an HTTPS proxy that resolves names
/// itself; the workflows never use it.
final class SafeFetcher {
  SafeFetcher({
    required this.policy,
    required this._transport,
    this._resolver = const SystemResolver(),
    HostPacer? pacer,
    this.resolveLocally = true,
  }) : _pacer = pacer ?? HostPacer();

  final FetchPolicy policy;
  final Transport _transport;
  final Resolver _resolver;
  final HostPacer _pacer;
  final bool resolveLocally;

  /// Number of requests sent, including redirects and retries.
  int requestCount = 0;

  /// Fetches [uri] and returns the final 2xx response.
  Future<FetchResult> get(Uri uri, {String accept = '*/*'}) async {
    var current = uri;
    for (var hop = 0; hop <= policy.maxRedirects; hop++) {
      final addresses = await _check(current);
      final response = await _sendWithFallback(current, addresses, accept);
      final status = response.statusCode;
      if (status >= 300 && status < 400) {
        final location = response.headers['location'];
        if (location == null || location.trim().isEmpty) {
          throw FetchException(
            current,
            'Redirect without a location',
            statusCode: status,
          );
        }
        current = current.resolve(location.trim());
        continue;
      }
      if (status < 200 || status >= 300) {
        throw FetchException(current, 'Unexpected status', statusCode: status);
      }
      final type = response.headers['content-type'] ?? '';
      final charset = RegExp(
        r'charset\s*=\s*"?([A-Za-z0-9._-]+)',
        caseSensitive: false,
      ).firstMatch(type)?.group(1);
      return FetchResult(
        requested: uri,
        finalUri: current,
        statusCode: status,
        contentType: type.split(';').first.trim().toLowerCase(),
        bytes: response.body,
        charset: charset,
      );
    }
    throw FetchException(uri, 'Too many redirects');
  }

  /// Checks one hop and returns checked public addresses to try: first the
  /// primary resolved address, plus at most one checked alternate address
  /// family (e.g. IPv4 if IPv6 came first). Every returned address must still
  /// be public.
  Future<List<InternetAddress?>> _check(Uri uri) async {
    if (uri.scheme != 'https') {
      throw FetchException(uri, 'Only https is allowed');
    }
    if (uri.userInfo.isNotEmpty) {
      throw FetchException(uri, 'Credentials in URLs are not allowed');
    }
    if (uri.host.isEmpty) throw FetchException(uri, 'Missing host');
    if (uri.hasPort && uri.port != 443) {
      throw FetchException(uri, 'Only port 443 is allowed');
    }
    if (InternetAddress.tryParse(uri.host) != null ||
        uri.host.startsWith('[')) {
      throw FetchException(uri, 'Address literals are not allowed');
    }
    final host = uri.host.toLowerCase();
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local') ||
        host.endsWith('.internal') ||
        !host.contains('.')) {
      throw FetchException(uri, 'Local host names are not allowed');
    }
    if (!resolveLocally) return const [null];
    final List<InternetAddress> addresses;
    try {
      addresses = await _resolver.lookup(host);
    } on SocketException {
      throw FetchException(uri, 'Host name did not resolve');
    }
    if (addresses.isEmpty) {
      throw FetchException(uri, 'Host name did not resolve');
    }
    for (final address in addresses) {
      if (!isPublicAddress(address)) {
        throw FetchException(uri, 'Host resolves to a non-public address');
      }
    }
    final primary = addresses.first;
    InternetAddress? alternate;
    for (final address in addresses.skip(1)) {
      if (address.type != primary.type) {
        alternate = address;
        break;
      }
    }
    return [primary, ?alternate];
  }

  Future<TransportResponse> _sendWithFallback(
    Uri uri,
    List<InternetAddress?> addresses,
    String accept,
  ) async {
    final hasFallback = addresses.length > 1;
    try {
      final response = await _sendWithRetries(
        uri,
        addresses.first,
        accept,
        retryNetworkErrors: !hasFallback,
      );
      if (hasFallback && const {401, 403}.contains(response.statusCode)) {
        return await _sendWithRetries(uri, addresses[1], accept);
      }
      return response;
    } on FetchException catch (error) {
      if (hasFallback &&
          error.statusCode == null &&
          error.message.startsWith('Network error:')) {
        return _sendWithRetries(uri, addresses[1], accept);
      }
      rethrow;
    }
  }

  Future<TransportResponse> _sendWithRetries(
    Uri uri,
    InternetAddress? address,
    String accept, {
    bool retryNetworkErrors = true,
  }) async {
    for (var attempt = 0; ; attempt++) {
      await _pacer.wait(uri.host, policy.intervalFor(uri.host));
      requestCount++;
      TransportResponse? response;
      Object? failure;
      try {
        response = await _transport.get(
          uri,
          address: address,
          headers: {
            'user-agent': policy.userAgent,
            'accept': accept,
            'accept-encoding': 'gzip',
          },
          maxBytes: policy.maxBytes,
          timeout: policy.timeout,
        );
      } on FetchException {
        rethrow;
      } on SocketException catch (error) {
        failure = error;
      } on TimeoutException catch (error) {
        failure = error;
      } on HttpException catch (error) {
        failure = error;
      } on TlsException catch (error) {
        throw FetchException(uri, 'TLS failed: ${error.message}');
      }
      final retryable =
          (failure != null && retryNetworkErrors) ||
          const {429, 502, 503, 504}.contains(response?.statusCode);
      if (!retryable || attempt >= policy.maxRetries) {
        if (response != null) return response;
        throw FetchException(uri, 'Network error: ${failure.runtimeType}');
      }
      await _pacer.sleep(_retryWait(response, attempt));
    }
  }

  Duration _retryWait(TransportResponse? response, int attempt) {
    final header = response?.headers['retry-after'];
    final seconds = header == null ? null : int.tryParse(header.trim());
    final base = seconds != null
        ? Duration(seconds: seconds)
        : Duration(seconds: 2 << attempt);
    return base > policy.maxRetryWait ? policy.maxRetryWait : base;
  }
}
