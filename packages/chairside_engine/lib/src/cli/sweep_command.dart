import '../pipeline/retraction_sweep.dart';
import 'corrections_file.dart';
import 'engine_command.dart';
import 'pipeline_setup.dart';

/// Looks for retractions among the stories of the past year.
final class SweepCommand extends EngineCommand {
  /// Creates the command.
  SweepCommand(super.context);

  @override
  String get name => 'sweep';

  @override
  String get description =>
      'Check the stories of the past year for retractions and take down what '
      'is no longer valid.';

  @override
  Future<int> run() => PipelineSetup.use(context, (setup) async {
    await setup.prepareDatabase();
    await RetractionSweep(
      runId: setup.runId,
      stores: setup.stores,
      integrity: setup.integrity,
      newPublisher: setup.publisher,
      alerts: setup.alerts,
      log: context.out,
      now: context.now,
    ).run();
    await updateCorrectionsFile(context, setup.stores.stories);
    return 0;
  });
}
