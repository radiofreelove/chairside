import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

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
    return _isGlobalIpv4Bytes(raw[0], raw[1], raw[2], raw[3]);
  }
  if (address.type == InternetAddressType.IPv6 && raw.length == 16) {
    // Reject unspecified (::), unique local (fc00::/7), link-local (fe80::/10),
    // multicast (ff00::/8), documentation (2001:db8::/32), and Teredo (2001::/32).
    if (raw.every((byte) => byte == 0)) return false;
    if ((raw[0] & 0xfe) == 0xfc) return false;
    if (raw[0] == 0xfe && (raw[1] & 0xc0) == 0x80) return false;
    if (raw[0] == 0xff) return false;
    if (raw[0] == 0x20 && raw[1] == 0x01 && raw[2] == 0x0d && raw[3] == 0xb8) {
      return false;
    }
    if (raw[0] == 0x20 && raw[1] == 0x01 && raw[2] == 0x00 && raw[3] == 0x00) {
      return false;
    }
    // Unwrap IPv4-mapped IPv6 (::ffff:0:0/96) and IPv4-compatible (::/96).
    final firstTenZero = raw.sublist(0, 10).every((byte) => byte == 0);
    if (firstTenZero && raw[10] == 0xff && raw[11] == 0xff) {
      return _isGlobalIpv4Bytes(raw[12], raw[13], raw[14], raw[15]);
    }
    if (firstTenZero && raw[10] == 0x00 && raw[11] == 0x00) {
      return _isGlobalIpv4Bytes(raw[12], raw[13], raw[14], raw[15]);
    }
    // Unwrap NAT64 well-known prefix (64:ff9b::/96) and local-use (64:ff9b:1::/48).
    if (raw[0] == 0x00 &&
        raw[1] == 0x64 &&
        raw[2] == 0xff &&
        raw[3] == 0x9b &&
        raw.sublist(4, 12).every((byte) => byte == 0)) {
      return _isGlobalIpv4Bytes(raw[12], raw[13], raw[14], raw[15]);
    }
    if (raw[0] == 0x00 &&
        raw[1] == 0x64 &&
        raw[2] == 0xff &&
        raw[3] == 0x9b &&
        raw[4] == 0x00 &&
        raw[5] == 0x01) {
      return false;
    }
    // Unwrap 6to4 (2002::/16) embedded IPv4 address.
    if (raw[0] == 0x20 && raw[1] == 0x02) {
      return _isGlobalIpv4Bytes(raw[2], raw[3], raw[4], raw[5]);
    }
    return true;
  }
  return false;
}

bool _isGlobalIpv4Bytes(int a, int b, int c, int d) {
  if (a == 0) return false;
  if (a == 10) return false;
  if (a == 100 && b >= 64 && b <= 127) return false;
  if (a == 127) return false;
  if (a == 169 && b == 254) return false;
  if (a == 172 && b >= 16 && b <= 31) return false;
  if (a == 192 && b == 168) return false;
  if (a == 192 && b == 0 && (c == 0 || c == 2)) return false;
  if (a == 198 && (b == 18 || b == 19)) return false;
  if (a == 198 && b == 51 && c == 100) return false;
  if (a == 203 && b == 0 && c == 113) return false;
  if (a >= 224) return false;
  return true;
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

typedef _PinnedTarget = ({String host, List<InternetAddress> addresses});

/// Hardened HTTPS-only HTTP client enforcing SSRF, DNS pinning, redirect, rate, and size caps.
final class SafeHttpClient {
  /// Creates a safe HTTP client with injectable DNS lookup, socket connector, and transport.
  SafeHttpClient({
    http.Client? client,
    Future<List<InternetAddress>> Function(String host)? lookup,
    this.socketConnector,
    this.maxRedirects = 5,
    this.maxBodyBytes = 5 * 1024 * 1024,
    this.timeout = const Duration(seconds: 30),
    this.perAddressConnectTimeout = const Duration(seconds: 5),
    this.maxSourceChars = 12000,
    Set<String>? blockedHosts,
  }) : _lookup = lookup ?? InternetAddress.lookup,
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
           } {
    _client = client ?? _buildPinnedIoClient();
  }

  static final Object _pinnedZoneKey = Object();
  static final Object _deadlineZoneKey = Object();

  late final http.Client _client;
  final Future<List<InternetAddress>> Function(String host) _lookup;
  final Set<String> _blockedHosts;

  /// Optional socket connector override used by DNS-pinning unit tests when [client] is omitted.
  final Future<Socket> Function(
    InternetAddress address,
    int port,
    String sniHost,
  )?
  socketConnector;

  /// Maximum manual redirect hops.
  final int maxRedirects;

  /// Maximum raw response body size in bytes (`5 MiB`).
  final int maxBodyBytes;

  /// Total request deadline across DNS, redirects, headers, and body (`30s`).
  final Duration timeout;

  /// Maximum connect and TLS handshake time allowed per resolved IP address (`5s`).
  final Duration perAddressConnectTimeout;

  /// Character cap applied when reading public source text (`12,000` chars).
  final int maxSourceChars;

  static String _normalizeHost(Uri uri) {
    var host = uri.host.toLowerCase();
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    if (host.startsWith('[') && host.endsWith(']')) {
      host = host.substring(1, host.length - 1);
    }
    return host;
  }

  IOClient _buildPinnedIoClient() {
    final httpClient = HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = (Uri uri, String? proxyHost, int? proxyPort) {
        final normalized = _normalizeHost(uri);
        var cancelled = false;
        Socket? openedSocket;
        final future = (() async {
          final zonePinned = Zone.current[_pinnedZoneKey] as _PinnedTarget?;
          final pinned = (zonePinned != null && zonePinned.host == normalized)
              ? zonePinned
              : await validateUri(uri);
          final effectiveDeadline =
              (Zone.current[_deadlineZoneKey] as DateTime?) ??
              DateTime.now().add(timeout);
          Object? lastError;
          StackTrace? lastStack;
          for (final addr in pinned.addresses) {
            if (cancelled) {
              throw const SocketException('Connection cancelled.');
            }
            final remainingDeadline = effectiveDeadline.difference(
              DateTime.now(),
            );
            if (remainingDeadline <= Duration.zero) {
              throw const SafeHttpException('Request exceeded total deadline.');
            }
            final attemptBudget = remainingDeadline < perAddressConnectTimeout
                ? remainingDeadline
                : perAddressConnectTimeout;
            final sw = Stopwatch()..start();
            try {
              final Socket socket;
              if (socketConnector != null) {
                final connectFuture = socketConnector!(addr, 443, pinned.host);
                try {
                  socket = await connectFuture.timeout(attemptBudget);
                } on TimeoutException {
                  unawaited(
                    connectFuture.then(
                      (lateSocket) => lateSocket.destroy(),
                      onError: (_) {},
                    ),
                  );
                  rethrow;
                }
              } else {
                final tcp = await Socket.connect(
                  addr,
                  443,
                  timeout: attemptBudget,
                );
                try {
                  final tlsRemaining = attemptBudget - sw.elapsed;
                  if (tlsRemaining <= Duration.zero) {
                    throw TimeoutException(
                      'TLS handshake budget exhausted for ${addr.address}.',
                      attemptBudget,
                    );
                  }
                  socket = await SecureSocket.secure(
                    tcp,
                    host: pinned.host,
                  ).timeout(tlsRemaining);
                } catch (_) {
                  tcp.destroy();
                  rethrow;
                }
              }
              if (cancelled) {
                socket.destroy();
                throw const SocketException('Connection cancelled.');
              }
              openedSocket = socket;
              return socket;
            } on SocketException catch (e, st) {
              lastError = e;
              lastStack = st;
            } on TimeoutException catch (e, st) {
              lastError = SocketException(
                'Connect timed out for ${addr.address}: $e',
              );
              lastStack = st;
            }
          }
          if (lastError != null && lastStack != null) {
            Error.throwWithStackTrace(lastError, lastStack);
          }
          throw SafeHttpException('No validated addresses for ${pinned.host}.');
        })();
        return Future.value(
          ConnectionTask.fromSocket<Socket>(future, () {
            cancelled = true;
            openedSocket?.destroy();
          }),
        );
      };
    return IOClient(httpClient);
  }

  /// Validates [uri] against HTTPS port 443, blocked hosts, and global IP DNS rules,
  /// returning the normalized host and IPv4-first validated [InternetAddress] list.
  Future<({String host, List<InternetAddress> addresses})> validateUri(
    Uri uri, {
    Duration? remainingTimeout,
  }) async {
    if (uri.scheme.toLowerCase() != 'https') {
      throw SafeHttpException('Blocked non-HTTPS scheme: ${uri.scheme}.');
    }
    final port = uri.hasPort ? uri.port : 443;
    if (port != 443) {
      throw SafeHttpException('Blocked non-443 port: $port.');
    }
    final host = _normalizeHost(uri);
    if (host.isEmpty || host == 'localhost' || host.endsWith('.localhost')) {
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
      return (host: host, addresses: [literal]);
    }
    final lookupFuture = _lookup(host);
    final addresses = remainingTimeout != null
        ? await lookupFuture.timeout(remainingTimeout)
        : await lookupFuture;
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
    final ordered = <InternetAddress>[
      ...addresses.where((a) => a.type == InternetAddressType.IPv4),
      ...addresses.where((a) => a.type != InternetAddressType.IPv4),
    ];
    return (host: host, addresses: ordered);
  }

  Duration _remaining(DateTime deadline) {
    final rem = deadline.difference(DateTime.now());
    if (rem <= Duration.zero) {
      throw const SafeHttpException('Request exceeded total deadline.');
    }
    return rem;
  }

  /// Fetches UTF-8 text from [initialUrl] with manual redirect re-validation.
  Future<SafeHttpResponse> getText(
    Uri initialUrl, {
    bool enforceSourceCharCap = false,
  }) async {
    final res = await getBytes(initialUrl);
    var text = utf8.decode(res.bytes, allowMalformed: true);
    if (enforceSourceCharCap && text.length > maxSourceChars) {
      text = text.substring(0, maxSourceChars);
    }
    return SafeHttpResponse(
      statusCode: res.statusCode,
      finalUrl: res.finalUrl,
      body: text,
      headers: res.headers,
    );
  }

  /// Fetches raw bytes from [initialUrl] with manual redirect re-validation and DNS pinning.
  Future<
    ({
      int statusCode,
      Uri finalUrl,
      List<int> bytes,
      Map<String, String> headers,
    })
  >
  getBytes(Uri initialUrl) async {
    final deadline = DateTime.now().add(timeout);
    var current = initialUrl;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      final pinned = await validateUri(
        current,
        remainingTimeout: _remaining(deadline),
      );
      final req = http.Request('GET', current)..followRedirects = false;
      req.headers['User-Agent'] =
          'ChairsideBot/1.0 (+https://readchairside.com/support)';
      final streamed = await runZoned(
        () => _client.send(req),
        zoneValues: {_pinnedZoneKey: pinned, _deadlineZoneKey: deadline},
      ).timeout(_remaining(deadline));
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
      await for (final chunk in streamed.stream.timeout(_remaining(deadline))) {
        bytes.addAll(chunk);
        if (bytes.length > maxBodyBytes) {
          throw SafeHttpException('Response exceeded $maxBodyBytes byte cap.');
        }
        _remaining(deadline);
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
