import 'package:jaspr/server.dart';

import 'contact.dart';
import 'html.dart';

/// One page of the website.
final class SitePage {
  const SitePage({
    required this.path,
    required this.file,
    required this.title,
    required this.description,
    required this.content,
    this.inNav = false,
    this.navLabel,
    this.inSitemap = true,
  });

  /// URL path, for example `/privacy`.
  final String path;

  /// Output file, relative to the build directory, for example `privacy.html`.
  final String file;

  /// Page title without the site name. Empty for the home page.
  final String title;

  /// Meta description, at most about 160 characters.
  final String description;

  /// Builds the contents of `<main>`.
  final Component Function() content;

  /// Whether the page is linked from the header navigation.
  final bool inNav;

  /// Header navigation label, when [inNav] is true.
  final String? navLabel;

  /// Whether the page is listed in `sitemap.xml`.
  final bool inSitemap;

  String get fullTitle => title.isEmpty
      ? 'Chairside: quiet company in the chair'
      : '$title | Chairside';

  String get canonicalUrl => path == '/' ? '$siteOrigin/' : '$siteOrigin$path';
}

/// The full HTML document for [page].
///
/// [stylesheet] is the hashed stylesheet path, for example
/// `/assets/styles.0123456789ab.css`.
Component pageDocument(
  SitePage page, {
  required List<SitePage> nav,
  required String stylesheet,
}) {
  return Document(
    title: page.fullTitle,
    lang: 'en',
    base: null,
    viewport: 'width=device-width, initial-scale=1, viewport-fit=cover',
    meta: {
      'description': page.description,
      'color-scheme': 'light',
      'theme-color': '#FAF7F2',
      'format-detection': 'telephone=no',
    },
    head: [
      el('link', attrs: {'rel': 'canonical', 'href': page.canonicalUrl}),
      el(
        'link',
        attrs: {'rel': 'icon', 'href': '/favicon.svg', 'type': 'image/svg+xml'},
      ),
      el(
        'link',
        attrs: {
          'rel': 'preload',
          'href': '/fonts/source-serif-4-latin.woff2',
          'as': 'font',
          'type': 'font/woff2',
          'crossorigin': '',
        },
      ),
      el(
        'link',
        attrs: {
          'rel': 'preload',
          'href': '/fonts/atkinson-hyperlegible-next-latin.woff2',
          'as': 'font',
          'type': 'font/woff2',
          'crossorigin': '',
        },
      ),
      el('link', attrs: {'rel': 'stylesheet', 'href': stylesheet}),
      el('meta', attrs: {'property': 'og:type', 'content': 'website'}),
      el('meta', attrs: {'property': 'og:site_name', 'content': 'Chairside'}),
      el('meta', attrs: {'property': 'og:title', 'content': page.fullTitle}),
      el(
        'meta',
        attrs: {'property': 'og:description', 'content': page.description},
      ),
      el('meta', attrs: {'property': 'og:url', 'content': page.canonicalUrl}),
    ],
    body: Component.fragment([
      el(
        'a',
        cls: 'skip',
        attrs: {'href': '#main'},
        children: [t('Skip to content')],
      ),
      _header(page, nav),
      el(
        'main',
        id: 'main',
        attrs: {'tabindex': '-1'},
        children: [page.content()],
      ),
      _footer(),
    ]),
  );
}

/// The Chairside mark: a forest tile with a cream arc and a marigold lamp.
Component logoMark() => const Component.element(
  tag: 'svg',
  attributes: {
    'xmlns': 'http://www.w3.org/2000/svg',
    'viewBox': '0 0 64 64',
    'aria-hidden': 'true',
    'focusable': 'false',
  },
  children: [
    Component.element(
      tag: 'rect',
      attributes: {
        'width': '64',
        'height': '64',
        'rx': '14',
        'fill': '#172B21',
      },
    ),
    Component.element(
      tag: 'path',
      attributes: {
        'd': 'M42 21a14 14 0 1 0 0 22',
        'fill': 'none',
        'stroke': '#F3EBDD',
        'stroke-width': '7',
        'stroke-linecap': 'round',
      },
    ),
    Component.element(
      tag: 'circle',
      attributes: {'cx': '46', 'cy': '32', 'r': '4.5', 'fill': '#D48B32'},
    ),
  ],
);

Component _header(SitePage current, List<SitePage> nav) {
  return el(
    'header',
    cls: 'site-header',
    children: [
      wrap([
        el(
          'a',
          cls: 'brand',
          attrs: {'href': '/', 'aria-label': 'Chairside home'},
          children: [logoMark(), t('Chairside')],
        ),
        el(
          'nav',
          cls: 'site-nav',
          attrs: {'aria-label': 'Main'},
          children: [
            el(
              'ul',
              children: [
                for (final page in nav)
                  el(
                    'li',
                    children: [
                      el(
                        'a',
                        attrs: {
                          'href': page.path,
                          if (page.path == current.path) 'aria-current': 'page',
                        },
                        children: [t(page.navLabel ?? page.title)],
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ]),
    ],
  );
}

Component _footer() {
  return el(
    'footer',
    cls: 'site-footer',
    children: [
      wrap([
        p(
          'Chairside is educational news, not medical advice. Please talk with your care team '
          'before making any decision about your care.',
        ),
        el(
          'nav',
          attrs: {'aria-label': 'Footer'},
          children: [
            el(
              'ul',
              children: [
                el(
                  'li',
                  children: [
                    link('Editorial standards', '/editorial-standards'),
                  ],
                ),
                el('li', children: [link('Privacy', '/privacy')]),
                el('li', children: [link('Support', '/support')]),
                el('li', children: [link(editorialEmail, editorialMailto)]),
              ],
            ),
          ],
        ),
        p('Copyright 2026 Chairside.'),
      ]),
    ],
  );
}
