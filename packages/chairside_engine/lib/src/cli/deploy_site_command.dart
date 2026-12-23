import 'package:args/command_runner.dart';
import 'package:http/http.dart' as http;

import '../deploy/cf_direct.dart';
import '../deploy/live_site_check.dart';
import '../deploy/static_files.dart';
import 'engine_context.dart';

/// Publishes the built website and checks what readers then receive.
final class DeploySiteCommand extends Command<int> {
  /// Creates the command.
  DeploySiteCommand(this._context) {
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

  final EngineContext _context;

  @override
  String get name => 'deploy-site';

  @override
  String get description =>
      'Publish the built website to Cloudflare and check it live.';

  @override
  Future<int> run() async {
    final client = _context.newClient();
    try {
      final content = _readSite(argResults!.option('folder')!);
      if (!argResults!.flag('check-only')) await _publish(content, client);
      return await _check(content, client);
    } on DeployException catch (error) {
      _context.err.writeln(error.message);
      return 1;
    } finally {
      client.close();
    }
  }

  StaticFiles _readSite(String path) {
    final folder = _context.folder(path);
    if (!folder.existsSync()) {
      throw DeployException(
        '$path does not exist. Run `dart run chairside_site` first.',
      );
    }
    final content = StaticFiles.readFolder(folder);
    if (content.headers !=
        _context.file('edge/site_headers').readAsStringSync()) {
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
    final report = await DirectUpload(
      accountId: _context.require('CLOUDFLARE_ACCOUNT_ID'),
      apiToken: _context.require('CLOUDFLARE_API_TOKEN'),
      client: client,
      wait: _context.wait,
    ).deploy(StaticWorker.site, content);
    _context.out.writeln(
      'Published ${report.fileCount} files. '
      '${report.uploadedCount} of them were new or changed.',
    );
  }

  Future<int> _check(StaticFiles content, http.Client client) async {
    final problems = await checkLiveSite(
      content,
      client: client,
      wait: _context.wait,
    );
    problems.forEach(_context.err.writeln);
    if (problems.isNotEmpty) return 1;
    _context.out.writeln(
      'The live site matches the build on ${liveSiteHosts.join(' and ')}, '
      'with its security headers, no scripts, and no cookies.',
    );
    return 0;
  }
}
