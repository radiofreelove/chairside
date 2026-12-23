import '../pipeline/editorial_override.dart';
import 'corrections_file.dart';
import 'engine_command.dart';
import 'pipeline_setup.dart';

/// Carries out a decision by the owner about one published story.
final class OverrideCommand extends EngineCommand {
  /// Creates the command.
  OverrideCommand(super.context) {
    argParser
      ..addOption(
        'action',
        allowed: [for (final action in OverrideAction.values) action.wire],
        allowedHelp: {
          OverrideAction.retract.wire: 'Take the story down everywhere.',
          OverrideAction.correct.wire: 'Put a public note on the story.',
          OverrideAction.dismissFlag.wire:
              'Let the story stand after reading a notice about its study.',
        },
      )
      ..addOption('story-id', help: 'The id from the issue or the edition.')
      ..addOption(
        'note',
        defaultsTo: '',
        help:
            'What readers see, in at most 80 words. For dismiss-flag, the '
            'notice from the issue.',
      );
  }

  @override
  String get name => 'override';

  @override
  String get description =>
      'Retract or correct a published story, or dismiss a notice about it.';

  @override
  Future<int> run() async {
    final action = OverrideAction.tryParse(argResults!.option('action') ?? '');
    final storyId = argResults!.option('story-id') ?? '';
    if (action == null) usageException('Choose an --action.');
    if (storyId.isEmpty) usageException('Name the story with --story-id.');
    return PipelineSetup.use(context, (setup) async {
      // A wrong key must show before the database says that all is done.
      if (action != OverrideAction.dismissFlag) await setup.publisher();
      await setup.prepareDatabase();
      final override = EditorialOverride(
        runId: setup.runId,
        stores: setup.stores,
        newPublisher: setup.publisher,
        log: context.out,
        now: context.now,
      );
      final note = argResults!.option('note')!;
      await withCorrectionsFile(
        context,
        setup.stores.stories,
        () => override.run(action, storyId: storyId, note: note),
        newNote: action == OverrideAction.correct
            ? (storyId: storyId, words: note.trim())
            : null,
      );
      return 0;
    });
  }
}
