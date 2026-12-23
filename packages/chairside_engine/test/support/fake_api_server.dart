import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One request as it arrived over a real socket.
final class ReceivedRequest {
  /// Records a request.
  ReceivedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
  });

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final Uint8List body;

  /// `METHOD /path?query`.
  String get line => '$method $uri';

  String get text => utf8.decode(body);

  Object? get json => jsonDecode(text);

  /// The parts of a multipart body.
  List<ReceivedPart> get parts {
    final boundary = RegExp('boundary=(?:"([^"]+)"|([^;]+))')
        .firstMatch(headers['content-type']!)!;
    final marker = '--${boundary.group(1) ?? boundary.group(2)}';
    final sections = latin1.decode(body).split(marker);
    if (sections.first.isNotEmpty || !sections.last.startsWith('--')) {
      throw const FormatException('The multipart body is broken.');
    }
    return [
      for (final section in sections.sublist(1, sections.length - 1))
        ReceivedPart._parse(section),
    ];
  }
}

/// One part of a multipart body.
final class ReceivedPart {
  ReceivedPart._({
    required this.name,
    required this.filename,
    required this.contentType,
    required this.text,
  });

  factory ReceivedPart._parse(String section) {
    final split = section.indexOf('\r\n\r\n');
    final headers = <String, String>{
      for (final line in section.substring(0, split).trim().split('\r\n'))
        line.substring(0, line.indexOf(':')).toLowerCase(): line
            .substring(line.indexOf(':') + 1)
            .trim(),
    };
    final disposition = headers['content-disposition']!;
    return ReceivedPart._(
      name: RegExp(' name="([^"]*)"').firstMatch(disposition)!.group(1)!,
      filename: RegExp(' filename="([^"]*)"').firstMatch(disposition)?.group(1),
      contentType: headers['content-type'],
      text: utf8.decode(
        latin1.encode(section.substring(split + 4, section.length - 2)),
      ),
    );
  }

  final String name;
  final String? filename;
  final String? contentType;
  final String text;
}

/// What the fake server sends back.
typedef FakeReply = ({int status, Object? json, Map<String, String> headers});

/// Builds a reply.
FakeReply reply(int status, Object? json, {Map<String, String>? headers}) =>
    (status: status, json: json, headers: headers ?? const {});

/// A server on this machine that answers as a test tells it to.
///
/// Requests go through a real socket, so tests see the exact bytes that a
/// client sends.
final class FakeApiServer {
  FakeApiServer._(this._server, this._answer)
    : base = Uri.parse('http://127.0.0.1:${_server.port}') {
    _server.listen(_handle);
  }

  /// Starts a server that answers every request with [answer].
  static Future<FakeApiServer> start(
    FutureOr<FakeReply> Function(ReceivedRequest request) answer,
  ) async => FakeApiServer._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    answer,
  );

  final HttpServer _server;
  final FutureOr<FakeReply> Function(ReceivedRequest request) _answer;

  /// Every request so far, in order.
  final List<ReceivedRequest> requests = [];

  /// The address of the server.
  final Uri base;

  /// The first line of every request.
  List<String> get lines => [for (final request in requests) request.line];

  /// Stops the server.
  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final headers = <String, String>{};
    request.headers.forEach((name, values) {
      headers[name] = values.join(', ');
    });
    final body = BytesBuilder();
    await request.forEach(body.add);
    final received = ReceivedRequest(
      method: request.method,
      uri: request.uri,
      headers: headers,
      body: body.takeBytes(),
    );
    requests.add(received);
    final (:status, :json, headers: replyHeaders) = await _answer(received);
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    replyHeaders.forEach(request.response.headers.set);
    request.response.write(json is String ? json : jsonEncode(json));
    await request.response.close();
  }
}
