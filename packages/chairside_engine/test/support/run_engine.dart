import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';

/// What one command printed and returned.
typedef EngineResult = ({int exitCode, String out, String err});

/// Runs the engine's command line inside this process.
Future<EngineResult> runInProcess(
  List<String> arguments, {
  required Directory root,
  Map<String, String> environment = const {},
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runEngine(
    arguments,
    EngineContext(root: root, environment: environment, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
