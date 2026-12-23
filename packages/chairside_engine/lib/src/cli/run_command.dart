import '../pipeline/daily_run.dart';
import 'corrections_file.dart';
import 'engine_command.dart';
import 'pipeline_setup.dart';

/// How far a daily run goes.
enum _Mode {
  /// It reads the sources and saves new studies.
  intakeOnly('intake-only'),

  /// It takes studies through every gate and publishes nothing.
  shadow('shadow'),

  /// It publishes what passes.
  live('live');

  const _Mode(this.wire);

  final String wire;
}

/// Reads the sources, writes and checks stories, and publishes the edition.
final class RunCommand extends EngineCommand {
  /// Creates the command.
  RunCommand(super.context) {
    argParser
      ..addFlag(
        _Mode.intakeOnly.wire,
        negatable: false,
        help: 'Read the sources and save new studies. No model is asked.',
      )
      ..addFlag(
        _Mode.shadow.wire,
        negatable: false,
        help: 'Rehearse every gate and publish nothing.',
      )
      ..addFlag(
        _Mode.live.wire,
        negatable: false,
        help: 'Publish what passes. Works only with $_switch=true.',
      );
  }

  static const _switch = 'AUTOPUBLISH_ENABLED';

  @override
  String get name => 'run';

  @override
  String get description =>
      'Do the daily run. Without an option it is live once $_switch is true, '
      'and a rehearsal before.';

  @override
  Future<int> run() async {
    final asked = _Mode.values.where((it) => argResults!.flag(it.wire));
    if (asked.length > 1) usageException('Choose one mode.');
    final isSwitchedOn = context.environment[_switch] == 'true';
    final mode =
        asked.firstOrNull ?? (isSwitchedOn ? _Mode.live : _Mode.shadow);
    if (mode == _Mode.live && !isSwitchedOn) {
      context.err.writeln(
        'Publishing is switched off. Set $_switch to true first.',
      );
      return 1;
    }
    context.out.writeln('Mode: ${mode.wire}.');
    return PipelineSetup.use(context, (setup) async {
      // Every setting is read before anything is changed or paid for.
      final run = DailyRun(
        runId: setup.runId,
        stores: setup.stores,
        intake: setup.intake,
        integrity: setup.integrity,
        desk: mode == _Mode.intakeOnly ? null : setup.desk,
        publisher: mode == _Mode.live ? await setup.publisher() : null,
        alerts: setup.alerts,
        log: context.out,
        now: context.now,
        elapsed: context.elapsed,
      );
      await setup.prepareDatabase();
      await withCorrectionsFile(context, setup.stores.stories, run.run);
      return 0;
    });
  }
}
