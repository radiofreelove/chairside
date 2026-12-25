import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;

import '../http/api_client.dart';
import '../logging/public_text.dart';
import '../pipeline/worker_queue.dart';
import 'header_rules.dart';
import 'static_files.dart';

/// Where the website is served.
const liveSiteHosts = ['readchairside.com', 'preview.readchairside.com'];

const _probesAtOnce = 8;

/// Compares the live website with the files in [content].
///
/// Every page must arrive byte for byte as it was built, with every security
/// header, with no script, and with no cookie. That also catches a script that
/// a Cloudflare feature adds to a page on its way to the reader.
///
/// New files can take a moment to reach every Cloudflare location, so the
/// check runs up to [attempts] times, 10 seconds apart. The result lists the
/// problems of the last run and is empty when all is well.
Future<List<String>> checkLiveSite(
  StaticFiles content, {
  required http.Client client,
  int attempts = 6,
  Wait? wait,
}) async {
  final api = ApiClient(client, timeout: const Duration(seconds: 20));
  final rules = HeaderRules.parse(content.headers);
  final pause = wait ?? Future<void>.delayed;
  final pages = _pagesOf(content);
  final probes = [
    for (final host in liveSiteHosts)
      for (final page in pages) (host: host, page: page),
  ];
  for (var attempt = 1; ; attempt++) {
    final results = await runBounded(
      probes,
      (probe) => _checkPage(api, rules, content, probe.host, probe.page),
      limit: _probesAtOnce,
    );
    final problems = [for (final pageProblems in results) ...pageProblems];
    if (problems.isEmpty || attempt >= attempts) return problems;
    await pause(const Duration(seconds: 10));
  }
}

typedef _Page = ({String path, String file, int status});

const _notFoundFile = '/404.html';

List<_Page> _pagesOf(StaticFiles content) => [
  for (final file in content.files.keys)
    if (file.endsWith('.html') && file != _notFoundFile)
      (
        path: file == '/index.html'
            ? '/'
            : file.substring(0, file.length - '.html'.length),
        file: file,
        status: 200,
      ),
  if (content.files.containsKey(_notFoundFile))
    (path: '/a-page-that-does-not-exist', file: _notFoundFile, status: 404),
];

final _script = RegExp('<script', caseSensitive: false);

/// The pages in [content] that hold a script. The website never has one.
List<String> pagesWithScript(StaticFiles content) => [
  for (final MapEntry(key: path, value: bytes) in content.files.entries)
    if (path.endsWith('.html') || path.endsWith('.svg'))
      if (_script.hasMatch(utf8.decode(bytes, allowMalformed: true))) path,
];

Future<List<String>> _checkPage(
  ApiClient api,
  HeaderRules rules,
  StaticFiles content,
  String host,
  _Page page,
) async {
  final url = Uri.https(host, page.path);
  final ApiResponse response;
  try {
    response = await api.send(() => http.Request('GET', url));
  } on ApiUnreachableException catch (error) {
    return ['$url: ${error.message}'];
  }

  String found(String name) => switch (response.headers[name]) {
    null => 'missing',
    final value => '"${publicText(value)}"',
  };

  final expectedHeaders = rules.headersFor(url);
  final contentType = response.headers['content-type'] ?? '';
  return [
    if (response.statusCode != page.status)
      '$url: the status is ${response.statusCode}, not ${page.status}.',
    if (!contentType.startsWith('text/html'))
      '$url: content-type is ${found('content-type')}, not HTML.',
    if (!const ListEquality<int>().equals(
      response.bytes,
      content.files[page.file],
    ))
      '$url: this is not the file that was built.',
    if (_script.hasMatch(response.text)) '$url: there is a script.',
    if (response.headers.containsKey('set-cookie')) '$url: it sets a cookie.',
    for (final MapEntry(key: name, value: expected) in expectedHeaders.entries)
      if (response.headers[name] != expected)
        '$url: $name is ${found(name)}, not "$expected".',
    if (!expectedHeaders.containsKey('x-robots-tag') &&
        response.headers.containsKey('x-robots-tag'))
      '$url: x-robots-tag is ${found('x-robots-tag')}, which hides the page '
          'from search engines.',
  ];
}
