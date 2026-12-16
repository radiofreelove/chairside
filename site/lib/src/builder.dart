import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:jaspr/server.dart';
import 'package:path/path.dart' as p;

import 'contact.dart';
import 'launch.dart';
import 'layout.dart';
import 'site.dart';

/// What a build wrote.
final class BuildResult {
  const BuildResult(this.files, this.stylesheet);

  /// Every file written, relative to the output directory, sorted.
  final List<String> files;

  /// Path of the hashed stylesheet, for example `/assets/styles.0123456789ab.css`.
  final String stylesheet;
}

/// Builds the whole site into [outputDir].
///
/// [siteDir] is the `site` package directory (holding `web/`), and
/// [edgeDir] holds the Cloudflare `_headers` file. The output directory is
/// emptied first.
Future<BuildResult> buildSite({
  required String siteDir,
  required String edgeDir,
  required String outputDir,
  List<SitePage>? pages,
  Launch launch = currentLaunch,
}) async {
  final out = Directory(outputDir);
  if (out.existsSync()) {
    out.deleteSync(recursive: true);
  }
  out.createSync(recursive: true);
  final written = <String>[];

  void write(String relative, List<int> bytes) {
    final file = File(p.join(outputDir, relative))
      ..parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes);
    written.add(relative.replaceAll(r'\', '/'));
  }

  final webDir = p.join(siteDir, 'web');

  // Stylesheet, named by content hash so it can be cached for a year.
  final css = File(p.join(webDir, 'styles.css')).readAsBytesSync();
  final cssHash = sha256.convert(css).toString().substring(0, 12);
  final stylesheet = '/assets/styles.$cssHash.css';
  write(stylesheet.substring(1), css);

  // Every other static file in web/, unchanged.
  for (final entity in Directory(webDir).listSync(recursive: true)) {
    if (entity is! File) {
      continue;
    }
    final relative = p.relative(entity.path, from: webDir);
    if (relative == 'styles.css') {
      continue;
    }
    write(relative, entity.readAsBytesSync());
  }

  // Cloudflare response headers.
  write('_headers', File(p.join(edgeDir, '_headers')).readAsBytesSync());

  // Pages.
  final allPages = pages ?? sitePages;
  final nav = [
    for (final page in allPages)
      if (page.inNav) page,
  ];
  final footerNav = [
    for (final page in allPages)
      if (page.inFooter) page,
  ];
  if (!Jaspr.isInitialized) {
    Jaspr.initializeApp();
  }
  for (final page in allPages) {
    final result = await renderComponent(
      pageDocument(
        page,
        nav: nav,
        footerNav: footerNav,
        stylesheet: stylesheet,
        launch: launch,
      ),
    );
    if (result.statusCode != 200) {
      throw StateError('Rendering ${page.path} returned ${result.statusCode}');
    }
    write(page.file, result.body);
  }

  // Search engine files.
  final sitemap = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">');
  for (final page in allPages.where((page) => page.inSitemap)) {
    sitemap
      ..writeln('  <url>')
      ..writeln('    <loc>${page.canonicalUrl}</loc>')
      ..writeln('    <lastmod>${page.lastModified}</lastmod>')
      ..writeln('  </url>');
  }
  sitemap.writeln('</urlset>');
  write('sitemap.xml', utf8.encode(sitemap.toString()));
  write(
    'robots.txt',
    utf8.encode(
      'User-agent: *\nAllow: /\n\nSitemap: $siteOrigin/sitemap.xml\n',
    ),
  );

  written.sort();
  return BuildResult(List.unmodifiable(written), stylesheet);
}
