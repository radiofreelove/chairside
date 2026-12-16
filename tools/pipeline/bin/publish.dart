/// The publish job's command line. Run by .github/workflows/publish.yml;
/// see docs/editor-desk.md (publish job) and docs/operations.md.
///
///     dart run chairside_pipeline:publish prepare --signing-key KEY \
///         --out build/edition/edition/v1/latest.json --state STATE
///     dart run chairside_pipeline:publish confirm --state STATE \
///         --file build/edition/edition/v1/latest.json
///     dart run chairside_pipeline:publish fail --state STATE --reason TEXT
///
/// Needs PUBLISH_DATABASE_URL: the desk, signed in as chairside_publisher.
///
/// Exit codes: 0 done (or nothing queued), 1 the edition was not published
/// (the reason is in the desk and the log), 64 usage, 65 a bad input file,
/// 66 a missing file, 69 the desk could not be reached, 78 a missing or
/// unusable setting.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:http/http.dart' as http;

Future<void> main(List<String> arguments) async {
  final prepare = ArgParser()
    ..addOption(
      'signing-key',
      help: 'The Ed25519 private key file (PEM), readable only by you.',
    )
    ..addOption('out', help: 'Where to write the signed edition file.')
    ..addOption('state', help: 'Where to write the state for the next step.');
  final confirm = ArgParser()
    ..addOption('state', help: 'The state file prepare wrote.')
    ..addOption('file', help: 'The edition file prepare wrote.')
    ..addOption(
      'url',
      help: 'The public address to read back.',
      defaultsTo: liveEditionUrl.toString(),
    );
  final fail = ArgParser()
    ..addOption('state', help: 'The state file prepare wrote.')
    ..addOption('reason', help: 'What went wrong, for the editor.');
  final parser = ArgParser()
    ..addOption(
      'config',
      help: 'Path to the source list.',
      defaultsTo: 'config/sources.json',
    )
    ..addFlag('help', abbr: 'h', negatable: false)
    ..addCommand('prepare', prepare)
    ..addCommand('confirm', confirm)
    ..addCommand('fail', fail);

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
      ..writeln('Usage: publish [--config path] <command>')
      ..writeln()
      ..writeln('Commands:')
      ..writeln(
        '  prepare   Claim the newest queued edition, check every rule, '
        'sign it and write the file to deploy.',
      )
      ..writeln(
        '  confirm   After the deploy: read the file back from the public '
        'address, verify it and mark the edition published.',
      )
      ..writeln('  fail      Mark the prepared edition failed.')
      ..writeln()
      ..writeln(parser.usage)
      ..writeln()
      ..writeln('prepare options:')
      ..writeln(prepare.usage)
      ..writeln()
      ..writeln('confirm options:')
      ..writeln(confirm.usage)
      ..writeln()
      ..writeln('fail options:')
      ..writeln(fail.usage);
    return;
  }

  final missing = [
    for (final name in switch (command.name) {
      'prepare' => ['signing-key', 'out', 'state'],
      'confirm' => ['state', 'file'],
      _ => ['state', 'reason'],
    })
      if ((command.option(name) ?? '').trim().isEmpty) '--$name',
  ];
  if (missing.isNotEmpty) {
    stderr.writeln('${command.name} needs ${missing.join(', ')}.');
    exitCode = 64;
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

  PublishState? state;
  if (command.name != 'prepare') {
    final file = File(command.option('state')!);
    if (!file.existsSync()) {
      // prepare wrote nothing: there was nothing to publish, or it failed
      // and already recorded why.
      stdout.writeln('No prepared edition; nothing to ${command.name}.');
      return;
    }
    try {
      state = PublishState.fromJson(jsonDecode(file.readAsStringSync()));
    } on FormatException catch (error) {
      stderr.writeln(error.message);
      exitCode = 65;
      return;
    }
  }

  final deskUrl = Platform.environment['PUBLISH_DATABASE_URL'] ?? '';
  if (deskUrl.trim().isEmpty) {
    stderr.writeln(
      'The publish job needs PUBLISH_DATABASE_URL (docs/setup/accounts.md).',
    );
    exitCode = 78;
    return;
  }
  final PostgresPublishDesk desk;
  try {
    desk = await PostgresPublishDesk.open(deskUrl);
  } on DeskUrlException catch (error) {
    stderr.writeln(error.message);
    exitCode = 78;
    return;
  } on Object catch (error) {
    stderr.writeln('Cannot reach the desk: ${_scrub('$error', deskUrl)}');
    exitCode = 69;
    return;
  }

  final fetcher = SafeFetcher(
    policy: FetchPolicy(userAgent: sources.contact.userAgent),
    transport: const IoTransport(),
  );
  final job = PublishJob(
    desk: desk,
    sources: sources,
    rechecker: SourceRechecker(
      crossref: CrossrefClient(fetcher, mailto: sources.contact.email),
      trials: ClinicalTrialsLookup(fetcher),
    ),
    githubRunId: Platform.environment['GITHUB_RUN_ID'],
    log: stdout.writeln,
  );
  final client = http.Client();
  try {
    switch (command.name) {
      case 'prepare':
        final prepared = await job.prepare(
          OpenSslSigner(command.option('signing-key')!),
        );
        if (prepared == null) return;
        final out = File(command.option('out')!);
        await out.parent.create(recursive: true);
        await out.writeAsBytes(prepared.fileBytes, flush: true);
        await File(command.option('state')!)
            .writeAsString(jsonEncode(prepared.state.toJson()), flush: true);
        stdout.writeln(
          'Wrote ${out.path} for the edition of ${prepared.state.date}.',
        );
      case 'confirm':
        final file = File(command.option('file')!);
        if (!file.existsSync()) {
          await job.fail(state!, 'The signed edition file went missing.');
          stderr.writeln('The edition file is missing: ${file.path}');
          exitCode = 66;
          return;
        }
        await job.confirm(
          state!,
          file.readAsBytesSync(),
          fetch: httpLiveFetch(client),
          url: Uri.parse(command.option('url')!),
        );
      case 'fail':
        await job.fail(state!, command.option('reason')!);
        stdout.writeln('Marked the edition for ${state.date} failed.');
    }
  } on PublishFailure catch (failure) {
    _report(failure.message);
    exitCode = 1;
  } on Object catch (error) {
    _report(_scrub('$error', deskUrl));
    exitCode = 1;
  } finally {
    client.close();
    await desk.close();
  }
}

/// Prints why the edition was not published. Actions logs become public with
/// the repository, so they get the message without story text; the full
/// message is in the desk, on the Editor's Edition screen.
void _report(String message) {
  final public = forPublicLog(message);
  stderr.writeln(public);
  if (Platform.environment['GITHUB_ACTIONS'] == 'true') {
    final first = public.split('\n').first;
    stdout.writeln('::error title=Edition not published::$first');
    stdout.writeln('The full reasons are on the Editor\'s Edition screen.');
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
