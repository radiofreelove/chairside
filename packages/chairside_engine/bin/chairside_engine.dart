import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runEngine(arguments, EngineContext.fromProcess());
}
