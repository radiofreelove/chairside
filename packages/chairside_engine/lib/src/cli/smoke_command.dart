import 'package:chairside_core/chairside_core.dart';

import '../ai/ai_models.dart';
import '../ai/prompt_contract.dart';
import '../logging/public_exception.dart';
import '../pipeline/edition_publisher.dart';
import 'engine_command.dart';
import 'pipeline_setup.dart';

/// Makes one tiny call to every service that needs a key.
///
/// The calls go through the same guards and ledgers as all others.
final class SmokeCommand extends EngineCommand {
  /// Creates the command.
  SmokeCommand(super.context);

  static const _stage = 'smoke';
  static const _maxOutputTokens = 400;
  static const _callsPerDay = 5;

  static const _prompt = PromptContract(
    name: 'smoke.v1',
    text: 'Connection test. Answer with a JSON object whose field ok is true.',
    schema: {
      'type': 'object',
      'properties': {
        'ok': {'type': 'boolean'},
      },
      'required': ['ok'],
      'additionalProperties': false,
    },
  );

  @override
  String get name => 'smoke';

  @override
  String get description =>
      'Make one tiny call to every live service. Costs less than half a cent.';

  @override
  Future<int> run() => PipelineSetup.use(context, (setup) async {
    final models = setup.models;
    final gemini = setup.gemini;
    await setup.prepareDatabase();
    context.out.writeln('The database answers.');

    final writer = models.draft.modelId;
    final auditors = [
      ...models.quoteAuditor.models,
      ...models.editorialAuditor.models,
    ];
    final results = await Future.wait([
      _try(
        writer,
        () => gemini.ask(
          role: GeminiRole(
            modelId: writer,
            thinkingLevel: 'low',
            maxOutputTokens: _maxOutputTokens,
            dailyCallCap: _callsPerDay,
            pricing: models.draft.pricing,
          ),
          stage: _stage,
          prompt: _prompt,
          input: 'Is this connection working?',
          read: _readOk,
        ),
        success: 'Gemini answers ($writer).',
      ),
      for (final model in auditors)
        _try(
          model.modelId,
          () => setup.auditors.ask(
            role: AuditorRole(
              stage: _stage,
              models: [model],
              maxOutputTokens: _maxOutputTokens,
              dailyCallCap: _callsPerDay * auditors.length,
            ),
            prompt: _prompt,
            input: 'Is this connection working?',
            read: _readOk,
          ),
          success: 'The auditor answers (${model.modelId}).',
        ),
    ]);
    var isFine = true;
    void write(_ProbeResult result) {
      if (result.ok) {
        context.out.writeln(result.line);
      } else {
        isFine = false;
        context.err.writeln(result.line);
      }
    }

    for (final result in results) {
      write(result);
    }
    if (setup.hasSigningKey) {
      write(
        await _try(
          'The signing key',
          () async => EditionPublisher.trustedIdOf(
            await setup.signer(),
            setup.keyring.trustedKeys,
          ),
          success: 'The signing key is one that apps trust.',
        ),
      );
    }
    context.out.writeln(
      'Used ${formatMicroUsd(gemini.guard.spentByRunMicroUsd)} and '
      '${setup.auditors.guard.usedByRunNeurons} Neurons.',
    );
    return isFine ? 0 : 1;
  });

  static void _readOk(JsonObject json) => json.flag('ok');

  /// Makes one check and returns its formatted line so concurrent probes print
  /// in a deterministic order.
  Future<_ProbeResult> _try(
    String what,
    Future<void> Function() check, {
    required String success,
  }) async {
    try {
      await check();
      return (ok: true, line: success);
    } on PublicException catch (error) {
      return (ok: false, line: '$what failed. $error');
    }
  }
}

typedef _ProbeResult = ({bool ok, String line});
