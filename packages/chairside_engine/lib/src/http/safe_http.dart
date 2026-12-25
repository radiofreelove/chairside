import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../logging/public_exception.dart';
import 'api_client.dart';
import 'public_address.dart';

/// How the pipeline names itself to the sources it reads.
const pipelineUserAgent =
    'chairside-pipeline/3.0 '
    '(+https://readchairside.com; editorial@readchairside.com)';

/// How far apart two requests to one host are when nothing else is said.
const defaultSpacing = Duration(milliseconds: 250);

/// Finds the addresses of a host.
typedef AddressLookup = Future<List<InternetAddress>> Function(String host);

/// Opens a secure connection to [address] for the host named [host].
typedef SecureConnector = Future<ConnectionTask<Socket>> Function(
  InternetAddress address,
  String host,
);

/// A page from a public source.
@immutable
final class FetchedPage {
  /// Creates a page.
  const FetchedPage({
    required this.url,
    required this.statusCode,
    required this.headers,
    required this.bytes,
  });

  /// Where the page was found, after any redirects.
  final Uri url;

  /// The HTTP status.
  final int statusCode;

  /// The headers by lowercase name.
  final Map<String, String> headers;

  /// The body, unpacked.
  final Uint8List bytes;

  /// Whether the status is in the 200s.
  bool get isFine => statusCode >= 200 && statusCode < 300;

  /// The body as text, in the character set that the server named.
  String get text => _isLatin1.hasMatch(headers['content-type'] ?? '')
      ? latin1.decode(bytes)
      : utf8.decode(bytes, allowMalformed: true);

  /// The body as JSON, or null when it is not JSON.
  Object? get json {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  static final _isLatin1 = RegExp(
    'charset="?(?:iso-8859-1|latin-?1|windows-1252)',
    caseSensitive: false,
  );
}

/// A page could not be read, or its address is not allowed.
final class PageFetchException implements PublicException {
  /// Creates an exception with a [message] that is safe to print.
  const PageFetchException(this.message);

  /// What happened. It names the host and never the whole address.
  final String message;

  @override
  String toString() => message;
}

/// Reads pages from public sources.
abstract interface class PageFetcher {
  /// Reads the page at [url], at least [spacing] after the last one from the
  /// same host.
  ///
  /// Any status is returned. Throws a [PageFetchException] when there is no
  /// usable answer.
  Future<FetchedPage> fetch(Uri url, {Duration spacing = defaultSpacing});

  /// Closes any open connections held by this fetcher.
  void close();
}

/// Reads public pages without ever reaching a private network.
///
/// Links in feeds are written by other people. A link, a redirect, or a DNS
/// answer could point at this machine or at a cloud metadata service. So every
/// address is looked up here, every answer must be public, and the connection
/// goes to exactly the address that was checked.
final class SafeHttpClient implements PageFetcher {
  /// Creates a client. Tests pass their own [lookup], [connect], [wait], and
  /// [elapsed].
  SafeHttpClient({
    AddressLookup? lookup,
    SecureConnector? connect,
    Wait? wait,
    Duration Function()? elapsed,
    this.timeout = const Duration(seconds: 30),
    this.maxBytes = 5 * 1024 * 1024,
  }) : _lookup = lookup ?? InternetAddress.lookup,
       _connect = connect ?? connectSecurely,
       _wait = wait ?? Future<void>.delayed,
       _elapsed = elapsed ?? _runningClock();

  static const _maxRedirects = 5;
  static const _maxRetries = 2;
  static const _maxRequestedWait = Duration(seconds: 30);
  static const _idleTimeout = Duration(seconds: 15);

  final AddressLookup _lookup;
  final SecureConnector _connect;
  final Wait _wait;
  final Duration Function() _elapsed;
  final Map<String, Duration> _nextTurn = {};
  final Map<String, InternetAddress> _hostAddress = {};
  final Set<String> _ipv4Hosts = {};
  HttpClient? _client;
  HttpClient? _ipv4Client;

  /// How long one request may take, with its whole answer.
  final Duration timeout;

  /// The largest page that is read, after unpacking.
  final int maxBytes;

  static Duration Function() _runningClock() {
    final clock = Stopwatch()..start();
    return () => clock.elapsed;
  }

  HttpClient get _pool => _client ??= _newClient(_connectAny);

  HttpClient get _ipv4Pool => _ipv4Client ??= _newClient(_connectIPv4);

  HttpClient _newClient(
    Future<ConnectionTask<Socket>> Function(
      Uri url,
      String? proxyHost,
      int? proxyPort,
    )
    connectionFactory,
  ) => HttpClient()
    ..userAgent = pipelineUserAgent
    ..findProxy = ((_) => 'DIRECT')
    ..idleTimeout = _idleTimeout
    ..connectionFactory = connectionFactory;

  @override
  void close() {
    _client?.close(force: true);
    _client = null;
    _ipv4Client?.close(force: true);
    _ipv4Client = null;
  }

  @override
  Future<FetchedPage> fetch(
    Uri url, {
    Duration spacing = defaultSpacing,
  }) async {
    var target = url;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final page = await _fetchPatiently(target, spacing);
      final location = page.headers['location'];
      if (!_isRedirect(page.statusCode) || location == null) return page;
      final next = Uri.tryParse(location);
      if (next == null) {
        throw PageFetchException('${target.host} sent a broken redirect.');
      }
      target = target.resolveUri(next);
    }
    throw PageFetchException(
      '${url.host} redirected more than $_maxRedirects times.',
    );
  }

  /// Asks again after a short pause when the server says it is busy.
  Future<FetchedPage> _fetchPatiently(Uri url, Duration spacing) async {
    for (var retry = 0; ; retry++) {
      final page = await _fetchFromAnyAddress(url, spacing);
      if (!_isBusy(page.statusCode) || retry == _maxRetries) return page;
      final pause =
          _requestedPause(page.headers['retry-after']) ??
          Duration(seconds: 1 << retry);
      if (pause > _maxRequestedWait) return page;
      await _wait(pause);
    }
  }

  Future<FetchedPage> _fetchFromAnyAddress(Uri url, Duration spacing) async {
    final problem = _problemWith(url);
    if (problem != null) {
      throw PageFetchException('A link was refused because $problem.');
    }
    await _takeTurn(url.host, spacing);
    if (_ipv4Hosts.contains(url.host)) {
      return _send(_ipv4Pool, url);
    }
    final page = await _send(_pool, url);
    final isRefusedOverIPv6 =
        _hostAddress[url.host]?.type == InternetAddressType.IPv6 &&
        (page.statusCode == 401 || page.statusCode == 403);
    if (!isRefusedOverIPv6 || !_isFda(url.host)) return page;
    // The FDA's bot filter turns away some IPv6 networks that it accepts over
    // IPv4.
    return _fetchOverIPv4(url, spacing, fallback: page);
  }

  Future<FetchedPage> _fetchOverIPv4(
    Uri url,
    Duration spacing, {
    required FetchedPage fallback,
  }) async {
    await _takeTurn(url.host, spacing);
    final addresses = await _checkedAddresses(url);
    final hasIPv4 = addresses.any(
      (address) => address.type == InternetAddressType.IPv4,
    );
    if (!hasIPv4) return fallback;
    _ipv4Hosts.add(url.host);
    return _send(_ipv4Pool, url);
  }

  Future<ConnectionTask<Socket>> _connectAny(Uri url, String? _, int? _) async {
    final addresses = await _checkedAddresses(url);
    return _connectFirst(
      addresses,
      url.host,
      onConnected: (address) => _hostAddress[url.host] = address,
    );
  }

  Future<ConnectionTask<Socket>> _connectIPv4(
    Uri url,
    String? _,
    int? _,
  ) async {
    final addresses = await _checkedAddresses(url);
    final older = [
      for (final other in addresses)
        if (other.type == InternetAddressType.IPv4) other,
    ];
    return _connectFirst(
      older,
      url.host,
      onConnected: (address) => _hostAddress[url.host] = address,
    );
  }

  Future<ConnectionTask<Socket>> _connectFirst(
    List<InternetAddress> addresses,
    String host, {
    void Function(InternetAddress address)? onConnected,
  }) async {
    SocketException? lastError;
    for (final address in addresses) {
      try {
        final task = await _connect(address, host);
        return await task.socket
            .timeout(
              timeout,
              onTimeout: () {
                task.cancel();
                throw TimeoutException(
                  '$host did not answer in time.',
                  timeout,
                );
              },
            )
            .then((socket) {
              onConnected?.call(address);
              return ConnectionTask.fromSocket(Future.value(socket), () {});
            });
      } on SocketException catch (error) {
        // The next address may still work.
        lastError = error;
        continue;
      }
    }
    throw lastError ?? SocketException('The connection to $host failed.');
  }

  /// The addresses of the host in [url], once all of them are known to be
  /// public.
  Future<List<InternetAddress>> _checkedAddresses(Uri url) async {
    final problem = _problemWith(url);
    if (problem != null) {
      throw PageFetchException('A link was refused because $problem.');
    }
    final List<InternetAddress> addresses;
    try {
      addresses = await _lookup(url.host).timeout(timeout);
    } on SocketException {
      throw PageFetchException('${url.host} has no address.');
    } on TimeoutException {
      throw PageFetchException('The address of ${url.host} was not found.');
    }
    if (addresses.isEmpty) {
      throw PageFetchException('${url.host} has no address.');
    }
    if (!addresses.every(isPublicAddress)) {
      throw PageFetchException(
        '${url.host} has an address that is not public.',
      );
    }
    return addresses;
  }

  Future<FetchedPage> _send(HttpClient client, Uri url) async {
    try {
      return await _read(client, url).timeout(timeout);
    } on TimeoutException {
      throw PageFetchException('${url.host} did not answer in time.');
    } on IOException {
      throw PageFetchException('The connection to ${url.host} failed.');
    } on FormatException {
      throw PageFetchException('${url.host} sent a damaged page.');
    }
  }

  Future<FetchedPage> _read(HttpClient client, Uri url) async {
    final request = await client.getUrl(url);
    request.followRedirects = false;
    final response = await request.close();
    final body = BytesBuilder(copy: false);
    await for (final chunk in response) {
      body.add(chunk);
      if (body.length > maxBytes) {
        throw PageFetchException('${url.host} sent more than $maxBytes bytes.');
      }
    }
    final headers = <String, String>{};
    response.headers.forEach((name, values) {
      headers[name.toLowerCase()] = values.join(', ');
    });
    return FetchedPage(
      url: url,
      statusCode: response.statusCode,
      headers: headers,
      bytes: body.takeBytes(),
    );
  }

  /// Waits until [host] may be asked again.
  Future<void> _takeTurn(String host, Duration spacing) async {
    final now = _elapsed();
    final next = _nextTurn[host] ?? now;
    final turn = next > now ? next : now;
    _nextTurn[host] = turn + spacing;
    if (turn > now) await _wait(turn - now);
  }

  /// Why [url] may not be opened, or null when it may.
  static String? _problemWith(Uri url) {
    if (!url.isScheme('https')) return 'it is not https';
    if (url.userInfo.isNotEmpty) return 'it holds a user name';
    if (url.port != 443) return 'it names another port';
    final isPublicName =
        _publicName.hasMatch(url.host) && !_privateName.hasMatch(url.host);
    return isPublicName ? null : 'its host is not a public name';
  }

  /// Labels with a dot between them, ending in one that is not a number.
  static final _publicName = RegExp(
    r'^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+(?!0x)[a-z][a-z0-9-]*[a-z0-9]$',
    caseSensitive: false,
  );
  static final _privateName = RegExp(
    r'\.(?:localhost|local|internal|home\.arpa)$',
    caseSensitive: false,
  );

  static bool _isFda(String host) =>
      host == 'fda.gov' || host.endsWith('.fda.gov');

  static bool _isRedirect(int status) =>
      const {301, 302, 303, 307, 308}.contains(status);

  static bool _isBusy(int status) =>
      const {429, 502, 503, 504}.contains(status);

  static Duration? _requestedPause(String? header) {
    final seconds = int.tryParse(header?.trim() ?? '');
    return seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
  }
}

/// Opens a secure connection to [address] and checks that the certificate is
/// for [host].
///
/// The address and the name are passed apart on purpose. The name must not be
/// looked up a second time, because the second answer could differ.
Future<ConnectionTask<Socket>> connectSecurely(
  InternetAddress address,
  String host, {
  int port = 443,
  SecurityContext? context,
}) async {
  final task = await Socket.startConnect(address, port);
  final secured = task.socket.then(
    (socket) => SecureSocket.secure(socket, host: host, context: context),
  );
  return ConnectionTask.fromSocket(secured, task.cancel);
}
