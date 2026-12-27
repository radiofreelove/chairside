import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';
import 'package:path/path.dart' as path;

import 'styles.dart';

/// Builds all 9 zero-JavaScript static HTML routes for `readchairside.com`.
final class ChairsideSiteBuilder {
  /// Creates a site builder pointing at [repoRoot].
  const ChairsideSiteBuilder({required this.repoRoot});

  /// Workspace root path containing `config/`, `assets/fonts/`, and `edge/`.
  final String repoRoot;

  /// Canonical list of all 9 output HTML files relative to the output directory.
  static const List<String> expectedRoutes = [
    'index.html',
    'field-guide/index.html',
    'editorial-standards/index.html',
    'about/index.html',
    'corrections/index.html',
    'accessibility/index.html',
    'privacy/index.html',
    'support/index.html',
    '404.html',
  ];

  /// Renders the complete static site into [outDir].
  Future<void> build(String outDir) async {
    Jaspr.initializeApp();

    final tokens = DesignTokens.fromJson(
      jsonDecode(
        File(path.join(repoRoot, 'config', 'design_tokens.json'))
            .readAsStringSync(),
      ) as Map<String, Object?>,
    );
    final siteJson = jsonDecode(
      File(path.join(repoRoot, 'config', 'site.json')).readAsStringSync(),
    ) as Map<String, Object?>;
    final lifelinesJson = jsonDecode(
      File(path.join(repoRoot, 'config', 'lifelines_seed.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final lifelines = (lifelinesJson['lifelines']! as List<Object?>)
        .map((e) => LifelineProgram.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final correctionsJson = jsonDecode(
      File(path.join(repoRoot, 'config', 'corrections.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final corrections = (correctionsJson['entries']! as List<Object?>)
        .map((e) => CorrectionEntry.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final resets =
        (jsonDecode(
              File(path.join(repoRoot, 'config', 'resets_seed.json'))
                  .readAsStringSync(),
            ) as List<Object?>)
            .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
            .toList(growable: false);
    final shieldJson = jsonDecode(
      File(path.join(repoRoot, 'config', 'shield_seed.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final scripts = (shieldJson['shield_scripts']! as List<Object?>)
        .map((e) => BoundaryScript.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final stillUs = (shieldJson['still_us_prompts']! as List<Object?>)
        .map((e) => StillUsPrompt.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);

    final out = Directory(outDir);
    if (out.existsSync()) {
      out.deleteSync(recursive: true);
    }
    Directory(path.join(outDir, 'assets')).createSync(recursive: true);
    Directory(path.join(outDir, 'fonts')).createSync(recursive: true);

    File(path.join(outDir, 'assets', 'styles.css'))
        .writeAsStringSync(generateSiteStylesheet(tokens));
    File(path.join(repoRoot, 'edge', 'site_headers'))
        .copySync(path.join(outDir, '_headers'));
    for (final woff in const [
      'Newsreader-Variable.woff2',
      'PlusJakartaSans-Variable.woff2',
      'JetBrainsMono-Variable.woff2',
    ]) {
      File(path.join(repoRoot, 'assets', 'fonts', woff))
          .copySync(path.join(outDir, 'fonts', woff));
    }

    final pages = <String, Component>{
      'index.html': _pageShell(
        title: 'Chairside - Calm oncology reading for both chairs',
        currentPath: '/',
        body: _homeBody(resets.first, scripts.first, stillUs.first),
      ),
      'field-guide/index.html': _pageShell(
        title: 'Field Guide - Chairside',
        currentPath: '/field-guide',
        body: _fieldGuideBody(lifelines),
      ),
      'editorial-standards/index.html': _pageShell(
        title: 'Editorial Standards - Chairside',
        currentPath: '/editorial-standards',
        body: _editorialStandardsBody(),
      ),
      'about/index.html': _pageShell(
        title: 'About Chairside',
        currentPath: '/about',
        body: _aboutBody(siteJson),
      ),
      'corrections/index.html': _pageShell(
        title: 'Corrections and Retractions - Chairside',
        currentPath: '/corrections',
        body: _correctionsBody(corrections),
      ),
      'accessibility/index.html': _pageShell(
        title: 'Accessibility - Chairside',
        currentPath: '/accessibility',
        body: _accessibilityBody(),
      ),
      'privacy/index.html': _pageShell(
        title: 'Privacy - Chairside',
        currentPath: '/privacy',
        body: _privacyBody(),
      ),
      'support/index.html': _pageShell(
        title: 'Support and 988 - Chairside',
        currentPath: '/support',
        body: _supportBody(),
      ),
      '404.html': _pageShell(
        title: 'Page not found - Chairside',
        currentPath: '/404.html',
        body: _notFoundBody(),
      ),
    };

    for (final entry in pages.entries) {
      final rendered = await renderComponent(entry.value, standalone: true);
      final target = File(path.join(outDir, entry.key));
      target.parent.createSync(recursive: true);
      final html = utf8.decode(rendered.body);
      final full = html.startsWith('<!DOCTYPE')
          ? html
          : '<!DOCTYPE html>\n$html';
      target.writeAsStringSync(full);
    }
  }

  Component _pageShell({
    required String title,
    required String currentPath,
    required Component body,
  }) {
    const navItems = <(String, String)>[
      ('/', 'Today'),
      ('/field-guide', 'Field Guide'),
      ('/editorial-standards', 'Standards'),
      ('/about', 'About'),
      ('/corrections', 'Corrections'),
      ('/accessibility', 'Accessibility'),
      ('/privacy', 'Privacy'),
      ('/support', '988 & Support'),
    ];
    return Component.element(
      tag: 'html',
      attributes: const {'lang': 'en'},
      children: [
        Component.element(
          tag: 'head',
          children: [
            Component.element(
              tag: 'meta',
              attributes: const {'charset': 'utf-8'},
            ),
            Component.element(
              tag: 'meta',
              attributes: const {
                'name': 'viewport',
                'content': 'width=device-width, initial-scale=1.0',
              },
            ),
            Component.element(tag: 'title', children: [Component.text(title)]),
            Component.element(
              tag: 'link',
              attributes: const {
                'rel': 'stylesheet',
                'href': '/assets/styles.css',
              },
            ),
          ],
        ),
        Component.element(
          tag: 'body',
          children: [
            Component.element(
              tag: 'div',
              classes: 'shell',
              children: [
                Component.element(
                  tag: 'a',
                  classes: 'skip-link',
                  attributes: const {'href': '#main-content'},
                  children: [Component.text('Skip to main content')],
                ),
                Component.element(
                  tag: 'header',
                  classes: 'site-header',
                  children: [
                    Component.element(
                      tag: 'a',
                      classes: 'brand',
                      attributes: const {'href': '/'},
                      children: [Component.text('Chairside')],
                    ),
                    Component.element(
                      tag: 'nav',
                      classes: 'site-nav',
                      attributes: const {'aria-label': 'Primary'},
                      children: [
                        Component.element(
                          tag: 'ul',
                          children: [
                            for (final item in navItems)
                              Component.element(
                                tag: 'li',
                                children: [
                                  Component.element(
                                    tag: 'a',
                                    attributes: {
                                      'href': item.$1,
                                      if (currentPath == item.$1)
                                        'aria-current': 'page',
                                    },
                                    children: [Component.text(item.$2)],
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                Component.element(
                  tag: 'main',
                  id: 'main-content',
                  children: [body],
                ),
                Component.element(
                  tag: 'footer',
                  classes: 'site-footer',
                  children: [
                    p([Component.text(AppCopy.nonMedicalDisclaimer)]),
                    p([
                      Component.text(
                        'Need urgent support? Call or text 988 or call Cancer Support Helpline 888-793-9355.',
                      ),
                    ]),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Component _homeBody(
    GroundedReset sampleReset,
    BoundaryScript sampleScript,
    StillUsPrompt samplePrompt,
  ) {
    return Component.fragment([
      p(classes: 'mono', [
        Component.text('ZERO-JS PUBLIC EDITION - A2UI v1.0'),
      ]),
      h1([Component.text('Calm oncology reading for both chairs')]),
      p([
        Component.text(
          'Plain-language research summaries, 24 checked US assistance programs, '
          '12 grounded nervous-system resets, and private clinic visit prep with '
          'zero tracking and zero JavaScript.',
        ),
      ]),
      Component.element(
        tag: 'fieldset',
        classes: 'lens-bar',
        children: [
          Component.element(
            tag: 'legend',
            children: [Component.text('Perspective lens preview')],
          ),
          _radioPill('lens-both', 'lens', 'Both chairs', checked: true),
          _radioPill('lens-treatment', 'lens', 'In treatment'),
          _radioPill('lens-beside', 'lens', 'Beside someone'),
        ],
      ),
      Component.element(
        tag: 'article',
        classes: 'card',
        children: [
          p(classes: 'mono', [
            Component.text('SAMPLE RESEARCH CARD - PHASE 3 RCT'),
          ]),
          h2([
            Component.text(
              'Combination regimen slowed scan growth compared with standard care.',
            ),
          ]),
          Component.element(
            tag: 'ol',
            classes: 'meter',
            attributes: const {
              'aria-label': 'Evidence stage step 2 of 4: Phase 3 RCT',
            },
            children: [
              Component.element(tag: 'li', classes: 'filled'),
              Component.element(tag: 'li', classes: 'filled'),
              Component.element(tag: 'li'),
              Component.element(tag: 'li'),
            ],
          ),
          p([
            Component.text(
              'Adults in the combination arm gained extra months before growth on scans, '
              'though overall survival follow-up remains open.',
            ),
          ]),
          Component.element(
            tag: 'details',
            children: [
              Component.element(
                tag: 'summary',
                children: [
                  Component.text(
                    'How the study worked and what is still missing',
                  ),
                ],
              ),
              p([
                Component.text(
                  'Researchers randomized adults against standard therapy and reported '
                  'progression-free survival first. Serious side effects were tracked alongside scans.',
                ),
              ]),
            ],
          ),
          Component.element(
            tag: 'details',
            children: [
              Component.element(
                tag: 'summary',
                children: [
                  Component.text('Glossary: Progression-free survival'),
                ],
              ),
              p([
                Component.text(
                  'The length of time before cancer grows on scans or worsens.',
                ),
              ]),
            ],
          ),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'card',
        children: [
          h2([Component.text('Grounded Reset preview: ${sampleReset.title}')]),
          p([Component.text(sampleReset.skepticNote)]),
          Component.element(
            tag: 'div',
            classes: 'horizon-track',
            attributes: const {'aria-hidden': 'true'},
            children: [Component.element(tag: 'div', classes: 'horizon-bar')],
          ),
          Component.element(
            tag: 'details',
            children: [
              Component.element(
                tag: 'summary',
                children: [Component.text('Read verbatim transcript')],
              ),
              p([Component.text(sampleReset.transcript)]),
            ],
          ),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'card',
        children: [
          h2([Component.text('Prep & Shield preview')]),
          p([
            Component.text(
              'Visit prep prints cleanly using @media print with zero cloud sync.',
            ),
          ]),
          Component.element(
            tag: 'pre',
            classes: 'script-pre',
            children: [Component.text(sampleScript.body)],
          ),
          div(classes: 'inset', [
            Component.element(
              tag: 'strong',
              children: [Component.text(samplePrompt.title)],
            ),
            p([Component.text(samplePrompt.body)]),
          ]),
        ],
      ),
      div(classes: 'card', [
        p(classes: 'mono', [Component.text('FINITE EDITION')]),
        p([Component.text(AppCopy.restingEndLine)]),
      ]),
    ]);
  }

  Component _radioPill(
    String id,
    String name,
    String label, {
    bool checked = false,
  }) {
    return Component.element(
      tag: 'label',
      classes: 'lens-pill',
      attributes: {'for': id},
      children: [
        Component.element(
          tag: 'input',
          id: id,
          attributes: {
            'type': 'radio',
            'name': name,
            if (checked) 'checked': '',
          },
        ),
        Component.text(label),
      ],
    );
  }

  Component _fieldGuideBody(List<LifelineProgram> lifelines) {
    return Component.element(
      tag: 'div',
      classes: 'directory-wrap',
      children: [
        h1([Component.text('US Assistance Field Guide')]),
        p([
          Component.text(
            'Twenty-four verified nonprofit and public programs. Every listing states '
            'the catch up front. Status defaults to Verify on Site until live watchdog checks run.',
          ),
        ]),
        Component.element(
          tag: 'fieldset',
          classes: 'filter-bar',
          children: [
            Component.element(
              tag: 'legend',
              children: [Component.text('Filter by category')],
            ),
            _filterRadio('cat-all', 'All', checked: true),
            _filterRadio('cat-house', 'House and meals'),
            _filterRadio('cat-money', 'Money and bills'),
            _filterRadio('cat-work', 'Work and legal'),
            _filterRadio('cat-travel', 'Travel and flights'),
            _filterRadio('cat-resets', 'Resets and retreats'),
            _filterRadio('cat-peer', 'Peer groups'),
            _filterRadio('cat-kids', 'Kids at home'),
            Component.element(
              tag: 'label',
              classes: 'filter-pill',
              attributes: const {'for': 'kids-toggle'},
              children: [
                Component.element(
                  tag: 'input',
                  id: 'kids-toggle',
                  attributes: const {'type': 'checkbox'},
                ),
                Component.text(AppCopy.kidsToggleLabel),
              ],
            ),
          ],
        ),
        Component.element(
          tag: 'div',
          classes: 'lifeline-list',
          children: [
            for (final item in lifelines)
              Component.element(
                tag: 'article',
                classes: 'card lifeline-card',
                attributes: {
                  'data-category': item.category,
                  'data-kids': item.kidsOnly ? 'true' : 'false',
                },
                children: [
                  Component.element(
                    tag: 'span',
                    classes: 'status-pill status-${item.liveStatus.wireValue}',
                    children: [
                      Component.element(
                        tag: 'span',
                        attributes: const {'aria-hidden': 'true'},
                        children: [
                          Component.text(_statusGlyph(item.liveStatus)),
                        ],
                      ),
                      Component.text(item.liveStatus.label),
                    ],
                  ),
                  h2([Component.text(item.name)]),
                  p([Component.text(item.whatItActuallyIs)]),
                  p([
                    Component.element(
                      tag: 'strong',
                      children: [Component.text('Who qualifies: ')],
                    ),
                    Component.text(item.whoReallyQualifies),
                  ]),
                  div(classes: 'inset', [
                    Component.element(
                      tag: 'strong',
                      children: [Component.text('The catch: ')],
                    ),
                    Component.text(item.theCatch),
                  ]),
                  p(classes: 'mono', [
                    Component.text(
                      'Estimated form time: ${item.applyMinutes} minutes',
                    ),
                  ]),
                  Component.element(
                    tag: 'a',
                    classes: 'cta-link cta-secondary',
                    attributes: {
                      'href': item.url,
                      'rel': 'noopener noreferrer',
                    },
                    children: [Component.text('Visit ${item.name}')],
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  String _statusGlyph(LifelineLiveStatus status) => switch (status) {
    LifelineLiveStatus.open => '●',
    LifelineLiveStatus.waitlistSeasonal => '▲',
    LifelineLiveStatus.paused => '■',
    LifelineLiveStatus.verifyOnSite => '◇',
  };

  Component _filterRadio(String id, String label, {bool checked = false}) {
    return Component.element(
      tag: 'label',
      classes: 'filter-pill',
      attributes: {'for': id},
      children: [
        Component.element(
          tag: 'input',
          id: id,
          attributes: {
            'type': 'radio',
            'name': 'lifeline-cat',
            if (checked) 'checked': '',
          },
        ),
        Component.text(label),
      ],
    );
  }

  Component _editorialStandardsBody() {
    return Component.fragment([
      h1([Component.text('Editorial Standards')]),
      p([
        Component.text(
          'Chairside tracks 20 primary oncology, regulatory, supportive-care, and '
          'nonprofit sources and enforces 82 deterministic rules before any edition '
          'is signed and published.',
        ),
      ]),
      h2([Component.text('Same-vendor cross-tier isolated auditing')]),
      p([
        Component.text(
          'Drafting runs on gemini-helium. Verification uses two fresh zero-context '
          'Gemini sessions: isolated gemini-helium verbatim quote extraction and '
          'gemini-4-neon frontier clinical safety auditing, paired with 82 Dart rules. '
          'All calls send store=false over public medical documents only.',
        ),
      ]),
      h2([Component.text('What stays out')]),
      p([
        Component.text(
          'Commercial press releases, supplement pitches, hospital promotions, '
          'animal-only studies, protocols without results, war metaphors, toxic '
          'positivity, and exclamation marks are blocked automatically.',
        ),
      ]),
    ]);
  }

  Component _aboutBody(Map<String, Object?> siteJson) {
    return Component.fragment([
      h1([Component.text('About Chairside')]),
      p([
        Component.text(
          'Chairside brings plain-language oncology research, checked household aid, '
          'quiet resets, and clinic visit prep into one calm companion for patients '
          'and the people sitting beside them.',
        ),
      ]),
      Component.element(
        tag: 'section',
        classes: 'card',
        children: [
          h2([Component.text(siteJson['dedicationHeading']! as String)]),
          p([Component.text(siteJson['dedicationParagraphOne']! as String)]),
          p([Component.text(siteJson['dedicationParagraphTwo']! as String)]),
        ],
      ),
    ]);
  }

  Component _correctionsBody(List<CorrectionEntry> corrections) {
    return Component.fragment([
      h1([Component.text('Corrections and Retractions')]),
      if (corrections.isEmpty)
        p([
          Component.text(
            'No retractions, corrections, or retired lifelines have been recorded yet.',
          ),
        ])
      else
        for (final entry in corrections)
          div(classes: 'card', [
            p(classes: 'mono', [
              Component.text('${entry.createdAt} - ${entry.actionKind}'),
            ]),
            h2([Component.text(entry.targetId)]),
            p([Component.text(entry.publicNote)]),
          ]),
    ]);
  }

  Component _accessibilityBody() {
    return Component.fragment([
      h1([Component.text('Accessibility')]),
      p([
        Component.text(
          'Every Chairside palette targets WCAG 2.2 AAA primary ink contrast '
          '(at least 7.0:1), non-text border contrast (at least 3.0:1), zero pure '
          'white or black surfaces, and an anti-hospital-blue surface ceiling.',
        ),
      ]),
      p([
        Component.text(
          'The iOS and iPadOS app scales text from 0.85x to 3.1x with 52 dp pills, '
          '56 dp dock tabs, VoiceOver semantics, Reduce Motion static fallbacks, '
          'and a left-or-right dock handedness switch.',
        ),
      ]),
    ]);
  }

  Component _privacyBody() {
    return Component.fragment([
      h1([Component.text('Privacy')]),
      p([
        Component.text(
          'Data Not Collected. Chairside runs with zero accounts, zero analytics, '
          'zero cookies, zero JavaScript on the web, and zero tracking SDKs.',
        ),
      ]),
      p([
        Component.text(
          'The iOS app performs only two anonymous, cookieless GET requests: '
          'the Ed25519-signed daily edition manifest and optional user-tapped '
          'SHA-256-verified reset audio clips.',
        ),
      ]),
      p([
        Component.text(
          'Zero user data ever touches AI. Backend editorial synthesis in GitHub '
          'Actions sends public medical and nonprofit text to Google Gemini with '
          'store=false; Paid-Tier Google AI Studio retains operational abuse-monitoring '
          'logs for a 7-day minimum window (never used for model training).',
        ),
      ]),
    ]);
  }

  Component _supportBody() {
    return Component.fragment([
      h1([Component.text('Support and 988')]),
      div(classes: 'card', [
        h2([Component.text('Immediate crisis and oncology support')]),
        p([Component.text(AppCopy.nonMedicalDisclaimer)]),
        div(classes: 'cta-row', [
          Component.element(
            tag: 'a',
            classes: 'cta-link',
            attributes: const {'href': 'tel:988'},
            children: [Component.text('Call 988')],
          ),
          Component.element(
            tag: 'a',
            classes: 'cta-link cta-secondary',
            attributes: const {'href': 'sms:988'},
            children: [Component.text('Text 988')],
          ),
          Component.element(
            tag: 'a',
            classes: 'cta-link cta-secondary',
            attributes: const {'href': 'tel:8887939355'},
            children: [Component.text('Call 888-793-9355')],
          ),
        ]),
      ]),
      h2([Component.text('Contact Chairside')]),
      p([Component.text('Editorial corrections: editorial@readchairside.com')]),
      p([Component.text('Security reports: security@readchairside.com')]),
      p([Component.text('Privacy questions: privacy@readchairside.com')]),
    ]);
  }

  Component _notFoundBody() {
    return Component.fragment([
      h1([Component.text('Page not found')]),
      p([
        Component.text(
          'That page is not part of Chairside. You can head back to the daily '
          'sample, the US assistance guide, or 988 and support links.',
        ),
      ]),
      div(classes: 'cta-row', [
        Component.element(
          tag: 'a',
          classes: 'cta-link',
          attributes: const {'href': '/'},
          children: [Component.text('Go to Today')],
        ),
        Component.element(
          tag: 'a',
          classes: 'cta-link cta-secondary',
          attributes: const {'href': '/field-guide'},
          children: [Component.text('Open Field Guide')],
        ),
        Component.element(
          tag: 'a',
          classes: 'cta-link cta-secondary',
          attributes: const {'href': '/support'},
          children: [Component.text('988 & Support')],
        ),
      ]),
    ]);
  }
}
