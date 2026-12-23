import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fake_pages.dart';
import 'sample_stories.dart';

/// What one command printed and returned.
typedef EngineResult = ({int exitCode, String out, String err});

/// Runs the engine's command line inside this process.
///
/// Every request goes to [answer] and every public page to [pages]. Without
/// them, a request fails the test.
Future<EngineResult> runInProcess(
  List<String> arguments, {
  required Directory root,
  Map<String, String> environment = const {},
  Future<http.Response> Function(http.Request request)? answer,
  PageFetcher? pages,
  DateTime Function()? now,
  String Function()? newId,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runEngine(
    arguments,
    EngineContext(
      root: root,
      environment: environment,
      out: out,
      err: err,
      newClient: () => MockClient(
        answer ??
            (request) => throw StateError('Unexpected request: ${request.url}'),
      ),
      newPages: () =>
          pages ??
          FakePages((url) => throw StateError('Unexpected page: $url')),
      wait: (_) async {},
      now: now ?? () => DateTime.utc(2027, 1, 15, 8, 20),
      elapsed: () => Duration.zero,
      newId: newId ?? () => storyId(1),
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
