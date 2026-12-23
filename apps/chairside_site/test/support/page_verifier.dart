import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';

/// Checks the built website the way a strict reviewer would.
///
/// Every method returns plain sentences about what is wrong, and an empty list
/// when nothing is.
final class PageVerifier {
  /// Creates a verifier for the built [site], a map from path to file.
  PageVerifier(this.site);

  final Map<String, Uint8List> site;

  /// The pages in the build.
  Iterable<String> get pages =>
      site.keys.where((path) => path.endsWith('.html'));

  /// What is wrong with the page at [path].
  List<String> problemsOf(String path) {
    final text = utf8.decode(site[path]!);
    final page = parse(text);
    return [
      ..._forbiddenCode(text, page),
      ..._head(path, page),
      ..._headings(page),
      ..._landmarks(page),
      ..._references(page),
      ..._controls(page),
      ..._images(page),
      ..._links(path, page),
      ..._wording(page),
    ];
  }

  /// The file that Cloudflare serves for [path], or null.
  ///
  /// This follows `html_handling: auto-trailing-slash`. A path that would
  /// first be redirected counts as missing, because our own links should go
  /// straight to the page.
  String? fileFor(String path) {
    if (path == '/') {
      return site.containsKey('/index.html') ? '/index.html' : null;
    }
    if (path.endsWith('.html')) return null;
    if (site.containsKey(path)) return path;
    return site.containsKey('$path.html') ? '$path.html' : null;
  }

  static List<String> _forbiddenCode(String text, Document page) => [
    if (text.toLowerCase().contains('<script')) 'It has a script.',
    if (text.toLowerCase().contains('javascript:')) 'It has a script address.',
    for (final name in ['style', 'base', 'iframe', 'object', 'embed', 'form'])
      if (page.querySelector(name) != null) 'It has a <$name> element.',
    for (final element in page.querySelectorAll('*'))
      for (final attribute in element.attributes.keys)
        if ('$attribute'.toLowerCase() case final name
            when name == 'style' || name.startsWith('on'))
          'A <${element.localName}> has the attribute $name.',
  ];

  List<String> _head(String path, Document page) {
    final title = page.querySelector('head > title')?.text ?? '';
    String? meta(String name) =>
        page.querySelector('meta[name="$name"]')?.attributes['content'];
    String? property(String name) =>
        page.querySelector('meta[property="$name"]')?.attributes['content'];
    final canonical = page
        .querySelector('link[rel="canonical"]')
        ?.attributes['href'];
    final description = meta('description') ?? '';
    final isNotFound = path == '/404.html';
    final url =
        AppLinks.site +
        (path == '/index.html' ? '/' : path.replaceFirst('.html', ''));
    final image = Uri.tryParse(property('og:image') ?? '');
    return [
      if (page.documentElement?.attributes['lang'] != 'en')
        'The page does not say that it is in English.',
      if (title.isEmpty || title.length > 65)
        'The title has ${title.length} characters.',
      if (description.length < 50 || description.length > 160)
        'The description has ${description.length} characters.',
      if (meta('viewport') != 'width=device-width, initial-scale=1')
        'The viewport is wrong, or stops readers from zooming.',
      if (isNotFound) ...[
        if (canonical != null) 'The not-found page has a canonical address.',
        if (meta('robots') != 'noindex') 'Search engines may list this page.',
      ] else ...[
        if (canonical != url) 'The canonical address is $canonical, not $url.',
        if (meta('robots') != null) 'The page hides from search engines.',
        if (property('og:url') != url) 'og:url is not $url.',
        if (property('og:title') != title) 'og:title is not the title.',
        if (property('og:description') != description)
          'og:description is not the description.',
        if (image == null ||
            image.origin != AppLinks.site ||
            fileFor(image.path) == null)
          'og:image does not lead to a file.',
        if ((property('og:image:alt') ?? '').isEmpty) 'og:image has no text.',
      ],
    ];
  }

  static List<String> _headings(Document page) {
    final problems = <String>[];
    var level = 0;
    var topHeadings = 0;
    for (final heading in page.querySelectorAll('h1, h2, h3, h4, h5, h6')) {
      final next = int.parse(heading.localName!.substring(1));
      if (next == 1) topHeadings++;
      if (heading.text.trim().isEmpty) problems.add('An <h$next> is empty.');
      if (next > level + 1) {
        problems.add('"${heading.text.trim()}" jumps from h$level to h$next.');
      }
      level = next;
    }
    if (topHeadings != 1) problems.add('It has $topHeadings <h1> headings.');
    return problems;
  }

  static List<String> _landmarks(Document page) {
    final firstLink = page.body?.querySelector('a');
    final target = firstLink?.attributes['href'] ?? '';
    final navs = page.querySelectorAll('nav');
    final navNames = {for (final nav in navs) nav.attributes['aria-label']};
    return [
      for (final name in ['header', 'main', 'footer'])
        if (page.body!.children.where((e) => e.localName == name).length != 1)
          'The body does not have exactly one <$name>.',
      if (!(firstLink?.classes.contains('skip-link') ?? false) ||
          !target.startsWith('#') ||
          page.getElementById(target.substring(1))?.localName != 'main')
        'The first link does not skip to the main content.',
      if (navs.isEmpty) 'It has no navigation.',
      if (navNames.contains(null) || navNames.length != navs.length)
        'Two navigation areas share a name, or one has none.',
      if (navs
          .expand((nav) => nav.querySelectorAll('[aria-current="page"]'))
          .any((link) => link.attributes['href'] == null))
        'The current page is marked on something that is not a link.',
    ];
  }

  static List<String> _references(Document page) {
    final ids = <String>{};
    final problems = <String>[];
    for (final element in page.querySelectorAll('[id]')) {
      if (!ids.add(element.id)) problems.add('The id "${element.id}" repeats.');
    }
    for (final attribute in [
      'for',
      'aria-labelledby',
      'aria-describedby',
      'aria-controls',
      'aria-details',
    ]) {
      for (final element in page.querySelectorAll('[$attribute]')) {
        for (final id in element.attributes[attribute]!.split(' ')) {
          if (!ids.contains(id)) {
            problems.add('$attribute points to "$id", which does not exist.');
          }
        }
      }
    }
    return problems;
  }

  static List<String> _controls(Document page) {
    bool isNamed(Element control) =>
        (control.attributes['aria-label']?.isNotEmpty ?? false) ||
        control.attributes.containsKey('aria-labelledby') ||
        page
            .querySelectorAll('label')
            .any((label) => label.attributes['for'] == control.id);
    bool isGrouped(Element control) {
      for (Element? at = control.parent; at != null; at = at.parent) {
        if (at.localName == 'fieldset') {
          return at.children.firstOrNull?.localName == 'legend' &&
              at.children.first.text.trim().isNotEmpty;
        }
      }
      return false;
    }

    return [
      for (final control in page.querySelectorAll(
        'input, textarea, select',
      )) ...[
        if (control.id.isEmpty || !isNamed(control))
          'The control "${control.id}" has no label.',
        if (control.attributes['type'] == 'radio' && !isGrouped(control))
          'The choice "${control.id}" is not in a named group.',
      ],
      for (final summary in page.querySelectorAll('summary'))
        if (summary.text.trim().isEmpty) 'A <summary> has no text.',
      for (final element in page.querySelectorAll('[tabindex]'))
        if (!const {'0', '-1'}.contains(element.attributes['tabindex']))
          'A <${element.localName}> changes the tab order.',
      for (final region in page.querySelectorAll('section'))
        if (!region.attributes.containsKey('aria-labelledby') &&
            !region.attributes.containsKey('aria-label'))
          'A <section> has no name.',
    ];
  }

  static List<String> _images(Document page) => [
    for (final image in page.querySelectorAll('img'))
      if (!image.attributes.containsKey('alt')) 'An image has no text.',
    for (final drawing in page.querySelectorAll('svg'))
      if (drawing.attributes['aria-hidden'] != 'true' &&
          (drawing.attributes['aria-label'] ?? '').isEmpty)
        'A drawing is neither hidden nor named.',
  ];

  List<String> _links(String path, Document page) {
    final problems = <String>[];
    void check(String? address, String where) {
      if (address == null || address.isEmpty) {
        problems.add('A $where has no address.');
        return;
      }
      if (address.startsWith('#')) {
        if (page.getElementById(address.substring(1)) == null) {
          problems.add('$address leads nowhere.');
        }
        return;
      }
      if (address.startsWith('/')) {
        final url = Uri.parse(address);
        final file = fileFor(url.path);
        if (file == null) {
          problems.add('$address leads to no file.');
        } else if (url.fragment.isNotEmpty &&
            parse(utf8.decode(site[file]!)).getElementById(url.fragment) ==
                null) {
          problems.add('$address leads to no place on that page.');
        }
        return;
      }
      if (address.startsWith('mailto:')) {
        if (!address.startsWith('mailto:${AppLinks.reportEmail}')) {
          problems.add('$address is not our address.');
        }
        return;
      }
      if (!isPlainHttpsUrl(address)) {
        problems.add('$address is not a safe link.');
      } else if (Uri.parse(address).origin == AppLinks.site &&
          !address.startsWith(AppLinks.editionUrl) &&
          where == 'link') {
        problems.add('$address should be a link inside the site.');
      }
    }

    for (final link in page.querySelectorAll('a')) {
      check(link.attributes['href'], 'link');
      final words = link.text.trim().toLowerCase();
      if (words.isEmpty && link.attributes['aria-label'] == null) {
        problems.add('A link to ${link.attributes['href']} has no words.');
      }
      if (const {
        'here',
        'click here',
        'read more',
        'more',
        'link',
      }.contains(words)) {
        problems.add('A link says only "$words".');
      }
      if (link.attributes.containsKey('target')) {
        problems.add('The link "$words" opens a new window.');
      }
    }
    for (final link in page.querySelectorAll('link')) {
      check(
        link.attributes['href'],
        // A canonical address and microdata are for machines, and they need
        // the full address.
        link.attributes['rel'] == 'canonical' ||
                link.attributes.containsKey('itemprop')
            ? 'full address'
            : 'file link',
      );
    }
    for (final image in page.querySelectorAll('img')) {
      check(image.attributes['src'], 'image');
    }
    return problems;
  }

  static List<String> _wording(Document page) {
    final problems = <String>[];
    void check(String text) {
      for (final problem in houseStyleProblems(text)) {
        problems.add('A $problem in "${text.trim()}".');
      }
    }

    void walk(Node node) {
      if (node is Text) check(node.text);
      if (node is Element) {
        for (final name in ['alt', 'aria-label', 'content', 'title']) {
          check(node.attributes[name] ?? '');
        }
      }
      node.nodes.forEach(walk);
    }

    page.nodes.forEach(walk);
    return problems;
  }
}
