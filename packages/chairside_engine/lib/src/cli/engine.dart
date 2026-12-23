import 'package:args/command_runner.dart';

import 'codegen_command.dart';
import 'engine_context.dart';

/// The exit code for a wrong command line, from `sysexits.h`.
const usageExitCode = 64;

/// Runs one command and returns the process exit code.
///
/// Zero means that the command did what it was asked. One means that it found
/// a problem, which it has printed. A wrong command line gives [usageExitCode].
Future<int> runEngine(List<String> arguments, EngineContext context) async {
  final runner = _EngineRunner(context)..addCommand(CodegenCommand(context));
  try {
    return await runner.run(arguments) ?? 0;
  } on UsageException catch (error) {
    context.err.writeln(error);
    return usageExitCode;
  }
}

final class _EngineRunner extends CommandRunner<int> {
  _EngineRunner(this._context)
    : super(
        'chairside_engine',
        'The Chairside pipeline, deployer, and repository checks.',
      );

  final EngineContext _context;

  @override
  void printUsage() => _context.out.writeln(usage);
}
