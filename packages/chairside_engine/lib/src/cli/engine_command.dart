import 'package:args/command_runner.dart';

import 'engine_context.dart';

/// A command of the engine.
///
/// It takes options and no bare words. So a forgotten dash is an error, and
/// never an option that is quietly left out.
abstract base class EngineCommand extends Command<int> {
  /// Creates a command that works in [context].
  EngineCommand(this.context);

  /// Everything outside the program that the command may touch.
  final EngineContext context;

  @override
  bool get takesArguments => false;
}
