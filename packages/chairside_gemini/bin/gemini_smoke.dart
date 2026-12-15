/// One small Gemini call to prove that the API key, billing and model work.
///
/// Run from the repository root:
///
///     GEMINI_API_KEY=... dart run chairside_gemini:gemini_smoke
///
/// Exit codes: 0 success, 1 API or network error, 2 usage or config error,
/// 3 refused by the spend guard.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:chairside_gemini/chairside_gemini.dart';

const _prompt =
    'Reply with exactly these four words and nothing else: '
    'Chairside smoke test passed';

const _maxOutputTokens = 256;

Future<void> main(List<String> arguments) async {
  exitCode = await run(arguments, Platform.environment);
}

/// Runs the smoke test and returns the exit code.
Future<int> run(
  List<String> arguments,
  Map<String, String> environment, {
  GeminiClient Function(String apiKey)? clientFactory,
  StringSink? out,
  StringSink? err,
}) async {
  final StringSink stdoutSink = out ?? stdout;
  final StringSink stderrSink = err ?? stderr;
  final parser = ArgParser()
    ..addOption(
      'config',
      defaultsTo: 'config/gemini_models.json',
      help: 'Path to the model and price config.',
    )
    ..addOption('model', help: 'Model ID. Defaults to the "smoke" role.')
    ..addOption(
      'month-to-date-usd',
      defaultsTo: '0',
      help: 'Spend so far this month, for the spend guard.',
    )
    ..addFlag(
      'list-models',
      negatable: false,
      help: 'List the models this key can use, then exit. Free.',
    )
    ..addFlag('help', abbr: 'h', negatable: false);

  final ArgResults options;
  try {
    options = parser.parse(arguments);
  } on FormatException catch (error) {
    stderrSink
      ..writeln(error.message)
      ..writeln(parser.usage);
    return 2;
  }
  if (options.flag('help')) {
    stdoutSink
      ..writeln('Usage: dart run chairside_gemini:gemini_smoke [options]')
      ..writeln(parser.usage);
    return 0;
  }

  final apiKey = environment['GEMINI_API_KEY']?.trim() ?? '';
  if (apiKey.isEmpty) {
    stderrSink.writeln('GEMINI_API_KEY is not set.');
    return 2;
  }

  final GeminiModelConfig config;
  final String model;
  final int monthToDate;
  try {
    config = GeminiModelConfig.load(options.option('config')!);
    model = GeminiClient.normalizeModelId(
      options.option('model') ?? config.modelFor('smoke'),
    );
    final spent = double.tryParse(options.option('month-to-date-usd')!);
    if (spent == null) {
      throw const FormatException('--month-to-date-usd must be a number');
    }
    monthToDate = dollarsToMicros(spent);
  } on Object catch (error) {
    stderrSink.writeln('Config error: $error');
    return 2;
  }

  final client = clientFactory != null
      ? clientFactory(apiKey)
      : GeminiClient(apiKey: apiKey);
  try {
    if (options.flag('list-models')) {
      final models = await client.listModels();
      for (final info in models) {
        if (info.methods.contains('generateContent')) {
          stdoutSink.writeln('${info.id}\t${info.displayName}');
        }
      }
      return 0;
    }

    final promptTokens = await client.countTokens(
      model: model,
      prompt: _prompt,
    );
    // Allow the full output budget twice over, to cover thinking tokens.
    final estimate = config.pricing.costMicros(
      model,
      TokenUsage(
        promptTokens: promptTokens,
        outputTokens: _maxOutputTokens,
        thinkingTokens: _maxOutputTokens,
      ),
    );
    final decision = config.guard.check(
      monthToDateMicros: monthToDate,
      estimatedMicros: estimate,
      kind: CallKind.smokeTest,
    );
    if (!decision.allowed) {
      stderrSink.writeln(decision.reason);
      return 3;
    }

    final result = await client.generateText(
      model: model,
      prompt: _prompt,
      maxOutputTokens: _maxOutputTokens,
    );
    final cost = config.pricing.costMicros(model, result.usage);
    final ledger = <String, Object?>{
      'at': DateTime.now().toUtc().toIso8601String(),
      'kind': CallKind.smokeTest.name,
      'model': model,
      'model_version': result.modelVersion,
      'usage': result.usage.toJson(),
      'estimated_cost_micros': cost,
      'prices_verified': config.pricing.verified,
    };
    final reply = result.text.trim();
    stdoutSink
      ..writeln(
        'Model: $model (${result.modelVersion ?? 'version not reported'})',
      )
      ..writeln('Reply: ${reply.isEmpty ? '(empty)' : reply}')
      ..writeln('Finish reason: ${result.finishReason ?? 'not reported'}')
      ..writeln(
        'Tokens: ${result.usage.promptTokens} in, '
        '${result.usage.outputTokens} out, '
        '${result.usage.thinkingTokens} thinking',
      )
      ..writeln('Estimated cost: ${formatUsd(cost)}')
      ..writeln('Guard: ${decision.reason}')
      ..writeln('Ledger: ${jsonEncode(ledger)}');

    final summaryPath = environment['GITHUB_STEP_SUMMARY'];
    if (summaryPath != null && summaryPath.isNotEmpty) {
      File(summaryPath).writeAsStringSync(
        '## Gemini smoke test\n\n'
        '| Item | Value |\n| --- | --- |\n'
        '| Model | `$model` |\n'
        '| Version | `${result.modelVersion ?? 'not reported'}` |\n'
        '| Finish reason | ${result.finishReason ?? 'not reported'} |\n'
        '| Tokens in, out, thinking | ${result.usage.promptTokens}, '
        '${result.usage.outputTokens}, ${result.usage.thinkingTokens} |\n'
        '| Estimated cost | ${formatUsd(cost)} |\n'
        '| Prices verified | ${config.pricing.verified} |\n',
        mode: FileMode.append,
      );
    }
    return 0;
  } on GeminiException catch (error) {
    stderrSink.writeln(error);
    return 1;
  } finally {
    client.close();
  }
}
