import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/testing.dart';

import 'fake_d1.dart';
import 'fake_services.dart';
import 'repository.dart';
import 'sample_stories.dart';

/// The committed model settings.
final AiModels committedModels = AiModels.parse(
  File('${repositoryRoot()}/config/ai_models.json').readAsStringSync(),
);

/// The committed prompts.
final PromptContracts committedPrompts = PromptContracts.load(
  '${repositoryRoot()}/prompts',
);

/// Builds an editorial desk whose models are the ones in [services].
EditorialDesk deskFor(
  FakeServices services, {
  required DateTime Function() now,
  String runId = 'run-1',
  String Function()? newId,
}) {
  final client = MockClient(services.answer);
  final ledger = SpendLedger(services.database.client());
  var stories = 0;
  return EditorialDesk(
    models: committedModels,
    prompts: committedPrompts,
    gemini: GeminiHelium(
      apiKey: testGeminiKey,
      client: client,
      guard: SpendBudgetGuard(
        ledger: ledger,
        caps: committedModels.caps,
        runId: runId,
        now: now,
      ),
      wait: (_) async {},
    ),
    auditors: WorkersAi(
      api: CloudflareApi(
        accountId: testAccount,
        apiToken: testToken,
        client: client,
        wait: (_) async {},
      ),
      guard: NeuronBudgetGuard(
        ledger: ledger,
        caps: committedModels.neurons,
        runId: runId,
        now: now,
      ),
    ),
    creditOf: (_) => null,
    newId: newId ?? () => storyId(++stories),
    now: now,
  );
}
