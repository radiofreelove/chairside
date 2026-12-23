import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';

Future<void> main(List<String> arguments) async {
  // A reader of the output may stop early, as `head` does.
  stdout.done.ignore();
  exitCode = await runEngine(arguments, EngineContext.fromProcess());
}
