import 'package:jaspr/server.dart';

import 'contact.dart';
import 'html.dart';
import 'launch.dart';

/// The social card shown when a page is shared, 1200 by 630 pixels.
const socialCardPath = '/social-card.png';

/// What the social card says, for readers who cannot see it.
const socialCardAlt =
    'Chairside: calm daily cancer research news. Six plain-language stories at most, '
    'each checked against its source and approved by a person.';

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
    this.inFooter = false,
    this.lastModified = policiesUpdatedIso,
  });

  /// URL path, for example `/privacy`.
  final String path;

  /// Output file, relative to the build directory, for example `privacy.html`.
  final String file;

  /// Page title without the site name. Empty for the home page.
  final String title;

  /// Meta description, at most about 160 characters.
  final String description;

  /// Builds the contents of `<main>` for what is public so far.
  final Component Function(Launch launch) content;

  /// Whether the page is linked from the header navigation.
  final bool inNav;

  /// Header navigation label, when [inNav] is true.
  final String? navLabel;

  /// Whether the page is listed in `sitemap.xml`. Pages left out of the
  /// sitemap (only the not-found page) are also marked noindex and have no
  /// canonical link.
  final bool inSitemap;

  /// Whether the page is linked from the footer navigation.
  final bool inFooter;

  /// When the page's content last changed, `YYYY-MM-DD`, for `sitemap.xml`.
  final String lastModified;

  String get fullTitle => title.isEmpty
      ? 'Chairside: calm daily cancer research news'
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
  required List<SitePage> footerNav,
  required String stylesheet,
  Launch launch = currentLaunch,
}) {
  final appStoreId = launch.appStoreId;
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
      if (!page.inSitemap) 'robots': 'noindex',
      'apple-itunes-app': ?(appStoreId == null ? null : 'app-id=$appStoreId'),
    },
    head: [
      if (page.inSitemap)
        el('link', attrs: {'rel': 'canonical', 'href': page.canonicalUrl}),
      el(
        'link',
        attrs: {'rel': 'icon', 'href': '/favicon.svg', 'type': 'image/svg+xml'},
      ),
      el(
        'link',
        attrs: {'rel': 'apple-touch-icon', 'href': '/apple-touch-icon.png'},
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
      el(
        'meta',
        attrs: {
          'property': 'og:image',
          'content': '$siteOrigin$socialCardPath',
        },
      ),
      el('meta', attrs: {'property': 'og:image:width', 'content': '1200'}),
      el('meta', attrs: {'property': 'og:image:height', 'content': '630'}),
      el('meta', attrs: {'property': 'og:image:alt', 'content': socialCardAlt}),
      el(
        'meta',
        attrs: {'name': 'twitter:card', 'content': 'summary_large_image'},
      ),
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
        children: [page.content(launch)],
      ),
      _footer(footerNav, launch),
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

Component _footer(List<SitePage> footerNav, Launch launch) {
  final repository = launch.sourceRepositoryUrl;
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
                for (final page in footerNav)
                  el(
                    'li',
                    children: [link(page.navLabel ?? page.title, page.path)],
                  ),
                if (repository != null)
                  el('li', children: [link('Source code', repository)]),
                el('li', children: [link(editorialEmail, editorialMailto)]),
              ],
            ),
          ],
        ),
        // Who publishes the site, for search engines, as microdata: the
        // content security policy allows no script elements, so JSON-LD is
        // not used.
        el(
          'p',
          attrs: {
            'itemscope': '',
            'itemtype': 'https://schema.org/Organization',
          },
          children: [
            t('Copyright 2026 '),
            el('span', attrs: {'itemprop': 'name'}, children: [t('Chairside')]),
            t('.'),
            el('link', attrs: {'itemprop': 'url', 'href': '/'}),
            el(
              'link',
              attrs: {'itemprop': 'logo', 'href': '/apple-touch-icon.png'},
            ),
            el('meta', attrs: {'itemprop': 'email', 'content': editorialEmail}),
          ],
        ),
        p(
          'iPhone, iPad and App Store are trademarks of Apple Inc., registered in the U.S. and '
          'other countries.',
          cls: 'legal',
        ),
      ]),
    ],
  );
}
