import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';

/// Thin CLI entrypoint trampoline returning POSIX exit codes cleanly.
Future<void> main(List<String> args) async {
  exitCode = await runEngineCli(args);
}
