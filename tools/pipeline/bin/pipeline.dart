/// The pipeline's command line. Run `dart run chairside_pipeline:pipeline
/// help` for the commands.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption(
      'config',
      help: 'Path to the source list.',
      defaultsTo: 'config/sources.json',
    )
    ..addFlag('help', abbr: 'h', negatable: false);
  final intake = ArgParser()
    ..addMultiOption(
      'source',
      help: 'Only read these source ids (default: every enabled source).',
    )
    ..addFlag(
      'via-proxy',
      negatable: false,
      help:
          'Development only: send requests through the HTTPS proxy in the '
          'environment, which skips local address pinning.',
    )
    ..addFlag('json', negatable: false, help: 'Print the result as JSON.');
  final nightly = ArgParser()
    ..addOption(
      'models',
      help: 'Path to the model roles, prices and spend limits.',
      defaultsTo: 'config/gemini_models.json',
    )
    ..addOption(
      'prompts',
      help: 'Directory of the prompt files.',
      defaultsTo: 'tools/pipeline/prompts',
    )
    ..addFlag(
      'skip-models',
      negatable: false,
      help:
          'Fetch, screen and store candidates, but send nothing to Gemini. '
          'Needs no API key.',
    )
    ..addFlag(
      'skip-intake',
      negatable: false,
      help:
          'A follow-up run: read no sources; collect finished batches and '
          'send the next steps.',
    )
    ..addOption(
      'intake-if-stale-hours',
      help:
          'Run intake even with --skip-intake when no enabled source was '
          'tried within this many hours.',
    )
    ..addOption(
      'wait-minutes',
      help: 'How long to wait for each new batch before leaving it running.',
      defaultsTo: '10',
    )
    ..addFlag(
      'retry-unreadable',
      negatable: false,
      help:
          'Send a new batch for a step even if an earlier run today had an '
          'unreadable batch (still within the daily request limits).',
    )
    ..addFlag(
      'via-proxy',
      negatable: false,
      help: 'Development only, as for intake.',
    );
  final sweep = ArgParser()
    ..addOption(
      'days',
      help: 'How many days of published stories to look at again.',
      defaultsTo: '${defaultSweepWindow.inDays}',
    )
    ..addFlag(
      'via-proxy',
      negatable: false,
      help: 'Development only, as for intake.',
    );
  parser
    ..addCommand('sources')
    ..addCommand('intake', intake)
    ..addCommand('nightly', nightly)
    ..addCommand('sweep', sweep);

  final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
    return;
  }
  final command = args.command;
  if (args.flag('help') || command == null) {
    stdout
      ..writeln('Usage: pipeline [--config path] <command>')
      ..writeln()
      ..writeln('Commands:')
      ..writeln('  sources   Check the source list and print it.')
      ..writeln(
        '  intake    Fetch, screen and check sources without writing to '
        'the desk.',
      )
      ..writeln(
        '  nightly   The nightly run: intake, triage, drafts and fact '
        'checks, written to the desk. Needs DESK_DATABASE_URL and '
        'GEMINI_API_KEY.',
      )
      ..writeln(
        '  sweep     The weekly retraction sweep: looks at published '
        'stories\' sources again and flags any retracted or stopped. '
        'Needs DESK_DATABASE_URL.',
      )
      ..writeln()
      ..writeln(parser.usage)
      ..writeln()
      ..writeln('intake options:')
      ..writeln(intake.usage)
      ..writeln()
      ..writeln('nightly options:')
      ..writeln(nightly.usage)
      ..writeln()
      ..writeln('sweep options:')
      ..writeln(sweep.usage);
    return;
  }

  final SourceList sources;
  try {
    sources = SourceList.parse(File(args.option('config')!).readAsStringSync());
  } on FileSystemException catch (error) {
    stderr.writeln('Cannot read the source list: ${error.message}');
    exitCode = 66;
    return;
  } on SourceConfigException catch (error) {
    stderr.writeln(error.message);
    exitCode = 65;
    return;
  }

  switch (command.name) {
    case 'sources':
      _printSources(sources);
    case 'intake':
      await _intake(sources, command);
    case 'nightly':
      await _nightly(sources, command);
    case 'sweep':
      await _sweep(sources, command);
  }
}

Future<void> _sweep(SourceList sources, ArgResults options) async {
  final env = Platform.environment;
  final deskUrl = env['DESK_DATABASE_URL'] ?? '';
  final days = int.tryParse(options.option('days')!);
  if (days == null || days < 1 || days > 3650) {
    stderr.writeln('--days must be a whole number from 1 to 3650.');
    exitCode = 64;
    return;
  }
  if (deskUrl.trim().isEmpty) {
    stderr.writeln(
      'The sweep needs DESK_DATABASE_URL (docs/setup/accounts.md).',
    );
    exitCode = 78;
    return;
  }
  final PostgresDesk desk;
  try {
    desk = await PostgresDesk.open(deskUrl);
  } on DeskUrlException catch (error) {
    stderr.writeln(error.message);
    exitCode = 78;
    return;
  } on Object catch (error) {
    stderr.writeln('Cannot reach the desk: ${_scrub('$error', deskUrl)}');
    exitCode = 69;
    return;
  }
  final fetcher = _fetcher(sources, viaProxy: options.flag('via-proxy'));
  try {
    final report = await RetractionSweep(
      desk: desk,
      rechecker: SourceRechecker(
        crossref: CrossrefClient(fetcher, mailto: sources.contact.email),
        trials: ClinicalTrialsLookup(fetcher),
      ),
      window: Duration(days: days),
      githubRunId: env['GITHUB_RUN_ID'],
      log: stdout.writeln,
    ).run();
    if (report.flagged.isNotEmpty && env['GITHUB_ACTIONS'] == 'true') {
      stdout.writeln(
        '::warning title=Stories flagged::${report.flagged.length} published '
        '${report.flagged.length == 1 ? 'story was' : 'stories were'} '
        'flagged for the editor to confirm or clear in the Editor.',
      );
    }
  } on Object catch (error) {
    stderr.writeln('The sweep failed: ${_scrub('$error', deskUrl)}');
    exitCode = 1;
  } finally {
    await desk.close();
  }
}

SafeFetcher _fetcher(SourceList sources, {required bool viaProxy}) =>
    SafeFetcher(
      policy: FetchPolicy(
        userAgent: sources.contact.userAgent,
        hostIntervals: const {
          'eutils.ncbi.nlm.nih.gov': Duration(milliseconds: 400),
        },
      ),
      transport: IoTransport(useEnvironmentProxy: viaProxy),
      resolveLocally: !viaProxy,
    );

Future<void> _nightly(SourceList sources, ArgResults options) async {
  final env = Platform.environment;
  final deskUrl = env['DESK_DATABASE_URL'] ?? '';
  final apiKey = env['GEMINI_API_KEY'] ?? '';
  final skipModels = options.flag('skip-models');
  final skipIntake = options.flag('skip-intake');
  final wait = int.tryParse(options.option('wait-minutes')!);
  final staleRaw = options.option('intake-if-stale-hours');
  final staleHours = staleRaw == null ? null : int.tryParse(staleRaw);
  if (wait == null || wait < 0 || wait > 120 || (skipModels && skipIntake)) {
    stderr.writeln(
      skipModels && skipIntake
          ? 'Nothing to do with both --skip-models and --skip-intake.'
          : '--wait-minutes must be a whole number from 0 to 120.',
    );
    exitCode = 64;
    return;
  }
  if (staleRaw != null &&
      (staleHours == null || staleHours < 1 || staleHours > 168)) {
    stderr.writeln(
      '--intake-if-stale-hours must be a whole number from 1 to 168.',
    );
    exitCode = 64;
    return;
  }
  if (deskUrl.trim().isEmpty || (!skipModels && apiKey.trim().isEmpty)) {
    stderr.writeln(
      'The nightly run needs DESK_DATABASE_URL'
      '${skipModels ? '' : ' and GEMINI_API_KEY'} '
      '(docs/setup/accounts.md).',
    );
    exitCode = 78;
    return;
  }

  final GeminiModelConfig config;
  final PromptSet prompts;
  try {
    config = GeminiModelConfig.load(options.option('models')!);
    prompts = PromptSet.load(options.option('prompts')!);
  } on FileSystemException catch (error) {
    stderr.writeln('Cannot read ${error.path}: ${error.message}');
    exitCode = 66;
    return;
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 65;
    return;
  }

  final PostgresDesk desk;
  try {
    desk = await PostgresDesk.open(deskUrl);
  } on DeskUrlException catch (error) {
    stderr.writeln(error.message);
    exitCode = 78;
    return;
  } on Object catch (error) {
    stderr.writeln('Cannot reach the desk: ${_scrub('$error', deskUrl)}');
    exitCode = 69;
    return;
  }

  final fetcher = _fetcher(sources, viaProxy: options.flag('via-proxy'));
  final gemini = skipModels ? null : GeminiClient(apiKey: apiKey);
  try {
    final report = await NightlyRun(
      desk: desk,
      sources: sources,
      intake:
          ({
            required Set<String> knownUrlKeys,
            required Set<String> knownClusterKeys,
          }) => Intake(
            sources: sources,
            fetcher: fetcher,
            today: CalendarDate.ofUtc(DateTime.now()),
          ).run(knownUrlKeys: knownUrlKeys, knownClusterKeys: knownClusterKeys),
      api: gemini == null ? const _NoBatches() : GeminiBatchApi(gemini),
      config: config,
      prompts: prompts,
      useIntake: !skipIntake,
      useModels: !skipModels,
      retryUnreadable: options.flag('retry-unreadable'),
      intakeIfStaleAfter: staleHours == null
          ? null
          : Duration(hours: staleHours),
      maxWait: Duration(minutes: wait),
      githubRunId: env['GITHUB_RUN_ID'],
      log: stdout.writeln,
    ).run();
    stdout.writeln(
      '${fetcher.requestCount} source requests. '
      'Run ${report.runId}: ${report.status.wire}.',
    );
    switch (report.status) {
      case RunStatus.succeeded:
        break;
      case RunStatus.stopped:
        if (env['GITHUB_ACTIONS'] == 'true') {
          stdout.writeln(
            '::warning title=Spend guard::'
            '${_annotation(report.stopReason ?? 'stopped')}',
          );
        }
      case RunStatus.failed:
        if (env['GITHUB_ACTIONS'] == 'true') {
          stdout.writeln(
            '::error title=Nightly run failed::'
            '${_annotation(report.stopReason ?? 'failed')}',
          );
        }
        exitCode = 1;
    }
  } on Object catch (error) {
    stderr.writeln('The nightly run failed: ${_scrub('$error', deskUrl)}');
    exitCode = 1;
  } finally {
    gemini?.close();
    await desk.close();
  }
}

/// Removes the connection string's password from [text], in case an error
/// message ever repeats it.
String _scrub(String text, String url) {
  final info = Uri.tryParse(url.trim())?.userInfo ?? '';
  final colon = info.indexOf(':');
  if (colon < 0 || colon == info.length - 1) return text;
  final raw = info.substring(colon + 1);
  var scrubbed = text.replaceAll(raw, '[hidden]');
  try {
    scrubbed = scrubbed.replaceAll(Uri.decodeComponent(raw), '[hidden]');
  } on ArgumentError {
    // Not percent-encoded; the raw form is already hidden.
  }
  return scrubbed;
}

/// Stands in for the batch API on an intake-only run; never called.
final class _NoBatches implements BatchApi {
  const _NoBatches();

  @override
  Future<BatchJob> createBatch({
    required String model,
    required String displayName,
    required Map<String, GenerateRequest> requests,
  }) => throw StateError('No model calls on this run');

  @override
  Future<BatchJob> getBatch(
    String name, {
    List<String> keysInOrder = const [],
  }) => throw StateError('No model calls on this run');

  @override
  Future<void> cancelBatch(String name) =>
      throw StateError('No model calls on this run');
}

void _printSources(SourceList list) {
  stdout.writeln(
    '${list.sources.length} sources, ${list.enabled.length} enabled, '
    'reviewed ${list.checkedOn}.',
  );
  for (final source in list.sources) {
    final state = source.enabled ? 'on ' : 'off';
    stdout.writeln(
      '  $state ${source.id.padRight(30)} ${source.lane.wire.padRight(15)} '
      '${source.licenseTier.wire}',
    );
    if (!source.enabled) stdout.writeln('      ${source.disabledReason}');
  }
}

Future<void> _intake(SourceList sources, ArgResults options) async {
  final fetcher = _fetcher(sources, viaProxy: options.flag('via-proxy'));
  final only = options.multiOption('source');
  final unknown = only.where((id) => sources.byId(id) == null);
  if (unknown.isNotEmpty) {
    stderr.writeln('Unknown source: ${unknown.join(', ')}');
    exitCode = 64;
    return;
  }
  final result = await Intake(
    sources: sources,
    fetcher: fetcher,
    today: CalendarDate.ofUtc(DateTime.now()),
  ).run(onlySources: only.isEmpty ? null : only.toSet());

  if (options.flag('json')) {
    stdout.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'requests': fetcher.requestCount,
        'sources': [
          for (final h in result.health)
            {'id': h.sourceId, 'items': h.itemCount, 'error': h.error},
        ],
        'candidates': [
          for (final c in result.report.candidates)
            {
              'source': c.item.source.id,
              'status': c.status.wire,
              'reason': c.reason,
              'url': c.item.url,
              'title': c.item.title,
              'published_on': c.item.publishedOn?.toString(),
              'cluster_key': c.clusterKey,
              'nct': c.item.nct,
              'text_words': c.item.publicText
                  .split(RegExp(r'\s+'))
                  .where((w) => w.isNotEmpty)
                  .length,
              'integrity': c.integrity,
            },
        ],
      }),
    );
    return;
  }
  for (final h in result.health) {
    stdout.writeln(
      '${h.ok ? 'ok  ' : 'FAIL'} ${h.sourceId.padRight(30)} '
      '${h.itemCount} items${h.ok ? '' : ': ${h.error}'}',
    );
  }
  final counts = <String, int>{};
  for (final c in result.report.candidates) {
    final key = c.reason == null
        ? c.status.wire
        : '${c.status.wire} (${c.reason})';
    counts.update(key, (n) => n + 1, ifAbsent: () => 1);
  }
  stdout
    ..writeln()
    ..writeln(
      '${result.report.candidates.length} new items; '
      '${result.report.repeated} repeats, ${result.report.notHttps} not https; '
      '${result.report.pagesFetched} pages fetched, '
      '${result.report.pageFailures} failed; '
      '${fetcher.requestCount} requests.',
    );
  for (final entry
      in counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))) {
    stdout.writeln('  ${entry.value.toString().padLeft(4)}  ${entry.key}');
  }
  if (result.health.any((h) => !h.ok)) exitCode = 1;
}

/// [text] escaped for a GitHub Actions workflow command, so it stays one
/// annotation on one line.
String _annotation(String text) =>
    text.replaceAll('%', '%25').replaceAll('\r', '%0D').replaceAll('\n', '%0A');
