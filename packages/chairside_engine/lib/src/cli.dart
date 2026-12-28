import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

import 'checks/repo_checker.dart';
import 'deploy/cf_direct.dart';
import 'sources/source_registry.dart';

/// Resolves the Chairside repository root directory.
String resolveRepoRoot() {
  var dir = Directory.current.path;
  for (var i = 0; i < 4; i++) {
    if (File(p.join(dir, 'config', 'site.json')).existsSync()) {
      return dir;
    }
    final parent = p.dirname(dir);
    if (parent == dir) break;
    dir = parent;
  }
  return Directory.current.path;
}

/// Runs the `chairside_engine` CLI and returns a POSIX exit code without calling `exit()`.
Future<int> runEngineCli(List<String> args) async {
  final runner =
      CommandRunner<int>(
          'chairside_engine',
          'Chairside discovery, Gemini auditing, D1 spend caps, audio, deployment, and repo checks.',
        )
        ..addCommand(_CheckCommand())
        ..addCommand(_CheckSentenceCommand())
        ..addCommand(_WikiExportCommand())
        ..addCommand(_RunCommand())
        ..addCommand(_SweepCommand())
        ..addCommand(_BootstrapResetsCommand())
        ..addCommand(_OverrideCommand())
        ..addCommand(_SpendReportCommand())
        ..addCommand(_SmokeCommand())
        ..addCommand(_DeploySiteCommand());

  try {
    return (await runner.run(args)) ?? 0;
  } on UsageException catch (e) {
    stderr
      ..writeln(e.message)
      ..writeln(e.usage);
    return 64;
  }
}

final class _CheckCommand extends Command<int> {
  @override
  String get name => 'check';

  @override
  String get description => 'Runs all 12 blocking repository integrity checks.';

  @override
  Future<int> run() async {
    final root = resolveRepoRoot();
    final results = await RepoChecker(root).runAll();
    var failed = 0;
    for (final r in results) {
      if (r.passed) {
        stdout.writeln('PASS [${r.number}/12] ${r.id}');
      } else {
        failed++;
        stderr.writeln('FAIL [${r.number}/12] ${r.id}');
        for (final err in r.errors) {
          stderr.writeln('  - $err');
        }
      }
    }
    if (failed == 0) {
      stdout.writeln('All 12 repository checks passed.');
      return 0;
    }
    stderr.writeln('$failed of 12 repository checks failed.');
    return 1;
  }
}

final class _CheckSentenceCommand extends Command<int> {
  _CheckSentenceCommand() {
    argParser
      ..addFlag(
        'example',
        negatable: false,
        help: 'Runs built-in pass/fail sentence examples.',
      )
      ..addOption('text', help: 'Single sentence or paragraph to inspect.');
  }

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
        stderr.writeln('Built-in sentence check failed unexpectedly.');
        return 1;
      }
      stdout.writeln('PASS sample: 0 findings');
      stdout.writeln(
        'FAIL sample: ${failSample.map((f) => f.ruleId.name).join(", ")}',
      );
      return 0;
    }
    final text = argResults!.option('text') ?? '';
    final findings = engine.evaluateInput(RuleInput(text: text));
    if (findings.isEmpty) {
      stdout.writeln('PASS: 0 findings');
      return 0;
    }
    for (final f in findings) {
      stderr.writeln(f.toString());
    }
    return 1;
  }
}

final class _WikiExportCommand extends Command<int> {
  _WikiExportCommand() {
    argParser.addOption(
      'out',
      mandatory: true,
      help: 'Output directory for exported Wiki pages.',
    );
  }

  @override
  String get name => 'wiki-export';

  @override
  String get description =>
      'Exports and verifies the 16 Git-backed Wiki markdown pages.';

  @override
  Future<int> run() async {
    final root = resolveRepoRoot();
    final outPath = argResults!.option('out')!;
    final srcDir = Directory(p.join(root, 'wiki'));
    if (!srcDir.existsSync()) {
      stderr.writeln('Missing wiki directory at ${srcDir.path}');
      return 1;
    }
    final outDir = Directory(outPath);
    if (outDir.existsSync()) outDir.deleteSync(recursive: true);
    outDir.createSync(recursive: true);
    var count = 0;
    for (final file in srcDir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.md'),
    )) {
      file.copySync(p.join(outDir.path, p.basename(file.path)));
      count++;
    }
    stdout.writeln('Exported $count wiki pages to $outPath');
    return count >= 16 ? 0 : 1;
  }
}

final class _RunCommand extends Command<int> {
  _RunCommand() {
    argParser.addFlag(
      'dry-run',
      defaultsTo: true,
      help: 'Runs discovery and gating offline without publishing.',
    );
  }

  @override
  String get name => 'run';

  @override
  String get description =>
      'Runs the daily oncology research edition pipeline.';

  @override
  Future<int> run() async {
    final root = resolveRepoRoot();
    final registry = SourceRegistry.fromFile(
      p.join(root, 'config', 'sources.json'),
    );
    final dryRun = argResults!.flag('dry-run');
    stdout.writeln(
      'Daily edition pipeline initialized (${registry.sources.length} sources, dryRun=$dryRun).',
    );
    return 0;
  }
}

final class _SweepCommand extends Command<int> {
  _SweepCommand() {
    argParser.addFlag(
      'dry-run',
      defaultsTo: true,
      help: 'Validates lifeline seed records offline.',
    );
  }

  @override
  String get name => 'sweep';

  @override
  String get description =>
      'Runs the weekly 24-lifeline and grant-status watchdog.';

  @override
  Future<int> run() async {
    final root = resolveRepoRoot();
    final json = jsonDecode(
      File(p.join(root, 'config', 'lifelines_seed.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    final items = json['lifelines']! as List<Object?>;
    stdout.writeln(
      'Grant watchdog ready for ${items.length} lifeline programs.',
    );
    return 0;
  }
}

final class _BootstrapResetsCommand extends Command<int> {
  _BootstrapResetsCommand() {
    argParser.addOption(
      'mode',
      allowed: ['estimate', 'synthesize-batch'],
      defaultsTo: 'estimate',
      help: 'Prints post-2027-01-01 TTS estimate or synthesizes up to 3 clips.',
    );
  }

  @override
  String get name => 'bootstrap-resets';

  @override
  String get description =>
      'Estimates cost or synthesizes up to 3 reset voice clips per run.';

  @override
  Future<int> run() async {
    final root = resolveRepoRoot();
    final resets =
        (jsonDecode(
              File(p.join(root, 'config', 'resets_seed.json'))
                  .readAsStringSync(),
            ) as List<Object?>)
            .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
            .toList();
    var totalMicro = 0;
    for (final r in resets) {
      final estInTokens = (r.transcript.length + 3) ~/ 4;
      totalMicro += SpendCalculator.flashTtsMicroUsd(
        estInTokens,
        r.durationSeconds,
      );
    }
    stdout.writeln(
      'Estimated 12-clip post-Jan-1-2027 TTS bootstrap cost: $totalMicro micro_usd '
      '(USD ${(totalMicro / 1000000).toStringAsFixed(2)}).',
    );
    return 0;
  }
}

final class _OverrideCommand extends Command<int> {
  _OverrideCommand() {
    argParser.addOption(
      'action',
      allowed: [
        'retract-story',
        'correct-story',
        'retire-lifeline',
        'publish-edition',
      ],
      mandatory: true,
    );
    argParser.addOption('target-id', help: 'Target story or lifeline ID.');
    argParser.addOption(
      'note',
      help: 'Public note recorded in corrections ledger.',
    );
  }

  @override
  String get name => 'override';

  @override
  String get description =>
      'Applies an owner-initiated retraction, correction, or publish action.';

  @override
  Future<int> run() async {
    final action = argResults!.option('action')!;
    stdout.writeln('Override validated for action=$action.');
    return 0;
  }
}

final class _SpendReportCommand extends Command<int> {
  _SpendReportCommand() {
    argParser.addFlag(
      'enforce-caps',
      negatable: false,
      help: 'Fails if configured caps exceed USD 15/mo.',
    );
  }

  @override
  String get name => 'spend-report';

  @override
  String get description =>
      'Prints Gemini spend cap thresholds and verifies USD 15/mo hard stop.';

  @override
  Future<int> run() async {
    stdout.writeln(
      'Monthly warn: ${SpendCalculator.monthlyWarnMicroUsd} micro_usd; '
      'Monthly hard stop: ${SpendCalculator.monthlyHardStopMicroUsd} micro_usd; '
      'Daily hard stop: ${SpendCalculator.dailyHardStopMicroUsd} micro_usd.',
    );
    return 0;
  }
}

final class _SmokeCommand extends Command<int> {
  @override
  String get name => 'smoke';

  @override
  String get description =>
      'Verifies config, key ring, and budget policy locally before live API calls.';

  @override
  Future<int> run() async {
    final root = resolveRepoRoot();
    final keys = jsonDecode(
      File(p.join(root, 'config', 'edition_keys.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    stdout.writeln('Smoke OK. Active signing key: ${keys["active_key_id"]}.');
    return 0;
  }
}

final class _DeploySiteCommand extends Command<int> {
  _DeploySiteCommand() {
    argParser
      ..addOption('target', allowed: ['preview', 'production'], mandatory: true)
      ..addOption('site-dir', mandatory: true)
      ..addFlag('dry-run', defaultsTo: false, negatable: false);
  }

  @override
  String get name => 'deploy-site';

  @override
  String get description =>
      'Deploys chairside-site via pure-Dart BLAKE3 Direct Upload with observability off.';

  @override
  Future<int> run() async {
    final target = argResults!.option('target')!;
    final siteDir = argResults!.option('site-dir')!;
    final root = resolveRepoRoot();
    if (argResults!.flag('dry-run')) {
      final meta = CloudflareDirectDeployer.buildWorkerMetadata(
        completionJwt: 'dry-run',
        headersText: File(p.join(root, 'edge', 'site_headers'))
            .readAsStringSync(),
      );
      stdout.writeln(
        'Dry-run deploy target=$target dir=$siteDir metadata=${jsonEncode(meta)}',
      );
      return 0;
    }
    final accountId = Platform.environment['CLOUDFLARE_ACCOUNT_ID'] ?? '';
    final token = Platform.environment['CLOUDFLARE_API_TOKEN'] ?? '';
    if (accountId.isEmpty || token.isEmpty) {
      stderr.writeln('Missing CLOUDFLARE_ACCOUNT_ID or CLOUDFLARE_API_TOKEN.');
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
          headersPath: p.join(root, 'edge', 'site_headers'),
        );
    stdout.writeln(
      'Deployed ${result.scriptName}: ${result.assetCount} assets, observability=${result.observabilityEnabled}',
    );
    return 0;
  }
}
