/// The pipeline's command line. Run `dart run chairside_pipeline:pipeline
/// help` for the commands.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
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
  parser
    ..addCommand('sources')
    ..addCommand('intake', intake);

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
      ..writeln()
      ..writeln(parser.usage)
      ..writeln()
      ..writeln('intake options:')
      ..writeln(intake.usage);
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
  }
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
  final viaProxy = options.flag('via-proxy');
  final fetcher = SafeFetcher(
    policy: FetchPolicy(
      userAgent: sources.contact.userAgent,
      hostIntervals: const {
        'eutils.ncbi.nlm.nih.gov': Duration(milliseconds: 400),
      },
    ),
    transport: IoTransport(useEnvironmentProxy: viaProxy),
    resolveLocally: !viaProxy,
  );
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
