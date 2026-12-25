import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import 'launch.dart';

/// Everything that the website is built from.
@immutable
final class SiteInputs {
  /// Creates the inputs.
  const SiteInputs({
    required this.launch,
    required this.tokens,
    required this.sources,
    required this.corrections,
    required this.styles,
    required this.headerRules,
    required this.assets,
    required this.now,
  });

  /// Reads the inputs from the repository at [root].
  ///
  /// [now] is the build time. It only sets when `security.txt` expires.
  factory SiteInputs.read(Directory root, {required DateTime now}) {
    File file(String path) =>
        File(p.join(root.path, p.joinAll(path.split('/'))));
    const site = 'apps/chairside_site';
    return SiteInputs(
      launch: LaunchSettings.parse(
        file('$site/launch.json').readAsStringSync(),
      ),
      tokens: DesignTokens.parse(
        file('config/design_tokens.json').readAsStringSync(),
      ),
      sources: SourceRegistry.parse(
        file('config/sources.json').readAsStringSync(),
      ),
      corrections: CorrectionsLog.parse(
        file('config/corrections.json').readAsStringSync(),
      ),
      styles: [
        for (final name in ['tokens.g.css', 'site.css'])
          file('$site/web/styles/$name').readAsStringSync(),
      ].join('\n'),
      headerRules: file('edge/site_headers').readAsBytesSync(),
      assets: {
        for (final name in _rootFiles)
          '/$name': file('$site/web/assets/$name').readAsBytesSync(),
        for (final name in _fontFiles)
          '/fonts/$name': file('$site/web/fonts/$name').readAsBytesSync(),
      },
      now: now.toUtc(),
    );
  }

  static const _rootFiles = [
    'apple-touch-icon.png',
    'favicon.svg',
    'social-card.png',
  ];

  static const _fontFiles = [
    'ChairsideDisplay-Variable.woff2',
    'ChairsideFigures-Variable.woff2',
    'ChairsideText-Variable.woff2',
  ];

  /// What changes as Chairside launches.
  final LaunchSettings launch;

  /// The colors, sizes, and shapes.
  final DesignTokens tokens;

  /// The public sources with their credits and terms.
  final SourceRegistry sources;

  /// Published corrections and retractions.
  final CorrectionsLog corrections;

  /// The whole style sheet.
  final String styles;

  /// The header rules for Cloudflare.
  final Uint8List headerRules;

  /// Files that are copied as they are, by path on the site.
  final Map<String, Uint8List> assets;

  /// The build time in UTC.
  final DateTime now;

  /// The same inputs with other [launch] settings or [corrections].
  SiteInputs copyWith({LaunchSettings? launch, CorrectionsLog? corrections}) =>
      SiteInputs(
        launch: launch ?? this.launch,
        tokens: tokens,
        sources: sources,
        corrections: corrections ?? this.corrections,
        styles: styles,
        headerRules: headerRules,
        assets: assets,
        now: now,
      );
}

/// Finds the top folder of the Chairside repository starting at [from].
///
/// Defaults to [Directory.current] when [from] is omitted, and throws a
/// [StateError] when no repository root is found above the starting folder.
Directory findRepositoryRoot([Directory? from]) {
  for (
    var folder = (from ?? Directory.current).absolute;
    ;
    folder = folder.parent
  ) {
    if (File(p.join(folder.path, 'config', 'design_tokens.json'))
        .existsSync()) {
      return folder;
    }
    if (folder.path == folder.parent.path) {
      throw StateError('This is not inside the Chairside repository.');
    }
  }
}
