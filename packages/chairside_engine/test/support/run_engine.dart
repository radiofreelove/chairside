import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// What one command printed and returned.
typedef EngineResult = ({int exitCode, String out, String err});

/// Runs the engine's command line inside this process.
///
/// Every request goes to [answer]. Without one, a request fails the test.
Future<EngineResult> runInProcess(
  List<String> arguments, {
  required Directory root,
  Map<String, String> environment = const {},
  Future<http.Response> Function(http.Request request)? answer,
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
      wait: (_) async {},
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
