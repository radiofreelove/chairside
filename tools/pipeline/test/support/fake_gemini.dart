import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';

/// Answers batches from a function of (job display name, key, request).
final class FakeBatchApi implements BatchApi {
  FakeBatchApi(
    this.answer, {
    this.runningPolls = 0,
    this.modelVersion = 'fake-001',
  });

  /// The text the model "returns" for a request, or null for an error.
  final String? Function(String displayName, String key, GenerateRequest r)
  answer;

  /// How many polls report the batch as running before it succeeds.
  int runningPolls;

  /// Model version returned on each completed item.
  final String modelVersion;

  final List<String> displayNames = [];
  final Map<String, Map<String, GenerateRequest>> _batches = {};
  final List<String> cancelled = [];

  @override
  Future<BatchJob> createBatch({
    required String model,
    required String displayName,
    required Map<String, GenerateRequest> requests,
  }) async {
    displayNames.add(displayName);
    final name = 'batches/b${_batches.length + 1}';
    _batches[name] = requests;
    return BatchJob(name: name, state: BatchState.pending);
  }

  @override
  Future<BatchJob> getBatch(
    String name, {
    List<String> keysInOrder = const [],
  }) async {
    if (runningPolls > 0) {
      runningPolls--;
      return BatchJob(name: name, state: BatchState.running);
    }
    final requests = _batches[name]!;
    final display = displayNames[int.parse(name.substring(9)) - 1];
    return BatchJob(
      name: name,
      state: BatchState.succeeded,
      items: [
        for (final MapEntry(:key, :value) in requests.entries)
          switch (answer(display, key, value)) {
            final String text => BatchItem(
              key: key,
              result: GenerateResult(
                text: text,
                usage: const TokenUsage(promptTokens: 1000, outputTokens: 200),
                finishReason: 'STOP',
                modelVersion: modelVersion,
              ),
            ),
            null => BatchItem(key: key, error: 'Invalid request'),
          },
      ],
    );
  }

  @override
  Future<void> cancelBatch(String name) async => cancelled.add(name);
}

/// The real model roles, prices and limits.
GeminiModelConfig realModelConfig() =>
    GeminiModelConfig.load('../../config/gemini_models.json');
