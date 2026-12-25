import 'dart:async';
import 'dart:convert';

import 'package:chairside_engine/chairside_engine.dart';

/// Pages that a test wrote itself, in place of the internet.
final class FakePages implements PageFetcher {
  /// Creates pages. [answer] gets every address that is asked for.
  FakePages(this._answer);

  final FutureOr<FetchedPage> Function(Uri url) _answer;

  /// Every address that was asked for, in order.
  final List<Uri> asked = [];

  /// The spacing that came with each request.
  final List<Duration> spacings = [];

  /// Whether [close] has been called.
  bool isClosed = false;

  @override
  void close() => isClosed = true;

  @override
  Future<FetchedPage> fetch(
    Uri url, {
    Duration spacing = defaultSpacing,
  }) async {
    asked.add(url);
    spacings.add(spacing);
    final page = await _answer(url);
    return FetchedPage(
      url: page.url.host.isEmpty ? url : page.url,
      statusCode: page.statusCode,
      headers: page.headers,
      bytes: page.bytes,
    );
  }
}

/// A page with [body]. It stays at the address that was asked for unless [at]
/// says otherwise.
FetchedPage fakePage(
  Object body, {
  int status = 200,
  String type = 'text/html; charset=utf-8',
  String? at,
}) => FetchedPage(
  url: Uri.parse(at ?? ''),
  statusCode: status,
  headers: {'content-type': type},
  bytes: utf8.encode(body is String ? body : jsonEncode(body)),
);
