import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:crypto/crypto.dart';
import 'package:jaspr/server.dart';

import 'components/page_frame.dart';
import 'site_inputs.dart';
import 'site_page.dart';

/// Builds every file of the website, by path on the site.
///
/// The same inputs always give the same bytes, so a second deploy uploads
/// nothing.
Future<Map<String, Uint8List>> buildSite(SiteInputs inputs) async {
  if (!Jaspr.isInitialized) Jaspr.initializeApp();
  final styles = utf8.encode(inputs.styles);
  final stylesPath =
      '/assets/styles.${'${sha256.convert(styles)}'.substring(0, 12)}.css';
  return {
    for (final page in SitePage.values)
      page.file: await _render(
        PageFrame(page: page, inputs: inputs, stylesPath: stylesPath),
        page,
      ),
    stylesPath: styles,
    ...inputs.assets,
    '/_headers': inputs.headerRules,
    '/robots.txt': utf8.encode(_robots),
    '/sitemap.xml': utf8.encode(_sitemap()),
    '/.well-known/security.txt': utf8.encode(_securityText(inputs)),
  };
}

Future<Uint8List> _render(Component component, SitePage page) async {
  // Inside the zone below, `stdout` is already the filter.
  final realOutput = stdout;
  final response = await IOOverrides.runZoned(
    () => renderComponent(component),
    stdout: () => _WithoutScriptAdvice(realOutput),
  );
  if (response.statusCode != 200) {
    throw StateError('The page ${page.path} could not be rendered.');
  }
  return response.body;
}

const _robots =
    'User-agent: *\n'
    'Allow: /\n'
    '\n'
    'Sitemap: ${AppLinks.site}/sitemap.xml\n';

String _sitemap() => [
  '<?xml version="1.0" encoding="UTF-8"?>',
  '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
  for (final page in SitePage.values)
    if (page.isListed) '  <url><loc>${page.url}</loc></url>',
  '</urlset>',
  '',
].join('\n');

/// The contact for security reports, as RFC 9116 describes it.
///
/// It must carry an end date. It lasts one year from the build, so the site
/// has to be deployed at least once a year.
String _securityText(SiteInputs inputs) {
  final now = inputs.now;
  final expires = DateTime.utc(now.year, now.month, now.day + 365);
  final repository = inputs.launch.sourceRepoUrl;
  return [
    if (repository != null) 'Contact: $repository/security/advisories/new',
    'Contact: mailto:${AppLinks.reportEmail}',
    'Expires: ${formatUtcTimestamp(expires)}',
    'Preferred-Languages: en',
    'Canonical: ${AppLinks.site}/.well-known/security.txt',
    if (repository != null) 'Policy: $repository/security/policy',
    '',
  ].join('\n');
}

/// Drops one message from Jaspr, which advises adding a client script to
/// every page that has none. This site must never have one.
final class _WithoutScriptAdvice implements Stdout {
  _WithoutScriptAdvice(this._out);

  final Stdout _out;

  @override
  void writeln([Object? object = '']) {
    if (!'$object'.contains('no client script')) _out.writeln(object);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
    'Jaspr used an output method that this filter does not know.',
  );
}
