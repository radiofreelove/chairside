import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

import 'checks/repo_checker.dart';
import 'deploy/cf_direct.dart';
import 'gemini/gemini_client.dart';
import 'pipeline/pipeline_service.dart';

/// Resolves the Chairside repository root directory.
String resolveRepoRoot() {
  var dir = Directory.current.path;
  for (var i = 0; i < 4; i++) {
    if (File(p.join(dir, 'config', 'site.json')).existsSync()) {
      return dir;
    }
    final parent = p.dirname(dir);
    if (parent == dir) {
      break;
    }
    dir = parent;
  }
  return Directory.current.path;
}

/// Runs the `chairside_engine` CLI and returns a POSIX exit code without calling `exit()`.
Future<int> runEngineCli(
  List<String> args, {
  EngineDependencies dependencies = const EngineDependencies(),
  StringSink? out,
  StringSink? err,
  String? repoRoot,
}) async {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;
  final root = repoRoot ?? resolveRepoRoot();
  final pipeline = ChairsidePipelineService(
    repoRoot: root,
    deps: dependencies,
    out: outSink,
    err: errSink,
  );
  final env = dependencies.environment ?? Platform.environment;

  final runner =
      CommandRunner<int>(
          'chairside_engine',
          'Chairside discovery, Gemini auditing, D1 spend caps, audio, deployment, and repo checks.',
        )
        ..addCommand(_CheckCommand(root, outSink, errSink))
        ..addCommand(_CheckSentenceCommand(outSink, errSink))
        ..addCommand(_WikiExportCommand(root, outSink, errSink))
        ..addCommand(_RunCommand(pipeline))
        ..addCommand(_SweepCommand(pipeline))
        ..addCommand(_BootstrapResetsCommand(pipeline))
        ..addCommand(_OverrideCommand(pipeline))
        ..addCommand(_SpendReportCommand(pipeline))
        ..addCommand(_SmokeCommand(pipeline))
        ..addCommand(_DeploySiteCommand(root, outSink, errSink, env));

  try {
    return (await runner.run(args)) ?? 0;
  } on UsageException catch (e) {
    errSink
      ..writeln(e.message)
      ..writeln(e.usage);
    return 64;
  }
}

final class _CheckCommand extends Command<int> {
  _CheckCommand(this._root, this._out, this._err) {
    argParser.addOption(
      'root',
      help: 'Optional repository root path override.',
    );
  }

  final String _root;
  final StringSink _out;
  final StringSink _err;

  @override
  String get name => 'check';

  @override
  List<String> get aliases => const ['check-repo'];

  @override
  String get description => 'Runs all 12 blocking repository integrity checks.';

  @override
  Future<int> run() async {
    final rootDir = argResults?.option('root') ?? _root;
    final results = await RepoChecker(rootDir).runAll();
    var failed = 0;
    for (final r in results) {
      if (r.passed) {
        _out.writeln('PASS [${r.number}/12] ${r.id}');
      } else {
        failed++;
        _err.writeln('FAIL [${r.number}/12] ${r.id}');
        for (final msg in r.errors) {
          _err.writeln('  - $msg');
        }
      }
    }
    if (failed == 0) {
      _out.writeln('All 12 repository checks passed.');
      return 0;
    }
    _err.writeln('$failed of 12 repository checks failed.');
    return 1;
  }
}

final class _CheckSentenceCommand extends Command<int> {
  _CheckSentenceCommand(this._out, this._err) {
    argParser
      ..addFlag(
        'example',
        negatable: false,
        help: 'Runs built-in pass/fail sentence examples.',
      )
      ..addOption('text', help: 'Single sentence or paragraph to inspect.');
  }

  final StringSink _out;
  final StringSink _err;

  @override
  String get name => 'check-sentence';

  @override
  String get description =>
      'Evaluates text against the deterministic 82-rule engine.';

  @override
  Future<int> run() async {
    const engine = RuleEngine();
    if (argResults!.flag('example')) {
      final passSample = engine.evaluateInput(
        const RuleInput(
          text: 'A Phase 3 trial reported longer scan stability compared with standard care.',
        ),
      );
      final failSample = engine.evaluateInput(
        const RuleInput(text: 'A miracle cure for every patient.'),
      );
      if (passSample.isNotEmpty || failSample.isEmpty) {
        _err.writeln('Built-in sentence check failed unexpectedly.');
        return 1;
      }
      _out.writeln('PASS sample: 0 findings');
      _out.writeln(
        'FAIL sample: ${failSample.map((f) => f.ruleId.name).join(", ")}',
      );
      return 0;
    }
    final text = argResults!.option('text') ?? '';
    final findings = engine.evaluateInput(RuleInput(text: text));
    if (findings.isEmpty) {
      _out.writeln('PASS: 0 findings');
      return 0;
    }
    for (final f in findings) {
      _err.writeln(f.toString());
    }
    return 1;
  }
}

final class _WikiExportCommand extends Command<int> {
  _WikiExportCommand(this._root, this._out, this._err) {
    argParser.addOption(
      'out',
      mandatory: true,
      help: 'Output directory for exported Wiki pages.',
    );
  }

  final String _root;
  final StringSink _out;
  final StringSink _err;

  @override
  String get name => 'wiki-export';

  @override
  String get description =>
      'Exports and verifies the 16 Git-backed Wiki markdown pages.';

  @override
  Future<int> run() async {
    final outPath = argResults!.option('out')!;
    final srcDir = Directory(p.join(_root, 'wiki'));
    if (!srcDir.existsSync()) {
      _err.writeln('Missing wiki directory at ${srcDir.path}');
      return 1;
    }
    final outDir = Directory(outPath);
    if (outDir.existsSync()) {
      outDir.deleteSync(recursive: true);
    }
    outDir.createSync(recursive: true);
    var count = 0;
    for (final file in srcDir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.md'),
    )) {
      file.copySync(p.join(outDir.path, p.basename(file.path)));
      count++;
    }
    _out.writeln('Exported $count wiki pages to $outPath');
    return count >= 16 ? 0 : 1;
  }
}

final class _RunCommand extends Command<int> {
  _RunCommand(this._pipeline) {
    argParser
      ..addFlag(
        'dry-run',
        defaultsTo: true,
        help: 'Runs discovery and gating without signing or deploying.',
      )
      ..addOption(
        'out-envelope',
        help: 'Optional path to write the newly signed edition envelope JSON.',
      )
      ..addFlag(
        'skip-if-published-today',
        defaultsTo: false,
        negatable: false,
        help: 'Exits 0 without polling sources or Gemini if today UTC edition already exists in D1.',
      );
  }

  final ChairsidePipelineService _pipeline;

  @override
  String get name => 'run';

  @override
  String get description =>
      'Runs the daily oncology research edition pipeline.';

  @override
  Future<int> run() => _pipeline.runDailyEdition(
    dryRun: argResults!.flag('dry-run'),
    outEnvelopePath: argResults!.option('out-envelope'),
    skipIfPublishedToday: argResults!.flag('skip-if-published-today'),
  );
}

final class _SweepCommand extends Command<int> {
  _SweepCommand(this._pipeline) {
    argParser.addFlag(
      'dry-run',
      defaultsTo: true,
      help: 'Probes lifelines without writing updates to D1.',
    );
  }

  final ChairsidePipelineService _pipeline;

  @override
  String get name => 'sweep';

  @override
  String get description =>
      'Runs the weekly 24-lifeline and grant-status watchdog.';

  @override
  Future<int> run() => _pipeline.runSweep(dryRun: argResults!.flag('dry-run'));
}

final class _BootstrapResetsCommand extends Command<int> {
  _BootstrapResetsCommand(this._pipeline) {
    argParser
      ..addOption(
        'mode',
        allowed: ['estimate', 'synthesize-batch'],
        defaultsTo: 'estimate',
        help: 'Prints post-2027-01-01 TTS estimate or synthesizes up to 12 clips.',
      )
      ..addOption(
        'voice',
        allowed: GeminiPipelineClient.allowedTtsVoices,
        defaultsTo: GeminiPipelineClient.defaultTtsVoice,
        help: 'Prebuilt Gemini TTS voice name.',
      )
      ..addOption(
        'limit',
        allowed: ['1', '2', '3', '6', '12'],
        defaultsTo: '3',
        help: 'Maximum number of reset clips to synthesize in this batch.',
      )
      ..addOption(
        'out-envelope',
        help: 'Optional path to write the newly signed edition envelope JSON.',
      );
  }

  final ChairsidePipelineService _pipeline;

  @override
  String get name => 'bootstrap-resets';

  @override
  String get description =>
      'Estimates cost or synthesizes up to 12 reset voice clips per run.';

  @override
  Future<int> run() => _pipeline.runBootstrapResets(
    mode: argResults!.option('mode')!,
    voice: argResults!.option('voice')!,
    limit: int.parse(argResults!.option('limit')!),
    outEnvelopePath: argResults!.option('out-envelope'),
  );
}

final class _OverrideCommand extends Command<int> {
  _OverrideCommand(this._pipeline) {
    argParser
      ..addOption(
        'action',
        allowed: [
          'retract-story',
          'correct-story',
          'retract-item',
          'correct-item',
          'retire-lifeline',
          'publish-edition',
        ],
        mandatory: true,
      )
      ..addOption('target-id', help: 'Target story, drop, or lifeline ID.')
      ..addOption('note', help: 'Public note recorded in corrections ledger.')
      ..addOption(
        'out-envelope',
        help: 'Optional path to write the newly signed edition envelope JSON.',
      );
  }

  final ChairsidePipelineService _pipeline;

  @override
  String get name => 'override';

  @override
  String get description =>
      'Applies an owner-initiated retraction, correction, or publish action.';

  @override
  Future<int> run() => _pipeline.runOverride(
    action: argResults!.option('action')!,
    targetId: argResults!.option('target-id'),
    note: argResults!.option('note'),
    outEnvelopePath: argResults!.option('out-envelope'),
  );
}

final class _SpendReportCommand extends Command<int> {
  _SpendReportCommand(this._pipeline) {
    argParser
      ..addFlag(
        'enforce-caps',
        negatable: false,
        help: 'Fails if daily or monthly spend exceeds configured hard caps.',
      )
      ..addFlag(
        'offline',
        negatable: false,
        help: 'Prints configured caps locally without connecting to D1.',
      );
  }

  final ChairsidePipelineService _pipeline;

  @override
  String get name => 'spend-report';

  @override
  String get description =>
      'Queries D1 Gemini spend totals and enforces USD 15/mo hard stop.';

  @override
  Future<int> run() => _pipeline.runSpendReport(
    enforceCaps: argResults!.flag('enforce-caps'),
    offline: argResults!.flag('offline'),
  );
}

final class _SmokeCommand extends Command<int> {
  _SmokeCommand(this._pipeline) {
    argParser
      ..addFlag(
        'live',
        negatable: false,
        help: 'Runs one capped gemini-3.5-flash-lite health check call.',
      )
      ..addFlag(
        'offline',
        negatable: false,
        help: 'Validates key ring and spend caps without connecting to D1.',
      );
  }

  final ChairsidePipelineService _pipeline;

  @override
  String get name => 'smoke';

  @override
  String get description =>
      'Verifies config, key ring, D1 schema/seeds, and optional Gemini ping.';

  @override
  Future<int> run() => _pipeline.runSmoke(
    live: argResults!.flag('live'),
    offline: argResults!.flag('offline'),
  );
}

final class _DeploySiteCommand extends Command<int> {
  _DeploySiteCommand(this._root, this._out, this._err, this._env) {
    argParser
      ..addOption('target', allowed: ['preview', 'production'], mandatory: true)
      ..addOption('site-dir', mandatory: true)
      ..addFlag('dry-run', defaultsTo: false, negatable: false);
  }

  final String _root;
  final StringSink _out;
  final StringSink _err;
  final Map<String, String> _env;

  @override
  String get name => 'deploy-site';

  @override
  String get description =>
      'Deploys chairside-site via pure-Dart BLAKE3 Direct Upload with observability off.';

  @override
  Future<int> run() async {
    final target = argResults!.option('target')!;
    final siteDir = argResults!.option('site-dir')!;
    if (argResults!.flag('dry-run')) {
      final meta = CloudflareDirectDeployer.buildWorkerMetadata(
        completionJwt: 'dry-run',
        headersText: File(p.join(_root, 'edge', 'site_headers'))
            .readAsStringSync(),
      );
      _out.writeln(
        'Dry-run deploy target=$target dir=$siteDir metadata=${jsonEncode(meta)}',
      );
      return 0;
    }
    final accountId = _env['CLOUDFLARE_ACCOUNT_ID'] ?? '';
    final token = _env['CLOUDFLARE_API_TOKEN'] ?? '';
    if (accountId.isEmpty || token.isEmpty) {
      _err.writeln('Missing CLOUDFLARE_ACCOUNT_ID or CLOUDFLARE_API_TOKEN.');
      return 78;
    }
    final result =
        await CloudflareDirectDeployer(
          accountId: accountId,
          apiToken: token,
        ).deployDirectory(
          scriptName: target == 'production'
              ? 'chairside-site'
              : 'chairside-site-preview',
          assetsDir: siteDir,
          headersPath: p.join(_root, 'edge', 'site_headers'),
        );
    _out.writeln(
      'Deployed ${result.scriptName}: ${result.assetCount} assets, observability=${result.observabilityEnabled}',
    );
    return 0;
  }
}
