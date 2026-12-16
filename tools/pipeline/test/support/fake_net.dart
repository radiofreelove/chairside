import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';

/// A response the fake transport returns.
final class FakeResponse {
  FakeResponse(
    this.statusCode, {
    String body = '',
    Map<String, String> headers = const {},
  }) : body = Uint8List.fromList(utf8.encode(body)),
       headers = {'content-type': 'text/plain', ...headers};

  FakeResponse.json(Object value, {int statusCode = 200})
    : this(
        statusCode,
        body: json.encode(value),
        headers: const {'content-type': 'application/json'},
      );

  FakeResponse.html(String html)
    : this(
        200,
        body: html,
        headers: const {'content-type': 'text/html; charset=utf-8'},
      );

  FakeResponse.xml(String xml)
    : this(200, body: xml, headers: const {'content-type': 'application/xml'});

  final int statusCode;
  final Uint8List body;
  final Map<String, String> headers;
}

/// One request the fake transport saw.
final class SeenRequest {
  const SeenRequest(this.uri, this.address, this.headers);

  final Uri uri;
  final InternetAddress? address;
  final Map<String, String> headers;
}

/// Answers requests from a table keyed by URL without its query, or by the
/// full URL when that key exists. Each key may hold a queue of responses.
final class FakeTransport implements Transport {
  final Map<String, List<FakeResponse>> routes = {};
  final Set<InternetAddress> unreachable = {};
  final List<SeenRequest> seen = [];

  void on(String url, FakeResponse response) =>
      routes.putIfAbsent(url, () => []).add(response);

  @override
  Future<TransportResponse> get(
    Uri uri, {
    required InternetAddress? address,
    required Map<String, String> headers,
    required int maxBytes,
    required Duration timeout,
  }) async {
    seen.add(SeenRequest(uri, address, headers));
    if (address != null && unreachable.contains(address)) {
      throw const SocketException('unreachable');
    }
    final full = uri.toString();
    final bare = uri
        .replace(query: '')
        .toString()
        .replaceFirst(RegExp(r'\?$'), '');
    final queue = routes[full] ?? routes[bare];
    if (queue == null || queue.isEmpty) {
      return TransportResponse(
        statusCode: 404,
        headers: const {'content-type': 'text/plain'},
        body: Uint8List(0),
      );
    }
    final response = queue.length > 1 ? queue.removeAt(0) : queue.first;
    if (response.body.length > maxBytes) {
      throw FetchException(uri, 'Response is larger than $maxBytes bytes');
    }
    return TransportResponse(
      statusCode: response.statusCode,
      headers: response.headers,
      body: response.body,
    );
  }
}

/// Resolves every host to a public documentation-free address unless told
/// otherwise.
final class FakeResolver implements Resolver {
  final Map<String, List<InternetAddress>> answers = {};
  final List<String> lookups = [];

  @override
  Future<List<InternetAddress>> lookup(String host) async {
    lookups.add(host);
    final answer = answers[host];
    if (answer != null) return answer;
    return [
      InternetAddress.fromRawAddress(Uint8List.fromList([93, 184, 216, 34])),
    ];
  }
}

/// A pacer that never really sleeps. It records each wait and moves its own
/// clock forward by it, as real time would.
HostPacer instantPacer(List<Duration> sleeps) {
  var clock = DateTime.utc(2026, 12, 15, 8, 17);
  return HostPacer(
    now: () => clock,
    sleep: (duration) async {
      sleeps.add(duration);
      clock = clock.add(duration);
    },
  );
}

/// A fetcher wired to fakes.
SafeFetcher fakeFetcher(
  FakeTransport transport, {
  FakeResolver? resolver,
  List<Duration>? sleeps,
  FetchPolicy policy = const FetchPolicy(userAgent: 'chairside-test/1.0'),
}) => SafeFetcher(
  policy: policy,
  transport: transport,
  resolver: resolver ?? FakeResolver(),
  pacer: instantPacer(sleeps ?? []),
);

/// The date the tests treat as today.
final testToday = CalendarDate.tryParse('2026-12-15')!;

/// A source for tests; override what matters.
SourceConfig testSource({
  String id = 'test_source',
  AdapterKind adapter = AdapterKind.feed,
  String url = 'https://www.example.gov/feed.xml',
  LicenseTier tier = LicenseTier.publicDomain,
  SourceAuthority authority = SourceAuthority.usFda,
  SourceLane lane = SourceLane.regulators,
  bool fetchItemPages = false,
  bool requireOncologyTerms = false,
  int maxItems = 25,
  Map<String, Object?> query = const {},
}) => SourceConfig(
  id: id,
  name: 'Test source',
  lane: lane,
  authority: authority,
  licenseTier: tier,
  adapter: adapter,
  url: Uri.parse(url),
  termsUrl: Uri.parse('https://www.example.gov/terms'),
  termsSummary: 'Public domain.',
  termsCheckedOn: testToday,
  enabled: true,
  maxItems: maxItems,
  fetchItemPages: fetchItemPages,
  requireOncologyTerms: requireOncologyTerms,
  query: query,
);

/// Reads a fixture from test/fixtures.
String fixture(String name) => File('test/fixtures/$name').readAsStringSync();
