import 'dart:io';

import 'package:chairside_site/chairside_site.dart';
import 'package:path/path.dart' as p;

/// Builds the zero-JS Chairside static site into `apps/chairside_site/build/site`.
Future<void> main(List<String> args) async {
  var repoRoot = Directory.current.path;
  if (!File(p.join(repoRoot, 'config', 'site.json')).existsSync()) {
    repoRoot = p.normalize(p.join(repoRoot, '..', '..'));
  }
  final outDir = p.join(repoRoot, 'apps', 'chairside_site', 'build', 'site');
  await ChairsideSiteBuilder(repoRoot: repoRoot).build(outDir);
  stdout.writeln('Built 9 zero-JS Chairside routes to $outDir');
}
