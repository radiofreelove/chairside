import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'repository_files.dart';

/// What a key or a token looks like. The words say what kind it is, because a
/// public log must never show the thing itself.
final _secrets = {
  'a private key': RegExp(
    r'-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----\s*[A-Za-z0-9+/=]{16}',
  ),
  'a Google API key': RegExp(
    r'\bAIza[0-9A-Za-z_-]{35}|\bAQ\.[0-9A-Za-z_-]{30}',
  ),
  'a Cloudflare token': RegExp(r'\bcf(?:k|ut|at|ast)_[A-Za-z0-9]{40}'),
  'a GitHub token': RegExp(
    r'\bgh[opsur]_[A-Za-z0-9]{36}|\bgithub_pat_[A-Za-z0-9_]{50}',
  ),
  'an AI service key': RegExp(r'\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{32}'),
  'an AWS key': RegExp(r'\bAKIA[0-9A-Z]{16}\b'),
};
final _secretFile = RegExp(
  r'(?:\.(?:pem|p8|p12|key|mobileprovision)|(?:^|/)\.env(?:\..*)?)$',
);
final _keyInAddress = RegExp('[?&]key=');
final _keyWithValue = RegExp('[?&]key=[^`\\s\'"]');
final _storedPrompt = RegExp('[\'"]store[\'"]\\s*:\\s*true');

/// Services that learn who reads. The words are cut so that this list does not
/// find itself.
final _followerEnd = RegExp(r'\.(?:com|net|io|co)');
final _followersByEnd = _buildFollowersByEnd();

Map<String, List<(String, String)>> _buildFollowersByEnd() {
  final byEnd = <String, List<(String, String)>>{
    '.com': [],
    '.net': [],
    '.io': [],
    '.co': [],
  };
  for (final (name, end) in const [
    ('fonts.google', 'apis.com'),
    ('fonts.g', 'static.com'),
    ('use.type', 'kit.net'),
    ('googletag', 'manager.com'),
    ('google-', 'analytics.com'),
    ('double', 'click.net'),
    ('app-', 'measurement.com'),
    ('firebase', 'io.com'),
    ('supa', 'base.co'),
    ('sentry', '.io'),
    ('mix', 'panel.com'),
    ('ampli', 'tude.com'),
    ('post', 'hog.com'),
    ('connect.face', 'book.net'),
  ]) {
    final domain = '$name$end';
    final dot = domain.lastIndexOf('.');
    byEnd[domain.substring(dot)]!.add((domain.substring(0, dot), domain));
  }
  // A `.com` match begins with `.co`, so check `.co` prefixes at `.com` offsets
  // too to preserve exact parity with the former unanchored alternation.
  byEnd['.com']!.addAll(byEnd['.co']!);
  return byEnd;
}

bool _hasFollower(String text) {
  for (final match in _followerEnd.allMatches(text)) {
    final candidates = _followersByEnd[match[0]];
    if (candidates == null) continue;
    for (final (prefix, _) in candidates) {
      final start = match.start - prefix.length;
      if (start >= 0 && text.startsWith(prefix, start)) return true;
    }
  }
  return false;
}

Iterable<String> _followersIn(String line) sync* {
  for (final match in _followerEnd.allMatches(line)) {
    final candidates = _followersByEnd[match[0]];
    if (candidates == null) continue;
    for (final (prefix, domain) in candidates) {
      final start = match.start - prefix.length;
      if (start >= 0 && line.startsWith(prefix, start)) {
        yield domain;
        break;
      }
    }
  }
}

final _followingPackage = RegExp(
  '(?:firebase|crashlytics|sentry|supabase|analytics|admob|mobile_ads|'
  'mixpanel|amplitude|appsflyer|adjust_sdk|branch_sdk|onesignal|posthog|'
  'segment|bugsnag|datadog|instabug|facebook)',
);
final _script = RegExp(r'<script\b|(?<![\w.])script\(', caseSensitive: false);

/// The frameworks of the iPhone app. Its tests also use XCTest.
const _frameworks = {
  'SwiftUI',
  'Foundation',
  'CryptoKit',
  'AVFoundation',
  'UIKit',
  'StoreKit',
};
final _import = RegExp(r'^\s*(?:@\w+\s+)*import\s+(?:\w+\s+)?(\w+)');
final _foreignPackage = RegExp(
  r'(?:^|/)(?:Package\.swift|Package\.resolved|Podfile(?:\.lock)?|Cartfile)$|'
  r'\.xcframework/',
);
final _otherPlatform = RegExp(
  r'^apps/chairside_flutter/(?:android|ios|linux|macos|web|windows)/|'
  r'(?:^|/)AndroidManifest\.xml$|\.gradle(?:\.kts)?$',
);

/// Every secret, tracker, hosted font, package, and platform that has no place
/// here.
List<String> zeroBannedVendorsAndSecrets(RepositoryFiles files) => [
  for (final path in files.paths) ...[
    if (_secretFile.hasMatch(path))
      '$path: This kind of file holds secrets. Take it out.',
    if (path.startsWith('ios/') && _foreignPackage.hasMatch(path))
      '$path: The app uses no packages by others.',
    if (_otherPlatform.hasMatch(path))
      '$path: Chairside is made for iPhone and iPad only.',
    if (path == 'ios/project.yml' && _hasPackages(files.text(path)))
      '$path: The app uses no packages by others.',
    if (path == 'pubspec.lock')
      for (final name in _packages(files.text(path)).keys)
        if (_followingPackage.hasMatch(name))
          '$path: $name reports on readers. Leave it out.',
    if (_isText(path)) ..._bannedLines(path, files.text(path)),
  ],
];

bool _isText(String path) =>
    !const {'.png', '.ttf', '.woff2'}.contains(p.posix.extension(path));

Iterable<String> _bannedLines(String path, String text) sync* {
  for (final MapEntry(key: kind, value: pattern) in _secrets.entries) {
    for (final match in pattern.allMatches(text)) {
      yield '$path:${_lineAt(text, match.start)}: This looks like $kind. '
          'Take it out, and replace it wherever it is in use.';
    }
  }
  final isPage = path.endsWith('.md');
  final isApp = path.startsWith('ios/Chairside/') && path.endsWith('.swift');
  final isSite =
      path.startsWith('apps/chairside_site/') && !path.contains('/test/');
  final keyPattern = isPage ? _keyWithValue : _keyInAddress;
  final hasKey = keyPattern.hasMatch(text);
  final hasStoredPrompt = _storedPrompt.hasMatch(text);
  final hasFollowers = _hasFollower(text);
  final hasScript = isSite && _script.hasMatch(text);
  if (!hasKey && !hasStoredPrompt && !hasFollowers && !hasScript && !isApp) {
    return;
  }
  final isTest = isApp && path.contains('/Tests/');
  for (final (index, line) in text.split('\n').indexed) {
    // A page may say what must not be done.
    if (hasKey && keyPattern.hasMatch(line)) {
      yield '$path:${index + 1}: A key belongs in a header, not in an address.';
    }
    if (hasStoredPrompt && _storedPrompt.hasMatch(line)) {
      yield '$path:${index + 1}: Gemini must not store what it is asked. '
          'Send "store": false.';
    }
    if (hasFollowers) {
      for (final domain in _followersIn(line)) {
        yield '$path:${index + 1}: $domain follows readers around. '
            'Leave it out.';
      }
    }
    if (hasScript && _script.hasMatch(line)) {
      yield '$path:${index + 1}: The website runs no scripts.';
    }
    if (isApp) {
      final name = _import.firstMatch(line)?[1];
      if (name != null &&
          !_frameworks.contains(name) &&
          !(isTest && (name == 'XCTest' || name == 'Chairside'))) {
        yield '$path:${index + 1}: The app does not use $name.';
      }
    }
  }
}

int _lineAt(String text, int place) =>
    '\n'.allMatches(text.substring(0, place)).length + 1;

bool _hasPackages(String project) {
  final yaml = loadYaml(project);
  if (yaml is! YamlMap) return false;
  if (yaml.containsKey('packages')) return true;
  final targets = yaml['targets'];
  return targets is YamlMap &&
      targets.values.any((target) {
        final dependencies = target is YamlMap ? target['dependencies'] : null;
        return dependencies is YamlList &&
            dependencies.any(
              (one) => one is! YamlMap || !one.containsKey('target'),
            );
      });
}

/// The packages in the lock file, with where each one comes from.
Map<String, String> _packages(String lock) {
  final yaml = loadYaml(lock);
  final packages = yaml is YamlMap ? yaml['packages'] : null;
  return {
    if (packages is YamlMap)
      for (final MapEntry(key: name, value: package) in packages.entries)
        '$name': package is YamlMap ? '${package['source']}' : '',
  };
}

/// The jobs that may write, and what. Everything else only reads.
///
/// Issues carry alerts. Pushing is for the copy of the wiki, and for the branch
/// that offers a change to the public list of corrections. Build provenance
/// uses `id-token` and `attestations` on the TestFlight release job and on the
/// website publishing workflows.
const _mayWrite = {
  'wiki-sync.yml': {'contents'},
  'daily-edition.yml': {'issues', 'contents', 'id-token', 'attestations'},
  'retraction-sweep.yml': {'issues', 'contents', 'id-token', 'attestations'},
  'spend-watchdog.yml': {'issues'},
  'editorial-override.yml': {'contents', 'id-token', 'attestations'},
  'publish-corrections.yml': {'contents', 'id-token', 'attestations'},
  'site-deploy.yml': {'id-token', 'attestations'},
  'ios-ci-release.yml': {'id-token', 'attestations'},
};

/// Every action that is not pinned, and every job that may do more than it
/// needs.
List<String> workflowShaPinningAndPermissions(RepositoryFiles files) => [
  for (final path in files.where(
    (path) =>
        path.startsWith('.github/') &&
        (path.endsWith('.yml') || path.endsWith('.yaml')) &&
        !path.startsWith('.github/ISSUE_TEMPLATE/'),
  )) ...[
    if (path.startsWith('.github/workflows/'))
      ..._workflowProblems(path, files.text(path)),
    if (path.startsWith('.github/actions/'))
      ..._untrustedInScripts(path, files.text(path)),
    ..._unpinned(path, files.text(path)),
  ],
];

final _uses = RegExp(r'^\s*(?:-\s+)?uses:\s*([^\s#]+)\s*(#.*)?$');
final _pinned = RegExp(r'^[\w.-]+/[\w./-]+@[0-9a-f]{40}$');
final _version = RegExp(r'^#\s*v?\d');
final _expression = RegExp(
  r'\$\{\{\s*(github\.event\.[\w.\-]+|github\.head_ref|inputs\.[\w.\-]+)',
);
final _secretReference = RegExp(r'secrets\.(\w+)');
final _runLine = RegExp(r'^\s*(?:-\s+)?run:\s*(.*)$');

Iterable<String> _unpinned(String path, String text) sync* {
  for (final (index, line) in text.split('\n').indexed) {
    final uses = _uses.firstMatch(line);
    if (uses == null || uses[1]!.startsWith('./')) continue;
    if (_pinned.hasMatch(uses[1]!) && _version.hasMatch(uses[2] ?? '')) {
      continue;
    }
    yield '$path:${index + 1}: Pin ${uses[1]!.split('@').first} to a commit '
        'of 40 digits, with its version in a comment.';
  }
}

Iterable<String> _workflowProblems(String path, String text) sync* {
  final yaml = loadYaml(text);
  if (yaml is! YamlMap) {
    yield '$path: This is not a workflow.';
    return;
  }
  final triggers = yaml['on'];
  if (triggers == 'pull_request_target' ||
      triggers is YamlList && triggers.contains('pull_request_target') ||
      triggers is YamlMap && triggers.containsKey('pull_request_target')) {
    yield '$path: Do not use pull_request_target.';
  }
  final permissions = yaml['permissions'];
  if (permissions is! YamlMap ||
      permissions.length != 1 ||
      permissions['contents'] != 'read') {
    yield '$path: Start with permissions: contents: read.';
  }
  final jobs = yaml['jobs'];
  final allowed = _mayWrite[p.posix.basename(path)] ?? const <String>{};
  if (jobs is YamlMap) {
    for (final MapEntry(key: name, value: job) in jobs.entries) {
      if (job is! YamlMap) continue;
      final rights = job['permissions'];
      if (rights is YamlMap) {
        for (final MapEntry(key: scope, value: access) in rights.entries) {
          if (access != 'read' &&
              access != 'none' &&
              !allowed.contains(scope)) {
            yield '$path: The job $name may not have $scope: $access.';
          }
        }
      } else if (rights != null) {
        yield '$path: The job $name may not have $rights.';
      }
      if (job.containsKey('environment')) continue;
      if (job['secrets'] == 'inherit') {
        yield '$path: The job $name hands over every secret. Name the ones it '
            'needs.';
      }
      // A workflow of ours takes a secret only into jobs with an environment,
      // because this check reads that workflow too.
      final callsOurs = '${job['uses']}'.startsWith('./.github/workflows/');
      final secrets = {
        for (final MapEntry(key: part, value: content) in job.entries)
          if (!(callsOurs && part == 'secrets'))
            for (final match in _secretReference.allMatches(
              jsonEncode(content),
            ))
              match[1]!,
      }..remove('GITHUB_TOKEN');
      for (final secret in secrets) {
        yield '$path: The job $name reads $secret without naming an '
            'environment.';
      }
    }
  }
  yield* _untrustedInScripts(path, text);
}

/// Text that anybody can write must not become part of a script.
Iterable<String> _untrustedInScripts(String path, String text) sync* {
  int? scriptIndent;
  for (final (index, line) in text.split('\n').indexed) {
    final indent = line.length - line.trimLeft().length;
    final run = _runLine.firstMatch(line);
    if (run != null) {
      scriptIndent = line.indexOf('run:');
    } else if (scriptIndent == null ||
        line.trim().isNotEmpty && indent <= scriptIndent) {
      scriptIndent = null;
      continue;
    }
    for (final match in _expression.allMatches(line)) {
      yield '$path:${index + 1}: Pass ${match[1]} through env. In a script it '
          'could run as code.';
    }
  }
}

/// Every font without a digest, a license, or a notice, and every package
/// without a notice.
List<String> fontsAndNoticesIntegrity(RepositoryFiles files) {
  const folder = 'assets/fonts';
  const noticesPath = 'THIRD_PARTY_NOTICES.md';
  final list = files.settings<Object?>('$folder/fonts.json', jsonDecode);
  final notices = files.text(noticesPath);
  final fonts = <String, String>{};
  final licenses = <String>[];
  if (list case {'families': final List<Object?> families}) {
    for (final family in families) {
      if (family case {
        'license_file': final String license,
        'files': final List<Object?> members,
      }) {
        licenses.add('$folder/$license');
        for (final member in members) {
          if (member case {
            'path': final String path,
            'sha256': final String digest,
          }) {
            fonts['$folder/$path'] = digest;
          }
        }
      }
    }
  }
  String digestOf(String path) => '${sha256.convert(files.bytes(path))}';
  final known = fonts.values.toSet();
  final listed = {
    for (final row in RegExp(
      r'^\| `([a-z0-9_]+)` \|',
      multiLine: true,
    ).allMatches(notices))
      row[1]!,
  };
  final hosted = {
    if (files.hasFile('pubspec.lock'))
      for (final MapEntry(key: name, value: source) in _packages(
        files.text('pubspec.lock'),
      ).entries)
        if (source == 'hosted') name,
  };
  return [
    for (final path in files.where(
      (path) => const {
        '.ttf',
        '.otf',
        '.woff',
        '.woff2',
      }.contains(p.posix.extension(path)),
    ))
      if (!known.contains(digestOf(path)))
        '$path is not a font from $folder/fonts.json.',
    for (final MapEntry(key: path, value: digest) in fonts.entries) ...[
      if (!files.hasFile(path))
        '$path is missing.'
      else if (digestOf(path) != digest)
        '$path does not match its digest.',
      if (!notices.contains('| `$path` | `$digest` |'))
        '$noticesPath does not list $path with its digest.',
    ],
    for (final path in licenses)
      if (!files.hasFile(path) ||
          !files
              .text(path)
              .contains(RegExp('SIL Open Font License', caseSensitive: false)))
        '$path does not hold the SIL Open Font License.',
    for (final name in hosted)
      if (!listed.contains(name))
        '$noticesPath does not list the package $name.',
    for (final name in listed)
      if (!hosted.contains(name))
        '$noticesPath lists the package $name, which is not used.',
  ];
}
