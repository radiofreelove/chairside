import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';

import '../site_inputs.dart';
import '../site_page.dart';

/// The whole document around one page: head, header, content, and footer.
class PageFrame extends StatelessComponent {
  /// Creates the document for [page].
  const PageFrame({
    required this.page,
    required this.inputs,
    required this.stylesPath,
    super.key,
  });

  /// The page to show.
  final SitePage page;

  /// What the website is built from.
  final SiteInputs inputs;

  /// The address of the style sheet, which names its content.
  final String stylesPath;

  @override
  Component build(BuildContext context) {
    final surfaces = inputs.tokens.webPalettes;
    String surface(PaletteId look) => surfaces[look]![WebSurface.page].hex;
    return Document(
      title: page.title,
      lang: 'en',
      base: null,
      charset: 'utf-8',
      viewport: 'width=device-width, initial-scale=1',
      meta: {
        'description': page.description,
        'color-scheme': 'light dark',
        if (!page.isListed) 'robots': 'noindex',
        if (inputs.launch.appStoreId case final id?)
          'apple-itunes-app': 'app-id=$id',
      },
      head: [
        meta(
          name: 'theme-color',
          content: surface(PaletteId.daylight),
          attributes: const {'media': '(prefers-color-scheme: light)'},
        ),
        meta(
          name: 'theme-color',
          content: surface(PaletteId.evening),
          attributes: const {'media': '(prefers-color-scheme: dark)'},
        ),
        for (final font in const ['Display', 'Text'])
          link(
            rel: 'preload',
            href: '/fonts/Chairside$font-Variable.woff2',
            type: 'font/woff2',
            as: 'font',
            attributes: const {'crossorigin': ''},
          ),
        link(rel: 'stylesheet', href: stylesPath),
        const link(rel: 'icon', href: '/favicon.svg', type: 'image/svg+xml'),
        const link(rel: 'apple-touch-icon', href: '/apple-touch-icon.png'),
        if (page.isListed) ...[
          link(rel: 'canonical', href: page.url),
          ..._sharing(),
        ],
      ],
      body: .fragment([
        const a(href: '#main', classes: 'skip-link', [
          .text('Skip to the main content'),
        ]),
        _SiteHeader(page: page),
        Component.element(
          tag: 'main',
          id: 'main',
          attributes: const {'tabindex': '-1'},
          children: [page.build(inputs)],
        ),
        _SiteFooter(page: page, inputs: inputs),
      ]),
    );
  }

  List<Component> _sharing() {
    const picture = '${AppLinks.site}/social-card.png';
    return [
      for (final (name, content) in [
        ('og:type', 'website'),
        ('og:site_name', AppCopy.mastheadTitle),
        ('og:title', page.title),
        ('og:description', page.description),
        ('og:url', page.url),
        ('og:image', picture),
        ('og:image:width', '1200'),
        ('og:image:height', '630'),
        (
          'og:image:alt',
          'Chairside. Six cancer research stories at most. Then rest. Window '
              'light falls across a folded page.',
        ),
      ])
        meta(content: content, attributes: {'property': name}),
      const meta(name: 'twitter:card', content: 'summary_large_image'),
    ];
  }
}

class _SiteHeader extends StatelessComponent {
  const _SiteHeader({required this.page});

  final SitePage page;

  static const _links = [
    SitePage.editorialStandards,
    SitePage.corrections,
    SitePage.about,
    SitePage.support,
  ];

  @override
  Component build(BuildContext context) => header(classes: 'site-header', [
    const a(href: '/', classes: 'wordmark', [.text(AppCopy.mastheadTitle)]),
    nav(
      attributes: const {'aria-label': 'Main'},
      [
        ul(classes: 'site-links', [
          for (final link in _links) li([_pageLink(link, current: page)]),
        ]),
      ],
    ),
  ]);
}

class _SiteFooter extends StatelessComponent {
  const _SiteFooter({required this.page, required this.inputs});

  final SitePage page;
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) {
    final repository = inputs.launch.sourceRepoUrl;
    return footer(classes: 'site-footer', [
      nav(
        attributes: const {'aria-label': 'All pages'},
        [
          ul(classes: 'site-links', [
            for (final link in SitePage.values)
              if (link.isListed) li([_pageLink(link, current: page)]),
          ]),
        ],
      ),
      // Search engines read who publishes the site from these attributes.
      // The usual way is a script element, and this site has none.
      div(
        classes: 'publisher',
        attributes: const {
          'itemscope': '',
          'itemtype': 'https://schema.org/Organization',
        },
        [
          const link(
            href: '${AppLinks.site}/',
            attributes: {'itemprop': 'url'},
          ),
          p([
            const span(
              attributes: {'itemprop': 'name'},
              [.text(AppCopy.mastheadTitle)],
            ),
            const .text(
              ' is educational news about cancer research. It is not medical '
              'advice. Bring any questions to your care team, and in an '
              'emergency in the United States, call 911.',
            ),
          ]),
          p([
            const a(
              href: 'mailto:${AppLinks.reportEmail}',
              attributes: {'itemprop': 'email'},
              [.text(AppLinks.reportEmail)],
            ),
            if (repository != null) ...[
              const .text(' '),
              a(
                href: repository,
                attributes: const {'itemprop': 'sameAs'},
                const [.text('Source code on GitHub')],
              ),
            ],
          ]),
        ],
      ),
      const p(classes: 'credit', [
        .text(
          'iPhone and iPad are trademarks of Apple Inc., registered in the '
          'U.S. and other countries. App Store is a service mark of Apple '
          'Inc., registered in the U.S. and other countries.',
        ),
      ]),
    ]);
  }
}

Component _pageLink(SitePage link, {required SitePage current}) => a(
  href: link.path,
  attributes: {if (link == current) 'aria-current': 'page'},
  [.text(link.linkText)],
);
