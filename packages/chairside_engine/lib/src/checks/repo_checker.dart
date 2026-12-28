import 'dart:convert';
import 'dart:io';

import 'package:chairside_a2ui/chairside_a2ui.dart';
import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

/// Result of one of the 12 blocking repository invariants.
final class RepoCheckResult {
  /// Creates a check result.
  const RepoCheckResult({
    required this.number,
    required this.id,
    required this.errors,
  });

  /// Canonical check number (`1..12`).
  final int number;

  /// Machine-readable check identifier.
  final String id;

  /// Blocking error messages (empty means pass).
  final List<String> errors;

  /// Whether this check passed with zero errors.
  bool get passed => errors.isEmpty;
}

/// Runs all 12 blocking repository integrity checks on a Chairside checkout.
final class RepoChecker {
  /// Creates a checker rooted at [repoRoot].
  const RepoChecker(this.repoRoot, {this.processRunner});

  /// Repository root directory path.
  final String repoRoot;

  /// Optional process runner override used by unit tests for git checks.
  final ProcessResult Function(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  })?
  processRunner;

  ProcessResult _runGit(List<String> args) =>
      (processRunner ?? Process.runSync)(
        'git',
        args,
        workingDirectory: repoRoot,
      );

  static final RegExp _legacyWordsRegex = RegExp(
    r'\b(?:'
    're'
    'build'
    '|'
    're'
    'boot'
    '|'
    're'
    'write'
    r')[a-z]*\b',
    caseSensitive: false,
  );
  static final RegExp _taskMarkerRegex = RegExp(
    r'\b(?:'
    'TO'
    'DO'
    '|'
    'FIX'
    'ME'
    r')\b',
  );
  static final RegExp _longDashRegex = RegExp(r'[\u2012-\u2015]');
  static final RegExp _curlyQuoteRegex = RegExp(
    r'[\u2018-\u201F\u2032-\u2037]',
  );
  static final RegExp _emojiRegex = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]',
    unicode: true,
  );

  static final List<String> _requiredDocs = const [
    'README.md',
    'overview.md',
    'faq.md',
    'roadmap.md',
    'verify-an-edition.md',
    'editorial-rules.md',
    'ai-use.md',
    'spending-caps.md',
    'privacy-and-security.md',
    'costs.md',
    'architecture.md',
    'a2ui-catalog.md',
    'edition-format.md',
    'sources-and-lifelines.md',
    'audio-and-haptics.md',
    'human-exceptions.md',
    'design-system.md',
    'accessibility.md',
    'mobile-app.md',
    'website.md',
    'app-store.md',
    'development.md',
    'operations.md',
    'stitch-loops-governance.md',
  ];

  static final List<String> _requiredWikiPages = const [
    '_Sidebar.md',
    '_Footer.md',
    'Home.md',
    'How-Chairside-works.md',
    'Research-edition-standards.md',
    'Practical-lifelines-and-watchdog.md',
    'Grounded-resets-and-audio.md',
    'Visit-prep-and-bandwidth-shield.md',
    'A2UI-surface-architecture.md',
    'Rules-explained.md',
    'Gemini-pipeline-and-auditing.md',
    'Spending-caps-and-costs.md',
    'Verify-an-edition.md',
    'Why-no-analytics.md',
    'Accessibility.md',
    'FAQ.md',
  ];

  /// Executes all 12 checks and returns one [RepoCheckResult] per check.
  Future<List<RepoCheckResult>> runAll({String? headRef}) async {
    return [
      _check1DocsIndexCoverage(),
      _check2WikiStructureAndSidebar(),
      _check3MarkdownLinks(),
      _check4WikiExamplesLiveTest(),
      _check5HouseStyleAndZeroLegacyTerms(),
      _check6A2uiCatalogAndDedicationParity(),
      _check7ConfigAndAppStoreParity(),
      _check8ZeroBannedVendorsAndPlatforms(),
      _check9WorkflowShaPinningAndPermissions(),
      await _check10FontsAndNoticesIntegrity(),
      await _check11IosFrozenHostLock(headRef: headRef),
      _check12WorkerObservabilityOffEnforced(),
    ];
  }

  /// Evaluates house style and zero-legacy-word invariants on a single text buffer.
  static List<String> auditTextHouseStyle(
    String relativePath,
    String content, {
    bool isMarkdown = false,
  }) {
    final errors = <String>[];
    if (_legacyWordsRegex.hasMatch(content)) {
      final m = _legacyWordsRegex.firstMatch(content)!;
      errors.add('$relativePath: banned legacy word "${m.group(0)}".');
    }
    if (_taskMarkerRegex.hasMatch(content)) {
      final m = _taskMarkerRegex.firstMatch(content)!;
      errors.add('$relativePath: banned marker "${m.group(0)}".');
    }
    if (_longDashRegex.hasMatch(content)) {
      errors.add('$relativePath: contains banned en/em dash.');
    }
    if (_curlyQuoteRegex.hasMatch(content)) {
      errors.add('$relativePath: contains curly quote.');
    }
    if (_emojiRegex.hasMatch(content)) {
      errors.add('$relativePath: contains emoji scalar.');
    }
    if (isMarkdown) {
      var inFence = false;
      final lines = content.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('```')) {
          inFence = !inFence;
          continue;
        }
        final withoutComments = line.replaceAll(RegExp(r'<!--.*?-->'), '');
        if (!inFence && withoutComments.contains('!')) {
          errors.add(
            '$relativePath:${i + 1}: exclamation mark in Markdown prose.',
          );
          break;
        }
      }
    }
    return errors;
  }

  RepoCheckResult _check1DocsIndexCoverage() {
    final errors = <String>[];
    final indexFile = File(p.join(repoRoot, 'docs', 'README.md'));
    if (!indexFile.existsSync()) {
      return const RepoCheckResult(
        number: 1,
        id: 'docs_index_coverage',
        errors: ['Missing docs/README.md'],
      );
    }
    final indexText = indexFile.readAsStringSync();
    for (final doc in _requiredDocs) {
      final file = File(p.join(repoRoot, 'docs', doc));
      if (!file.existsSync()) {
        errors.add('Missing docs/$doc.');
      } else if (doc != 'README.md' && !indexText.contains(doc)) {
        errors.add('docs/README.md does not link to $doc.');
      }
    }
    for (final setup in const [
      'accounts.md',
      'cloud-and-github-checklist.md',
      'going-public.md',
    ]) {
      if (!File(p.join(repoRoot, 'docs', 'setup', setup)).existsSync()) {
        errors.add('Missing docs/setup/$setup.');
      }
    }
    final decisionsDir = Directory(p.join(repoRoot, 'docs', 'decisions'));
    if (!decisionsDir.existsSync()) {
      errors.add('Missing docs/decisions directory.');
    } else {
      final adrs = decisionsDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.md'))
          .length;
      if (adrs < 13) {
        errors.add('Expected 13 ADR files (0000..0012), found $adrs.');
      }
    }
    return RepoCheckResult(
      number: 1,
      id: 'docs_index_coverage',
      errors: errors,
    );
  }

  RepoCheckResult _check2WikiStructureAndSidebar() {
    final errors = <String>[];
    final sidebarFile = File(p.join(repoRoot, 'wiki', '_Sidebar.md'));
    if (!sidebarFile.existsSync()) {
      return const RepoCheckResult(
        number: 2,
        id: 'wiki_structure_and_sidebar',
        errors: ['Missing wiki/_Sidebar.md'],
      );
    }
    final sidebar = sidebarFile.readAsStringSync();
    for (final page in _requiredWikiPages) {
      if (!File(p.join(repoRoot, 'wiki', page)).existsSync()) {
        errors.add('Missing wiki/$page.');
      }
      if (!page.startsWith('_')) {
        final slug = page.replaceAll('.md', '');
        if (!sidebar.contains(slug)) {
          errors.add('wiki/_Sidebar.md does not reference $slug.');
        }
      }
    }
    return RepoCheckResult(
      number: 2,
      id: 'wiki_structure_and_sidebar',
      errors: errors,
    );
  }

  RepoCheckResult _check3MarkdownLinks() {
    final errors = <String>[];
    final mdFiles = _trackedTextFiles().where((f) => f.endsWith('.md'));
    final linkRegex = RegExp(r'\[[^\]]+\]\(([^)#\s]+)(?:#[^)]+)?\)');
    for (final rel in mdFiles) {
      final file = File(p.join(repoRoot, rel));
      final text = file.readAsStringSync();
      for (final match in linkRegex.allMatches(text)) {
        final target = match.group(1)!;
        if (target.startsWith('http://') ||
            target.startsWith('https://') ||
            target.startsWith('mailto:') ||
            target.startsWith('tel:') ||
            target.startsWith('sms:')) {
          continue;
        }
        final resolved = p.normalize(p.join(p.dirname(file.path), target));
        final wikiResolved =
            rel.startsWith('wiki/') && File('$resolved.md').existsSync();
        if (!File(resolved).existsSync() &&
            !Directory(resolved).existsSync() &&
            !wikiResolved) {
          errors.add('$rel: broken relative link "$target".');
        }
      }
    }
    return RepoCheckResult(
      number: 3,
      id: 'markdown_link_and_anchor_integrity',
      errors: errors,
    );
  }

  RepoCheckResult _check4WikiExamplesLiveTest() {
    final errors = <String>[];
    final file = File(p.join(repoRoot, 'wiki', 'Rules-explained.md'));
    if (!file.existsSync()) {
      return const RepoCheckResult(
        number: 4,
        id: 'wiki_examples_live_test',
        errors: ['Missing wiki/Rules-explained.md'],
      );
    }
    final text = file.readAsStringSync();
    const engine = RuleEngine();
    final passMatch = RegExp(r'<!--\s*chairside-pass:\s*(.+?)\s*-->')
        .firstMatch(text);
    final failMatch = RegExp(r'<!--\s*chairside-fail:\s*(.+?)\s*-->')
        .firstMatch(text);
    if (passMatch == null || failMatch == null) {
      errors.add(
        'wiki/Rules-explained.md missing live testable chairside-pass/fail markers.',
      );
    } else {
      final passFindings = engine.evaluateInput(
        RuleInput(text: passMatch.group(1)!),
      );
      if (passFindings.isNotEmpty) {
        errors.add('Live wiki PASS example unexpectedly failed: $passFindings');
      }
      final failFindings = engine.evaluateInput(
        RuleInput(text: failMatch.group(1)!),
      );
      if (failFindings.isEmpty) {
        errors.add('Live wiki FAIL example unexpectedly passed.');
      }
    }
    return RepoCheckResult(
      number: 4,
      id: 'wiki_examples_live_test',
      errors: errors,
    );
  }

  RepoCheckResult _check5HouseStyleAndZeroLegacyTerms() {
    final errors = <String>[];
    for (final rel in _trackedTextFiles()) {
      if (rel == 'LICENSE' ||
          rel == 'assets/fonts/OFL.txt' ||
          rel == 'pubspec.lock') {
        continue;
      }
      if (rel.endsWith('.pbxproj') ||
          rel.endsWith('.xcworkspacedata') ||
          rel.endsWith('.storyboard')) {
        continue;
      }
      final content = File(p.join(repoRoot, rel)).readAsStringSync();
      errors.addAll(
        auditTextHouseStyle(rel, content, isMarkdown: rel.endsWith('.md')),
      );
    }
    return RepoCheckResult(
      number: 5,
      id: 'house_style_and_zero_legacy_terms',
      errors: errors,
    );
  }

  RepoCheckResult _check6A2uiCatalogAndDedicationParity() {
    final errors = <String>[];
    final catalogFile = File(
      p.join(repoRoot, 'config', 'chairside_a2ui_catalog.json'),
    );
    try {
      final json =
          jsonDecode(catalogFile.readAsStringSync()) as Map<String, Object?>;
      ChairsideA2uiCatalog.fromJson(json);
    } catch (e) {
      errors.add('A2UI catalog invalid: $e');
    }

    final siteFile = File(p.join(repoRoot, 'config', 'site.json'));
    final siteJson =
        jsonDecode(siteFile.readAsStringSync()) as Map<String, Object?>;
    if (siteJson['dedicationHeading'] != AppCopy.dedicationHeading ||
        siteJson['dedicationParagraphOne'] != AppCopy.dedicationParagraphOne ||
        siteJson['dedicationParagraphTwo'] != AppCopy.dedicationParagraphTwo) {
      errors.add('config/site.json dedication drifted from AppCopy.');
    }

    final appAbout = File(
      p.join(repoRoot, 'apps', 'chairside_app', 'lib', 'src', 'app.dart'),
    );
    if (!appAbout.existsSync() ||
        !appAbout.readAsStringSync().contains('dedicationHeading')) {
      errors.add(
        'iOS app About surface does not reference AppCopy.dedicationHeading.',
      );
    }
    final siteBuilder = File(
      p.join(
        repoRoot,
        'apps',
        'chairside_site',
        'lib',
        'src',
        'site_builder.dart',
      ),
    );
    if (!siteBuilder.existsSync() ||
        !siteBuilder.readAsStringSync().contains('dedicationParagraphTwo')) {
      errors.add('Site /about route does not render dedicationParagraphTwo.');
    }
    return RepoCheckResult(
      number: 6,
      id: 'a2ui_catalog_and_dedication_parity',
      errors: errors,
    );
  }

  RepoCheckResult _check7ConfigAndAppStoreParity() {
    final errors = <String>[];
    final ai = jsonDecode(
      File(p.join(repoRoot, 'config', 'ai_models.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    final caps = ai['gemini_spend_caps_micro_usd']! as Map<String, Object?>;
    if ((caps['monthly_hard_stop_micro_usd']! as num) > 15000000) {
      errors.add('Monthly hard stop exceeds USD 15.00.');
    }
    final roles = ai['roles']! as Map<String, Object?>;
    for (final entry in roles.entries) {
      final role = entry.value! as Map<String, Object?>;
      if (role['store'] != false) {
        errors.add('ai_models.json role ${entry.key} must set store=false.');
      }
    }
    final tts = roles['tts_voice']! as Map<String, Object?>;
    if (tts['price_micro_usd_per_1m_text_input'] != 1000000 ||
        tts['price_micro_usd_per_1m_audio_output'] != 18000000) {
      errors.add(
        'ai_models.json TTS pricing does not match post-2027-01-01 rates.',
      );
    }

    final listing = jsonDecode(
      File(p.join(repoRoot, 'config', 'app_store_listing.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    if ((listing['subtitle']! as String).length > 30) {
      errors.add('App Store subtitle > 30 chars.');
    }
    if ((listing['promotional_text']! as String).length > 170) {
      errors.add('Promo text > 170 chars.');
    }
    final keywordsBytes = utf8.encode(listing['keywords']! as String).length;
    if (keywordsBytes > 100) {
      errors.add('App Store keywords > 100 UTF-8 bytes.');
    }
    if ((listing['description']! as String).length > 4000) {
      errors.add('Description > 4000 chars.');
    }

    final lifelines =
        (jsonDecode(
              File(p.join(repoRoot, 'config', 'lifelines_seed.json'))
                  .readAsStringSync(),
            ) as Map<String, Object?>)['lifelines']!
            as List<Object?>;
    if (lifelines.length != 24) {
      errors.add('Expected 24 lifelines, got ${lifelines.length}.');
    }

    final resets = jsonDecode(
      File(p.join(repoRoot, 'config', 'resets_seed.json')).readAsStringSync(),
    ) as List<Object?>;
    final dois = resets
        .map((e) => (e! as Map<String, Object?>)['citation_url'])
        .toSet();
    if (resets.length != 12 || dois.length != 7) {
      errors.add('Expected 12 resets and 7 unique DOIs.');
    }
    return RepoCheckResult(
      number: 7,
      id: 'config_and_app_store_parity',
      errors: errors,
    );
  }

  RepoCheckResult _check8ZeroBannedVendorsAndPlatforms() {
    final errors = <String>[];
    for (final dir in const ['android', 'web', 'macos', 'windows', 'linux']) {
      if (Directory(p.join(repoRoot, 'apps', 'chairside_app', dir))
          .existsSync()) {
        errors.add(
          'Forbidden non-iOS platform directory apps/chairside_app/$dir.',
        );
      }
    }
    for (final path in _allFiles()) {
      final base = p.basename(path);
      if (base == 'Podfile' ||
          base == 'Podfile.lock' ||
          path.endsWith('.m4a') ||
          path.endsWith('.pem')) {
        errors.add('Forbidden file in repo: $path');
      }
      if (base.toLowerCase().contains('master_launch_blueprint')) {
        errors.add('Blueprint document must never be committed: $path');
      }
    }
    final alwaysBannedTokens = <String>[
      'AIzaSy',
      '?ke'
          'y=',
      '"store": tr'
          'ue',
      'fonts.googleapis.com',
      'api.cloudflare.com/client/v4/accounts/\$accountId/ai/',
    ];
    final bannedPackageTokens = <String>[
      'a2ui_flutter',
      'a2ui_agent',
      'video_player',
      'genui_a2a',
      'flutter_genui',
      'firebase_core',
      'firebase_analytics',
    ];
    for (final rel in _trackedTextFiles()) {
      if (rel == 'packages/chairside_engine/lib/src/checks/repo_checker.dart' ||
          rel == 'packages/chairside_core/test/rule_coverage_test.dart' ||
          rel == 'packages/chairside_engine/test/engine_test.dart') {
        continue;
      }
      final text = File(p.join(repoRoot, rel)).readAsStringSync();
      for (final token in alwaysBannedTokens) {
        if (text.contains(token)) {
          errors.add('$rel: contains banned vendor or token "$token".');
        }
      }
      if (!rel.endsWith('.md')) {
        for (final token in bannedPackageTokens) {
          if (text.contains(token)) {
            errors.add('$rel: contains banned vendor or token "$token".');
          }
        }
      }
      if (rel.startsWith('apps/chairside_app/') &&
          rel.endsWith('.dart') &&
          text.contains('package:flutter/material.dart')) {
        errors.add('$rel: must use cupertino_ui instead of material.dart.');
      }
    }
    return RepoCheckResult(
      number: 8,
      id: 'zero_banned_vendors_and_platforms',
      errors: errors,
    );
  }

  RepoCheckResult _check9WorkflowShaPinningAndPermissions() {
    final errors = <String>[];
    if (Directory(p.join(repoRoot, '.github', 'trial')).existsSync()) {
      errors.add('Forbidden .github/trial directory present.');
    }
    final wfDir = Directory(p.join(repoRoot, '.github', 'workflows'));
    if (!wfDir.existsSync()) {
      return const RepoCheckResult(
        number: 9,
        id: 'workflow_sha_pinning_and_permissions',
        errors: ['Missing .github/workflows'],
      );
    }
    final usesRegex = RegExp(r'uses:\s*([^\s#]+)');
    final shaRegex = RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+@[0-9a-f]{40}$');
    for (final file in wfDir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.yml'),
    )) {
      final rel = p.relative(file.path, from: repoRoot);
      final text = file.readAsStringSync();
      if (!RegExp(r'permissions:\s*\n\s*contents:\s*read').hasMatch(text)) {
        errors.add('$rel: must set permissions contents: read.');
      }
      if (text.contains('macos-26-intel')) {
        errors.add('$rel: macos-26-intel is forbidden.');
      }
      for (final m in usesRegex.allMatches(text)) {
        final target = m.group(1)!;
        if (!shaRegex.hasMatch(target)) {
          errors.add('$rel: action not pinned to 40-char SHA: $target');
        }
      }
    }
    return RepoCheckResult(
      number: 9,
      id: 'workflow_sha_pinning_and_permissions',
      errors: errors,
    );
  }

  Future<RepoCheckResult> _check10FontsAndNoticesIntegrity() async {
    final errors = <String>[];
    final manifestFile = File(
      p.join(repoRoot, 'assets', 'fonts', 'fonts.json'),
    );
    if (!manifestFile.existsSync()) {
      return const RepoCheckResult(
        number: 10,
        id: 'fonts_and_notices_integrity',
        errors: ['Missing assets/fonts/fonts.json'],
      );
    }
    final manifest =
        jsonDecode(manifestFile.readAsStringSync()) as Map<String, Object?>;
    final files = manifest['files']! as Map<String, Object?>;
    for (final entry in files.entries) {
      final meta = entry.value! as Map<String, Object?>;
      final file = File(p.join(repoRoot, 'assets', 'fonts', entry.key));
      if (!file.existsSync()) {
        errors.add('Missing font asset ${entry.key}.');
        continue;
      }
      final bytes = file.readAsBytesSync();
      if (bytes.length != (meta['bytes']! as num).toInt()) {
        errors.add('Byte count mismatch for ${entry.key}.');
      }
      final digest = await sha256Hex(bytes);
      if (digest != meta['sha256']) {
        errors.add('SHA-256 mismatch for ${entry.key}.');
      }
      if (entry.key.endsWith('.ttf')) {
        final appFont = File(
          p.join(
            repoRoot,
            'apps',
            'chairside_app',
            'assets',
            'fonts',
            entry.key,
          ),
        );
        if (!appFont.existsSync()) {
          errors.add(
            'Missing bundled app font apps/chairside_app/assets/fonts/${entry.key}.',
          );
          continue;
        }
        final appBytes = appFont.readAsBytesSync();
        if (appBytes.length != (meta['bytes']! as num).toInt()) {
          errors.add('Byte count mismatch for bundled app font ${entry.key}.');
        }
        final appDigest = await sha256Hex(appBytes);
        if (appDigest != meta['sha256']) {
          errors.add('SHA-256 mismatch for bundled app font ${entry.key}.');
        }
      }
    }
    if (!File(p.join(repoRoot, 'THIRD_PARTY_NOTICES.md')).existsSync()) {
      errors.add('Missing THIRD_PARTY_NOTICES.md.');
    }
    return RepoCheckResult(
      number: 10,
      id: 'fonts_and_notices_integrity',
      errors: errors,
    );
  }

  Future<RepoCheckResult> _check11IosFrozenHostLock({String? headRef}) async {
    final errors = <String>[];
    final lockFile = File(p.join(repoRoot, 'config', 'ios_host_lock.json'));
    if (!lockFile.existsSync()) {
      return const RepoCheckResult(
        number: 11,
        id: 'ios_frozen_host_lock',
        errors: ['Missing config/ios_host_lock.json'],
      );
    }
    final lock =
        jsonDecode(lockFile.readAsStringSync()) as Map<String, Object?>;
    final lockedFiles = lock['files']! as Map<String, Object?>;
    for (final entry in lockedFiles.entries) {
      final file = File(p.join(repoRoot, entry.key));
      if (!file.existsSync()) {
        errors.add('Locked iOS host file missing: ${entry.key}.');
        continue;
      }
      final actual = await sha256Hex(file.readAsBytesSync());
      if (actual != entry.value) {
        errors.add('Locked iOS host file drifted: ${entry.key}.');
      }
    }
    final ref = headRef ?? Platform.environment['GITHUB_HEAD_REF'] ?? '';
    if (ref.startsWith('stitch/')) {
      final diff = _runGit([
        'diff',
        '--no-renames',
        '--name-only',
        'origin/main...HEAD',
      ]);
      String? diffStdout;
      if (diff.exitCode == 0) {
        diffStdout = diff.stdout as String;
      } else {
        final hasOriginMain = _runGit([
          'rev-parse',
          '--verify',
          '--quiet',
          'origin/main',
        ]);
        if (hasOriginMain.exitCode != 0) {
          final fallback = _runGit([
            'diff',
            '--no-renames',
            '--name-only',
            'HEAD~1...HEAD',
          ]);
          if (fallback.exitCode == 0) {
            diffStdout = fallback.stdout as String;
          } else {
            errors.add(
              'Check #11 failed to verify stitch/* branch "$ref": '
              'origin/main is absent and git diff HEAD~1...HEAD exited ${fallback.exitCode}.',
            );
          }
        } else {
          errors.add(
            'Check #11 failed to verify stitch/* branch "$ref": '
            'git diff origin/main...HEAD exited ${diff.exitCode} '
            '(ensure checkout uses fetch-depth: 0).',
          );
        }
      }
      if (diffStdout != null) {
        for (final line in diffStdout.split('\n')) {
          final path = line.trim();
          if (path.startsWith('apps/chairside_app/ios/') ||
              path.startsWith('.github/workflows/') ||
              path == 'config/ai_models.json' ||
              path == 'config/edition_keys.json') {
            errors.add('stitch/* branch may not modify protected path: $path');
          }
        }
      }
    }
    return RepoCheckResult(
      number: 11,
      id: 'ios_frozen_host_lock',
      errors: errors,
    );
  }

  RepoCheckResult _check12WorkerObservabilityOffEnforced() {
    final errors = <String>[];
    final deployerFile = File(
      p.join(
        repoRoot,
        'packages',
        'chairside_engine',
        'lib',
        'src',
        'deploy',
        'cf_direct.dart',
      ),
    );
    if (!deployerFile.existsSync()) {
      errors.add('Missing cf_direct.dart deployer.');
    } else {
      final text = deployerFile.readAsStringSync();
      if (!text.contains(
        "'observability': <String, Object?>{'enabled': false}",
      )) {
        errors.add(
          'cf_direct.dart must enforce observability.enabled = false.',
        );
      }
    }
    return RepoCheckResult(
      number: 12,
      id: 'worker_observability_off_enforced',
      errors: errors,
    );
  }

  Iterable<String> _allFiles() sync* {
    final root = Directory(repoRoot);
    for (final entity in root.listSync(recursive: true)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: repoRoot).replaceAll('\\', '/');
      if (rel.startsWith('.git/') ||
          rel.startsWith('.dart_tool/') ||
          rel.contains('/.dart_tool/') ||
          rel.contains('/build/') ||
          rel.startsWith('build/') ||
          rel.contains('/ephemeral/')) {
        continue;
      }
      yield rel;
    }
  }

  Iterable<String> _trackedTextFiles() {
    const textExts = {
      '.dart',
      '.md',
      '.json',
      '.yaml',
      '.yml',
      '.sql',
      '.sh',
      '.swift',
      '.plist',
      '.xcprivacy',
      '.xcconfig',
      '.h',
      '.txt',
    };
    return _allFiles().where((rel) {
      final base = p.basename(rel);
      if (base == 'site_headers' ||
          base == 'edition_headers' ||
          base == 'CODEOWNERS' ||
          base == 'LICENSE' ||
          base == 'pre-commit' ||
          base == 'pre-push') {
        return true;
      }
      return textExts.contains(p.extension(rel));
    });
  }
}
