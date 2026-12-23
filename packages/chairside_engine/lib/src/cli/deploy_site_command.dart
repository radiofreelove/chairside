import 'package:chairside_core/chairside_core.dart';
import 'package:http/http.dart' as http;

import '../deploy/cf_direct.dart';
import '../deploy/live_site_check.dart';
import '../deploy/static_files.dart';
import '../http/api_client.dart';
import 'corrections_file.dart';
import 'engine_command.dart';

/// Publishes the built website and checks what readers then receive.
final class DeploySiteCommand extends EngineCommand {
  /// Creates the command.
  DeploySiteCommand(super.context) {
    argParser
      ..addOption(
        'folder',
        defaultsTo: 'build/site',
        help: 'The built website, relative to the repository.',
      )
      ..addFlag(
        'check-only',
        negatable: false,
        help: 'Publish nothing, and only check the live website.',
      );
  }

  @override
  String get name => 'deploy-site';

  @override
  String get description =>
      'Publish the built website to Cloudflare and check it live.';

  @override
  Future<int> run() async {
    final client = context.newClient();
    try {
      final content = _readSite(argResults!.option('folder')!);
      if (!argResults!.flag('check-only')) await _publish(content, client);
      return await _check(content, client);
    } on DeployException catch (error) {
      context.err.writeln(error.message);
      return 1;
    } finally {
      client.close();
    }
  }

  StaticFiles _readSite(String path) {
    final folder = context.folder(path);
    if (!folder.existsSync()) {
      throw DeployException(
        '$path does not exist. Run `dart run chairside_site` first.',
      );
    }
    final content = StaticFiles.readFolder(folder);
    if (content.headers !=
        context.file('edge/site_headers').readAsStringSync()) {
      throw DeployException(
        'The header rules in $path differ from edge/site_headers.',
      );
    }
    final withScript = pagesWithScript(content);
    if (withScript.isNotEmpty) {
      throw DeployException('There is a script in ${withScript.join(', ')}.');
    }
    return content;
  }

  Future<void> _publish(StaticFiles content, http.Client client) async {
    final upload = DirectUpload(
      accountId: context.require('CLOUDFLARE_ACCOUNT_ID'),
      apiToken: context.require('CLOUDFLARE_API_TOKEN'),
      client: client,
      wait: context.wait,
    );
    await _checkCorrections(client);
    final report = await upload.deploy(StaticWorker.site, content);
    context.out.writeln(
      'Published ${report.fileCount} files. '
      '${report.uploadedCount} of them were new or changed.',
    );
  }

  /// Refuses a website that keeps quiet about a change in the live edition.
  ///
  /// The sweep can take down a story and publish the website before its change
  /// to the file of corrections is merged. A website built from the older file
  /// would lose that entry again.
  Future<void> _checkCorrections(http.Client client) async {
    final edition = await _liveEdition(client);
    if (edition == null) return;
    final log = CorrectionsLog.parse(
      context.file(correctionsPath).readAsStringSync(),
    );
    final missing = log.missingFrom(edition);
    if (missing.isEmpty) return;
    throw DeployException(
      'The live edition corrects or withdraws ${missing.join(', ')}, but '
      '$correctionsPath does not say so. Merge the branch with that change '
      'first.',
    );
  }

  Future<Edition?> _liveEdition(http.Client client) async {
    try {
      final response = await ApiClient(
        client,
        timeout: const Duration(seconds: 20),
      ).send(() => http.Request('GET', Uri.parse(AppLinks.editionUrl)));
      if (response.statusCode == 404) return null;
      final keyring = EditionKeyring.parse(
        context.file('config/edition_keys.json').readAsStringSync(),
      );
      final verified = await verifyAndParseEdition(
        response.bytes,
        keyring.trustedKeys,
        now: context.now(),
      );
      return verified.edition;
    } on ApiUnreachableException catch (error) {
      throw DeployException('The live edition: ${error.message}');
    } on EditionVerificationException catch (error) {
      throw DeployException(
        'The live edition cannot be checked, so nothing was published. $error',
      );
    }
  }

  Future<int> _check(StaticFiles content, http.Client client) async {
    final problems = await checkLiveSite(
      content,
      client: client,
      wait: context.wait,
    );
    problems.forEach(context.err.writeln);
    if (problems.isNotEmpty) return 1;
    context.out.writeln(
      'The live site matches the build on ${liveSiteHosts.join(' and ')}, '
      'with its security headers, no scripts, and no cookies.',
    );
    return 0;
  }
}
