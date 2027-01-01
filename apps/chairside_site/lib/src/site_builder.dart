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
  ///
  /// When [edition] is provided, routes render live stories, drops, lifelines,
  /// resets, and corrections from that signed payload. Otherwise, routes read
  /// the committed seed files inside `config/`.
  const ChairsideSiteBuilder({required this.repoRoot, this.edition});

  /// Workspace root path containing `config/`, `assets/fonts/`, and `edge/`.
  final String repoRoot;

  /// Optional edition payload used to render live daily dispatches and resets.
  final EditionPayload? edition;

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
    final seededLifelines = (lifelinesJson['lifelines']! as List<Object?>)
        .map((e) => LifelineProgram.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final correctionsJson = jsonDecode(
      File(path.join(repoRoot, 'config', 'corrections.json'))
          .readAsStringSync(),
    ) as Map<String, Object?>;
    final seededCorrections = (correctionsJson['entries']! as List<Object?>)
        .map((e) => CorrectionEntry.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final seededResets =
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

    final lifelines = (edition != null && edition!.lifelines.isNotEmpty)
        ? edition!.lifelines
        : seededLifelines;
    final resets = (edition != null && edition!.resets.isNotEmpty)
        ? edition!.resets
        : seededResets;
    final corrections = edition?.corrections ?? seededCorrections;
    final stories = edition?.stories ?? const <ResearchStory>[];
    final drops = edition?.drops ?? const <PracticalDrop>[];
    final pacificPublished = _toUsPacific(
      edition?.publishedAt ?? DateTime.utc(2026, 12, 28, 12),
    );
    final editionDate = _formatIsoDate(pacificPublished);
    final dateline = _formatDateline(pacificPublished);
    final editionStamp = _formatEditionStamp(editionDate);

    final out = Directory(outDir);
    if (out.existsSync()) {
      out.deleteSync(recursive: true);
    }
    Directory(path.join(outDir, 'assets')).createSync(recursive: true);
    Directory(path.join(outDir, 'fonts')).createSync(recursive: true);
    Directory(path.join(outDir, '.well-known')).createSync(recursive: true);
    Directory(path.join(outDir, 'a2ui', 'v1')).createSync(recursive: true);

    final cssText = generateSiteStylesheet(tokens, resets: resets);
    final cssHash = (await sha256Hex(utf8.encode(cssText))).substring(0, 12);
    final cssHref = '/assets/styles.$cssHash.css';
    File(path.join(outDir, 'assets', 'styles.$cssHash.css'))
        .writeAsStringSync(cssText);
    File(path.join(outDir, 'favicon.svg')).writeAsStringSync(_faviconSvg);
    File(path.join(outDir, '.well-known', 'security.txt'))
        .writeAsStringSync(_securityTxt);
    File(path.join(repoRoot, 'config', 'chairside_a2ui_catalog.json'))
        .copySync(path.join(outDir, 'a2ui', 'v1', 'catalog.json'));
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
        title: "Chairside - Today's Edition",
        description: 'Plain-language oncology research summaries, vetted US practical lifelines, and grounded resets with zero tracking.',
        cssHref: cssHref,
        currentPath: '/',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: false,
        body: _homeBody(
          stories: stories,
          drops: drops,
          stillUsPrompt: stillUs.first,
          openCount: lifelines
              .where((l) => l.liveStatus == LifelineLiveStatus.open)
              .length,
          totalLifelines: lifelines.length,
          editionDate: editionDate,
          checkTimeLabel: edition?.pacificCheckTimeLabel,
          isCarryoverQuietDay: edition?.isCarryoverQuietDay ?? false,
        ),
      ),
      'field-guide/index.html': _pageShell(
        title: 'Chairside - Field Guide',
        description: 'Vetted US oncology assistance programs, grounded breathing resets with transcripts, and copy-ready boundary scripts.',
        cssHref: cssHref,
        currentPath: '/field-guide',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: false,
        body: _fieldGuideBody(
          lifelines: lifelines,
          resets: resets,
          scripts: scripts,
        ),
      ),
      'editorial-standards/index.html': _pageShell(
        title: 'Chairside - Editorial Standards',
        description: 'How Chairside discovers primary oncology sources, enforces deterministic checks, and keeps research honest.',
        cssHref: cssHref,
        currentPath: '/editorial-standards',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _editorialStandardsBody(),
      ),
      'about/index.html': _pageShell(
        title: 'Chairside - About and Dedication',
        description: 'Why Chairside was created for Amanda and for everyone in both chairs.',
        cssHref: cssHref,
        currentPath: '/about',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _aboutBody(siteJson),
      ),
      'corrections/index.html': _pageShell(
        title: 'Chairside - Corrections Ledger',
        description: 'Public log of Chairside corrections, retractions, and retired lifeline programs.',
        cssHref: cssHref,
        currentPath: '/corrections',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _correctionsBody(corrections),
      ),
      'accessibility/index.html': _pageShell(
        title: 'Chairside - Accessibility',
        description: 'Warm paper contrast standards, Dynamic Type support, keyboard focus rings, and reduced-motion fallbacks.',
        cssHref: cssHref,
        currentPath: '/accessibility',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _accessibilityBody(),
      ),
      'privacy/index.html': _pageShell(
        title: 'Chairside - Privacy and Edition Verification',
        description: 'Zero analytics, zero cookies, Ed25519 edition verification, and accurate Gemini log-retention disclosures.',
        cssHref: cssHref,
        currentPath: '/privacy',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _privacyBody(),
      ),
      'support/index.html': _pageShell(
        title: 'Chairside - 988 and Support',
        description: 'Immediate 911 emergency medical guidance, 24/7 988 crisis line, and Cancer Support Helpline hours.',
        cssHref: cssHref,
        currentPath: '/support',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _supportBody(),
      ),
      '404.html': _pageShell(
        title: 'Chairside - Page not found',
        description:
            'Return to Chairside Today, Field Guide, or 988 & Support.',
        cssHref: cssHref,
        currentPath: '/404.html',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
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
    required String description,
    required String cssHref,
    required String currentPath,
    required String dateline,
    required String editionStamp,
    required bool narrow,
    required Component body,
  }) {
    const navItems = <(String, String, bool)>[
      ('/', 'Today', false),
      ('/field-guide', 'Field Guide', false),
      ('/about', 'About', false),
      ('/support', '988 & Support', true),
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
            Component.element(
              tag: 'meta',
              attributes: const {
                'name': 'color-scheme',
                'content': 'light dark',
              },
            ),
            Component.element(
              tag: 'meta',
              attributes: {'name': 'description', 'content': description},
            ),
            Component.element(tag: 'title', children: [Component.text(title)]),
            Component.element(
              tag: 'link',
              attributes: const {
                'rel': 'icon',
                'href': '/favicon.svg',
                'type': 'image/svg+xml',
              },
            ),
            Component.element(
              tag: 'link',
              attributes: {'rel': 'stylesheet', 'href': cssHref},
            ),
          ],
        ),
        Component.element(
          tag: 'body',
          children: [
            Component.element(
              tag: 'a',
              classes: 'skip-link',
              attributes: const {'href': '#main-content'},
              children: [Component.text('Skip to main content')],
            ),
            Component.element(
              tag: 'header',
              classes: 'site-masthead',
              children: [
                div(classes: 'masthead-inner', [
                  div(classes: 'masthead-brand-row', [
                    Component.element(
                      tag: 'a',
                      classes: 'masthead-brand',
                      attributes: const {'href': '/'},
                      children: [
                        span(classes: 'masthead-wordmark', [
                          Component.text('Chairside'),
                        ]),
                        span(classes: 'masthead-subline', [
                          Component.text('For both chairs'),
                        ]),
                      ],
                    ),
                    span(classes: 'masthead-dateline', [
                      Component.text(dateline),
                    ]),
                  ]),
                  Component.element(
                    tag: 'nav',
                    classes: 'masthead-nav no-print',
                    attributes: const {'aria-label': 'Primary navigation'},
                    children: [
                      for (final item in navItems)
                        Component.element(
                          tag: 'a',
                          classes: item.$3
                              ? 'nav-link nav-support-pill'
                              : 'nav-link',
                          attributes: {
                            'href': item.$1,
                            if (currentPath == item.$1) 'aria-current': 'page',
                          },
                          children: [
                            if (item.$3)
                              _iconPhone(cssClass: 'nav-support-icon'),
                            span([Component.text(item.$2)]),
                          ],
                        ),
                    ],
                  ),
                ]),
              ],
            ),
            Component.element(
              tag: 'main',
              id: 'main-content',
              classes: narrow ? 'page-main-narrow' : 'page-main',
              attributes: const {'tabindex': '-1'},
              children: [body],
            ),
            Component.element(
              tag: 'footer',
              classes: 'colophon-footer',
              children: [
                div(classes: 'colophon-grid', [
                  div(classes: 'stack-xs', [
                    span(classes: 'text-headline-sm ink-primary', [
                      Component.text('Chairside'),
                    ]),
                    p(classes: 'text-body-sm ink-secondary', [
                      Component.text(
                        'Independent print-style oncology companion. Published '
                        'in small daily editions at readchairside.com.',
                      ),
                    ]),
                  ]),
                  div(classes: 'stack-xs', [
                    h2(classes: 'text-label-sm ink-primary', [
                      Component.text('Standards & Ledger'),
                    ]),
                    Component.element(
                      tag: 'a',
                      classes: 'colophon-link',
                      attributes: const {'href': '/editorial-standards'},
                      children: [Component.text('Editorial Standards')],
                    ),
                    Component.element(
                      tag: 'a',
                      classes: 'colophon-link',
                      attributes: const {'href': '/corrections'},
                      children: [Component.text('Corrections Ledger')],
                    ),
                    Component.element(
                      tag: 'a',
                      classes: 'colophon-link',
                      attributes: const {'href': '/accessibility'},
                      children: [Component.text('Accessibility')],
                    ),
                  ]),
                  div(classes: 'stack-xs', [
                    h2(classes: 'text-label-sm ink-primary', [
                      Component.text('Verification & Privacy'),
                    ]),
                    Component.element(
                      tag: 'a',
                      classes: 'colophon-link',
                      attributes: const {'href': '/privacy'},
                      children: [
                        Component.text('Privacy & Edition Verification'),
                      ],
                    ),
                    span(classes: 'text-mono-sm ink-secondary', [
                      Component.text('Edition: $editionStamp'),
                    ]),
                  ]),
                  div(classes: 'stack-xs', [
                    h2(classes: 'text-label-sm ink-primary', [
                      Component.text('Clinical Notice'),
                    ]),
                    p(classes: 'text-body-sm ink-secondary', [
                      Component.text(AppCopy.nonMedicalDisclaimer),
                    ]),
                  ]),
                ]),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Component _homeBody({
    required List<ResearchStory> stories,
    required List<PracticalDrop> drops,
    required StillUsPrompt stillUsPrompt,
    required int openCount,
    required int totalLifelines,
    required String editionDate,
    String? checkTimeLabel,
    bool isCarryoverQuietDay = false,
  }) {
    final isQuietDay = stories.isEmpty;
    final leadStory = stories.isNotEmpty ? stories.first : null;
    final extraStories = stories.length > 1
        ? stories.sublist(1)
        : const <ResearchStory>[];
    final activeDrops = drops.take(4).toList(growable: false);
    final shortDate = _formatShortDate(editionDate);

    return div(classes: 'today-stage stack-xl', [
      Component.element(
        tag: 'section',
        classes: 'opener-section',
        attributes: const {'aria-labelledby': 'opener-heading'},
        children: [
          p(classes: 'mono-kicker', [
            Component.text(
              checkTimeLabel != null
                  ? 'Morning Edition - $shortDate PT - Checked $checkTimeLabel'
                  : 'Morning Edition - $shortDate PT',
            ),
          ]),
          h1(id: 'opener-heading', classes: 'text-display-lg ink-primary', [
            Component.text(
              isQuietDay
                  ? 'A quiet edition while checked lifelines and resets stand ready'
                  : 'Plain-English oncology reading, and practical help for this week',
            ),
          ]),
          p(classes: 'text-body-lg ink-secondary prose-limit', [
            Component.text(
              'Clear oncology research summaries without the press-release '
              'gloss, paired with vetted support programs you can actually use '
              'between infusion days.',
            ),
          ]),
          if (!isQuietDay)
            Component.element(
              tag: 'fieldset',
              classes: 'control-fieldset stack-xs no-print',
              children: [
                Component.element(
                  tag: 'legend',
                  classes: 'text-label-sm ink-secondary',
                  children: [
                    Component.text(
                      'Reading lens (highlights notes for your chair)',
                    ),
                  ],
                ),
                _hiddenRadio('lens-both', 'chair-lens', checked: true),
                _hiddenRadio('lens-treatment', 'chair-lens'),
                _hiddenRadio('lens-beside', 'chair-lens'),
                div(classes: 'lens-bar', [
                  Component.element(
                    tag: 'label',
                    classes: 'lens-pill',
                    attributes: const {'for': 'lens-both'},
                    children: [Component.text('Both chairs')],
                  ),
                  Component.element(
                    tag: 'label',
                    classes: 'lens-pill',
                    attributes: const {'for': 'lens-treatment'},
                    children: [Component.text('In treatment')],
                  ),
                  Component.element(
                    tag: 'label',
                    classes: 'lens-pill',
                    attributes: const {'for': 'lens-beside'},
                    children: [Component.text('Beside someone')],
                  ),
                ]),
              ],
            ),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'newspaper-grid',
        attributes: const {'aria-labelledby': 'dispatch-heading'},
        children: [
          div(classes: 'lead-column stack-lg', [
            if (isCarryoverQuietDay)
              div(classes: 'pine-callout', [
                p(classes: 'mono-kicker mono-kicker-pine', [
                  Component.text(
                    "TODAY'S CHECK COMPLETE - $shortDate"
                    "${checkTimeLabel != null ? ', $checkTimeLabel' : ' PT'}",
                  ),
                ]),
                p(classes: 'text-body-md ink-primary', [
                  Component.text(
                    stories.any((story) => !story.retracted)
                        ? 'Checked 17 primary medical and support sources this morning; no new trials or advisories met publication criteria today. Recent verified dispatches from the past 14 days remain below.'
                        : 'Checked 17 primary medical and support sources this morning; no new trials or advisories met publication criteria today.',
                  ),
                ]),
              ]),
            if (leadStory != null)
              _buildDispatchCard(
                story: leadStory,
                editionDate: editionDate,
                headingId: 'dispatch-heading',
              )
            else
              _buildQuietLeadCard(shortDate: shortDate),
            for (final story in extraStories)
              _buildDispatchCard(story: story, editionDate: editionDate),
          ]),
          Component.element(
            tag: 'aside',
            classes: 'rail-column stack-lg',
            attributes: const {'aria-labelledby': 'pocket-guide-heading'},
            children: [
              div(classes: 'paper-card', [
                p(classes: 'mono-kicker mono-kicker-pine', [
                  Component.text('In the Pocket Guide'),
                ]),
                h2(
                  id: 'pocket-guide-heading',
                  classes: 'text-headline-sm ink-primary',
                  [
                    Component.text(
                      openCount > 0
                          ? '$openCount of $totalLifelines programs active on last check'
                          : '$totalLifelines vetted US assistance programs',
                    ),
                  ],
                ),
                p(classes: 'text-body-sm ink-secondary', [
                  Component.text(
                    'House cleaning, travel stipends, legal guides, and copay '
                    'grants with eligibility catches stated upfront.',
                  ),
                ]),
                Component.element(
                  tag: 'a',
                  classes: 'btn-primary',
                  attributes: const {'href': '/field-guide'},
                  children: [
                    span([Component.text('Open Field Guide')]),
                    _iconArrowRight(),
                  ],
                ),
              ]),
            ],
          ),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'section-ruled',
        attributes: const {'aria-labelledby': 'practical-drop-heading'},
        children: [
          div(classes: 'section-header-row', [
            h2(
              id: 'practical-drop-heading',
              classes: 'text-headline-lg ink-primary',
              [Component.text('Practical Drop - Still Us')],
            ),
            span(classes: 'text-mono-sm ink-secondary', [
              Component.text('HOUSEHOLD & BOTH CHAIRS'),
            ]),
          ]),
          if (activeDrops.isEmpty)
            div(classes: 'drop-grid', [
              div(classes: 'stack-sm', [
                h3(classes: 'text-headline-sm ink-primary', [
                  Component.text(stillUsPrompt.title),
                ]),
                p(classes: 'text-body-md ink-primary', [
                  Component.text(stillUsPrompt.body),
                ]),
              ]),
              div(classes: 'missing-callout', [
                div(classes: 'stack-xs', [
                  span(classes: 'text-label-sm ink-accent', [
                    Component.text('Skeptic note'),
                  ]),
                  p(classes: 'text-body-sm ink-primary', [
                    Component.text(
                      'Take five minutes with zero medical bags or clinic math. '
                      'It will not shorten the calendar, and it keeps room for '
                      'ordinary life.',
                    ),
                  ]),
                ]),
                Component.element(
                  tag: 'a',
                  classes: 'inline-link text-label-md',
                  attributes: const {'href': '/field-guide#boundary-shield'},
                  children: [
                    Component.text('Read the Boundary Shield reply scripts'),
                  ],
                ),
              ]),
            ])
          else
            for (final drop in activeDrops)
              if (drop.retracted)
                div(classes: 'paper-card-inset', [
                  span(classes: 'text-label-sm ink-accent', [
                    Component.text('Retracted'),
                  ]),
                  h3(classes: 'text-headline-sm ink-primary', [
                    Component.text(drop.headline),
                  ]),
                  p(classes: 'text-body-sm ink-primary', [
                    Component.text(
                      (drop.correctionNote != null &&
                              drop.correctionNote!.trim().isNotEmpty)
                          ? drop.correctionNote!
                          : 'This item has been retracted.',
                    ),
                  ]),
                ])
              else
                div(classes: 'drop-grid', [
                  div(classes: 'stack-sm', [
                    h3(classes: 'text-headline-sm ink-primary', [
                      Component.text(drop.headline),
                    ]),
                    p(classes: 'text-body-md ink-primary', [
                      Component.text(drop.body),
                    ]),
                    Component.element(
                      tag: 'a',
                      classes: 'inline-link text-mono-sm',
                      attributes: {
                        'href': drop.sourceUrl,
                        'rel': 'noopener noreferrer',
                      },
                      children: [Component.text('Read primary source')],
                    ),
                  ]),
                  div(classes: 'missing-callout', [
                    div(classes: 'stack-xs', [
                      span(classes: 'text-label-sm ink-accent', [
                        Component.text('Skeptic note'),
                      ]),
                      p(classes: 'text-body-sm ink-primary', [
                        Component.text(drop.skepticNote),
                      ]),
                    ]),
                    Component.element(
                      tag: 'a',
                      classes: 'inline-link text-label-md',
                      attributes: const {
                        'href': '/field-guide#boundary-shield',
                      },
                      children: [
                        Component.text(
                          'Read the Boundary Shield reply scripts',
                        ),
                      ],
                    ),
                  ]),
                ]),
        ],
      ),
      div(classes: 'resting-strip', [
        span(classes: 'mono-kicker', [Component.text('Finite Edition')]),
        p(classes: 'text-body-md ink-primary', [
          Component.text(AppCopy.restingEndLine),
        ]),
      ]),
    ]);
  }

  String? _lensNoteForTakeaway(ResearchStory story, StoryTakeaway takeaway) {
    final lower = takeaway.label.toLowerCase();
    if (lower.contains('beside') ||
        lower.contains('partner') ||
        lower.contains('caregiver') ||
        lower.contains('household')) {
      return 'beside';
    }
    if (lower.contains('treatment') ||
        lower.contains('patient') ||
        lower.contains('clinic') ||
        lower.contains('side effect')) {
      return 'treatment';
    }
    if (story.caregiverRelevant && !story.supportiveCare) {
      return 'beside';
    }
    if (story.supportiveCare && !story.caregiverRelevant) {
      return 'treatment';
    }
    return null;
  }

  Component _buildDispatchCard({
    required ResearchStory story,
    required String editionDate,
    String? headingId,
  }) {
    final step = story.evidenceStage.stepIndex;
    final storyDateLabel = _formatShortDate(story.publishedDate ?? editionDate);
    if (story.retracted) {
      return Component.element(
        tag: 'article',
        classes: 'dispatch-card',
        children: [
          Component.element(
            tag: 'header',
            classes: 'stack-md',
            children: [
              div(classes: 'meta-row', [
                span(classes: 'status-stamp status-paused', [
                  Component.text('Retracted'),
                ]),
                span(classes: 'text-mono-sm ink-secondary', [
                  Component.text(storyDateLabel),
                ]),
              ]),
              h2(id: headingId, classes: 'text-display-md ink-primary', [
                Component.text(story.headline),
              ]),
            ],
          ),
          div(classes: 'retraction-callout prose-limit', [
            h3(classes: 'text-label-md ink-primary', [
              Component.text('Retraction notice'),
            ]),
            p(classes: 'text-body-md ink-primary', [
              Component.text(
                story.correctionNote ?? 'This dispatch has been retracted. See the public corrections ledger for details.',
              ),
            ]),
          ]),
          Component.element(
            tag: 'footer',
            classes: 'meta-row',
            children: [
              Component.element(
                tag: 'a',
                classes: 'inline-link text-mono-sm',
                attributes: const {'href': '/corrections'},
                children: [Component.text('Open corrections ledger')],
              ),
              Component.element(
                tag: 'a',
                classes: 'inline-link text-mono-sm',
                attributes: {
                  'href': story.sourceUrl,
                  'rel': 'noopener noreferrer',
                },
                children: [
                  Component.text(
                    story.sourceCredit.isNotEmpty
                        ? story.sourceCredit
                        : 'Read primary source',
                  ),
                ],
              ),
            ],
          ),
        ],
      );
    }

    return Component.element(
      tag: 'article',
      classes: 'dispatch-card',
      children: [
        Component.element(
          tag: 'header',
          classes: 'stack-md',
          children: [
            div(classes: 'meta-row', [
              span(classes: 'stage-badge', [Component.text(story.badge)]),
              span(classes: 'text-mono-sm ink-secondary', [
                Component.text('$storyDateLabel - ONCOLOGY'),
              ]),
            ]),
            h2(id: headingId, classes: 'text-display-md ink-primary', [
              Component.text(story.headline),
            ]),
            if (story.correctionNote != null &&
                story.correctionNote!.trim().isNotEmpty)
              div(classes: 'correction-callout', [
                span(classes: 'text-label-sm ink-primary', [
                  Component.text('Correction note'),
                ]),
                p(classes: 'text-body-sm ink-primary', [
                  Component.text(story.correctionNote!),
                ]),
              ]),
            _buildEvidenceMeter(story.evidenceStage),
          ],
        ),
        div(classes: 'stack-md prose-limit', [
          div(classes: 'stack-xs', [
            h3(classes: 'text-headline-sm ink-primary', [
              Component.text('Why it matters'),
            ]),
            p(classes: 'text-body-md ink-primary', [
              Component.text(story.whyItMatters),
            ]),
          ]),
          if (story.takeaways.isNotEmpty)
            div(classes: 'takeaways-block', [
              h3(classes: 'text-label-md ink-primary', [
                Component.text('Key takeaways'),
              ]),
              Component.element(
                tag: 'ul',
                classes: 'takeaways-list text-body-md ink-primary',
                children: [
                  for (final takeaway in story.takeaways)
                    Component.element(
                      tag: 'li',
                      attributes: {
                        'data-lens-note': ?_lensNoteForTakeaway(
                          story,
                          takeaway,
                        ),
                      },
                      children: [
                        Component.element(
                          tag: 'strong',
                          children: [Component.text('${takeaway.label}: ')],
                        ),
                        Component.text(takeaway.text),
                      ],
                    ),
                ],
              ),
            ]),
          div(classes: 'missing-callout', [
            h3(classes: 'text-label-md ink-accent', [
              Component.text('What is still missing'),
            ]),
            p(classes: 'text-body-sm ink-primary', [
              Component.text(story.whatsMissing),
            ]),
          ]),
          Component.element(
            tag: 'details',
            classes: 'disclosure-box',
            children: [
              Component.element(
                tag: 'summary',
                classes: 'disclosure-summary',
                children: [
                  span([
                    Component.text(
                      'How the study worked and plain-English glossary',
                    ),
                  ]),
                  _iconChevronDown(),
                ],
              ),
              div(classes: 'disclosure-body', [
                p(classes: 'text-body-sm ink-primary', [
                  Component.element(
                    tag: 'strong',
                    children: [Component.text('Study design: ')],
                  ),
                  Component.text(story.howItWorks),
                ]),
                for (final entry in story.glossary)
                  p(classes: 'text-body-sm ink-secondary', [
                    Component.element(
                      tag: 'strong',
                      children: [Component.text('${entry.term}: ')],
                    ),
                    Component.text(entry.definition),
                  ]),
              ]),
            ],
          ),
          Component.element(
            tag: 'footer',
            classes: 'meta-row',
            children: [
              Component.element(
                tag: 'a',
                classes: 'inline-link text-mono-sm',
                attributes: {
                  'href': story.sourceUrl,
                  'rel': 'noopener noreferrer',
                },
                children: [
                  Component.text(
                    story.sourceCredit.isNotEmpty
                        ? story.sourceCredit
                        : 'Read primary source',
                  ),
                ],
              ),
              span(classes: 'text-mono-sm ink-secondary', [
                Component.text('Stage $step of 4'),
              ]),
            ],
          ),
        ]),
      ],
    );
  }

  Component _buildQuietLeadCard({required String shortDate}) {
    return Component.element(
      tag: 'article',
      classes: 'dispatch-card',
      children: [
        div(classes: 'meta-row', [
          span(classes: 'stage-badge', [Component.text('Quiet Edition')]),
          span(classes: 'text-mono-sm ink-secondary', [
            Component.text(shortDate),
          ]),
        ]),
        h2(id: 'dispatch-heading', classes: 'text-display-md ink-primary', [
          Component.text('No active research dispatches in the current window'),
        ]),
        p(classes: 'text-body-md ink-primary prose-limit', [
          Component.text(
            'When no new studies clear clinical review, Chairside holds the '
            'front page calm rather than stretching thin evidence or press '
            'releases into news.',
          ),
        ]),
        div(classes: 'missing-callout prose-limit', [
          h3(classes: 'text-label-md ink-accent', [
            Component.text('Ready right now'),
          ]),
          p(classes: 'text-body-sm ink-primary', [
            Component.text(
              'All 24 assistance lifelines, 12 grounded resets with transcripts, '
              'and Boundary Shield text scripts remain available in the Field Guide.',
            ),
          ]),
        ]),
        div(classes: 'cta-row', [
          Component.element(
            tag: 'a',
            classes: 'btn-primary',
            attributes: const {'href': '/field-guide'},
            children: [
              span([Component.text('Browse Field Guide')]),
              _iconArrowRight(),
            ],
          ),
          Component.element(
            tag: 'a',
            classes: 'btn-secondary',
            attributes: const {'href': '/editorial-standards'},
            children: [Component.text('Read editorial standards')],
          ),
        ]),
      ],
    );
  }

  Component _buildEvidenceMeter(EvidenceStage stage) {
    final step = stage.stepIndex;
    const labels = ['1. Phase 2', '2. Phase 3', '3. Guideline', '4. Approved'];
    return div(classes: 'evidence-box', [
      div(classes: 'meta-row', [
        span(classes: 'text-label-sm ink-primary', [
          Component.text('Evidence Stage'),
        ]),
        span(classes: 'text-mono-sm ink-pine', [
          Component.text('$step of 4 - ${stage.label}'),
        ]),
      ]),
      div(classes: 'evidence-segments', [
        for (var i = 1; i <= 4; i++)
          div(
            classes: i <= step
                ? 'evidence-seg evidence-seg-filled'
                : 'evidence-seg',
            const [],
          ),
      ]),
      div(classes: 'evidence-labels', [
        for (var i = 0; i < labels.length; i++)
          span(classes: (i + 1) == step ? 'evidence-label-active' : null, [
            Component.text(labels[i]),
          ]),
      ]),
    ]);
  }

  Component _fieldGuideBody({
    required List<LifelineProgram> lifelines,
    required List<GroundedReset> resets,
    required List<BoundaryScript> scripts,
  }) {
    final kidsCount = lifelines.where((l) => l.kidsOnly).length;
    return div(classes: 'field-guide-stage', [
      Component.element(
        tag: 'section',
        classes: 'stack-md',
        attributes: const {'aria-labelledby': 'fg-heading'},
        children: [
          div(classes: 'stack-xs prose-limit', [
            p(classes: 'mono-kicker', [
              Component.text('Practical Pocket Index'),
            ]),
            h1(id: 'fg-heading', classes: 'text-display-lg ink-primary', [
              Component.text('Field Guide'),
            ]),
            p(classes: 'text-body-lg ink-secondary', [
              Component.text(
                'Vetted US lifelines with eligibility catches stated upfront, '
                'field-recorder resets with readable transcripts, and boundary '
                'scripts for your phone.',
              ),
            ]),
          ]),
        ],
      ),
      Component.element(
        tag: 'nav',
        classes: 'section-jump-bar no-print',
        attributes: const {'aria-label': 'Field Guide sections'},
        children: [
          Component.element(
            tag: 'a',
            classes: 'filter-pill jump-pill',
            attributes: const {'href': '#lifelines-heading'},
            children: [
              Component.text('Practical Lifelines (${lifelines.length})'),
            ],
          ),
          Component.element(
            tag: 'a',
            classes: 'filter-pill jump-pill',
            attributes: const {'href': '#resets-heading'},
            children: [Component.text('Grounded Resets (${resets.length})')],
          ),
          Component.element(
            tag: 'a',
            classes: 'filter-pill jump-pill',
            attributes: const {'href': '#boundary-heading'},
            children: [Component.text('Boundary Shield (${scripts.length})')],
          ),
        ],
      ),
      Component.element(
        tag: 'fieldset',
        classes: 'control-fieldset filter-sticky no-print',
        children: [
          Component.element(
            tag: 'legend',
            classes: 'sr-only',
            children: [Component.text('Filter lifelines by category')],
          ),
          _hiddenRadio('cat-all', 'fg-cat', checked: true),
          _hiddenRadio('cat-house', 'fg-cat'),
          _hiddenRadio('cat-money', 'fg-cat'),
          _hiddenRadio('cat-work', 'fg-cat'),
          _hiddenRadio('cat-travel', 'fg-cat'),
          _hiddenRadio('cat-resets', 'fg-cat'),
          _hiddenRadio('cat-peer', 'fg-cat'),
          _hiddenRadio('cat-kids', 'fg-cat'),
          div(classes: 'filter-bar', [
            _filterLabel('cat-all', 'All programs (${lifelines.length})'),
            _filterLabel('cat-house', 'House & meals'),
            _filterLabel('cat-money', 'Money & bills'),
            _filterLabel('cat-work', 'Work & legal'),
            _filterLabel('cat-travel', 'Travel & flights'),
            _filterLabel('cat-resets', 'Resets & retreats'),
            _filterLabel('cat-peer', 'Peer low-pressure'),
            _filterLabel('cat-kids', 'Kids at home ($kidsCount)'),
          ]),
          p(classes: 'filter-count-note text-mono-sm ink-secondary', [
            Component.text(
              '${lifelines.length} vetted US programs across all categories.',
            ),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'stack-md',
        attributes: const {'aria-labelledby': 'lifelines-heading'},
        children: [
          h2(id: 'lifelines-heading', classes: 'text-headline-lg ink-primary', [
            Component.text('Practical Lifelines'),
          ]),
          div(classes: 'lifelines-grid', [
            for (final item in lifelines) _buildLifelineCard(item),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'section-ruled',
        attributes: const {'aria-labelledby': 'resets-heading'},
        children: [
          div(classes: 'section-header-row', [
            h2(id: 'resets-heading', classes: 'text-headline-lg ink-primary', [
              Component.text('Grounded Resets'),
            ]),
            span(classes: 'text-mono-sm ink-secondary', [
              Component.text('ANALOG FIELD RECORDER - ${resets.length} TRACKS'),
            ]),
          ]),
          Component.element(
            tag: 'input',
            id: 'pause-all-pacers',
            classes: 'sr-only',
            attributes: const {'type': 'checkbox'},
          ),
          Component.element(
            tag: 'label',
            classes: 'filter-pill master-pause-pill no-print',
            attributes: const {'for': 'pause-all-pacers'},
            children: [
              span(classes: 'pause-text-off', [
                Component.text('Pause all breathing bars'),
              ]),
              span(classes: 'pause-text-on', [
                Component.text('Resume all breathing bars'),
              ]),
            ],
          ),
          div(classes: 'stack-lg', [
            for (var i = 0; i < resets.length; i++)
              _buildResetCard(resets[i], i),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        id: 'boundary-shield',
        classes: 'section-ruled',
        attributes: const {'aria-labelledby': 'boundary-heading'},
        children: [
          div(classes: 'stack-xs prose-limit', [
            h2(
              id: 'boundary-heading',
              classes: 'text-headline-lg ink-primary',
              [Component.text('Boundary Shield')],
            ),
            p(classes: 'text-body-md ink-secondary', [
              Component.text(
                'Copy-ready text replies for fielding well-meaning relatives '
                'when you have no bandwidth left.',
              ),
            ]),
          ]),
          div(classes: 'shield-grid', [
            for (final script in scripts)
              Component.element(
                tag: 'article',
                classes: 'shield-card',
                children: [
                  h3(classes: 'text-headline-sm ink-primary', [
                    Component.text(script.title),
                  ]),
                  p(classes: 'text-body-sm ink-secondary', [
                    Component.text(script.promptHint),
                  ]),
                  p(classes: 'shield-script', [
                    Component.text(script.body.trim()),
                  ]),
                ],
              ),
          ]),
        ],
      ),
    ]);
  }

  Component _buildResetCard(GroundedReset reset, int index) {
    final trackNumber = (index + 1).toString().padLeft(2, '0');
    final durationLabel = _formatDuration(
      reset.audio?.durationSeconds ?? reset.durationSeconds,
    );
    final hasAudio = reset.audio != null;
    final modeLabel = hasAudio ? 'VOICE & PACER' : 'HORIZON PACER';
    final pauseId = 'pacer-pause-${reset.id}';

    return Component.element(
      tag: 'article',
      id: 'reset-${reset.id}',
      classes: 'recorder-card',
      children: [
        Component.element(
          tag: 'header',
          classes: 'recorder-header',
          children: [
            div(classes: 'stack-xs', [
              span(classes: 'text-mono-sm ink-secondary', [
                Component.text(
                  'TRACK $trackNumber - $durationLabel - $modeLabel',
                ),
              ]),
              h3(classes: 'text-headline-md ink-primary', [
                Component.text(reset.title),
              ]),
              p(classes: 'text-body-sm ink-secondary', [
                Component.text(reset.subtitle),
              ]),
            ]),
            span(classes: 'stage-badge', [
              Component.text(_mechanismLabel(reset.evidenceMechanism)),
            ]),
          ],
        ),
        div(classes: 'recorder-deck', [
          if (hasAudio)
            Component.element(
              tag: 'audio',
              classes: 'recorder-audio',
              attributes: {
                'controls': '',
                'preload': 'none',
                'aria-label': '${reset.title} audio reset',
              },
              children: [
                Component.element(
                  tag: 'source',
                  attributes: {'src': reset.audio!.url, 'type': 'audio/mp4'},
                ),
              ],
            )
          else
            span(classes: 'text-mono-sm ink-secondary', [
              Component.text('READABLE TRANSCRIPT & PACER READY'),
            ]),
          Component.element(
            tag: 'input',
            id: pauseId,
            classes: 'sr-only pacer-pause-input',
            attributes: const {'type': 'checkbox'},
          ),
          div(classes: 'pacer-controls', [
            span(classes: 'text-mono-sm ink-secondary', [
              Component.text(_cadenceLabel(reset.hapticPattern)),
            ]),
            Component.element(
              tag: 'label',
              classes: 'pacer-pause-label no-print',
              attributes: {
                'for': pauseId,
                'aria-label':
                    'Pause or resume breathing bar for ${reset.title}',
              },
              children: [
                span(classes: 'pause-text-off', [
                  Component.text('Pause breathing bar'),
                ]),
                span(classes: 'pause-text-on', [
                  Component.text('Resume breathing bar'),
                ]),
              ],
            ),
          ]),
          div(classes: 'pacer-track', [
            div(classes: 'pacer-fill', const []),
            Component.element(
              tag: 'div',
              classes: 'pacer-ticks',
              attributes: const {'aria-hidden': 'true'},
              children: [
                span(classes: 'pacer-tick pacer-tick-a', const []),
                span(classes: 'pacer-tick pacer-tick-b', const []),
              ],
            ),
          ]),
        ]),
        Component.element(
          tag: 'details',
          classes: 'disclosure-box',
          attributes: !hasAudio ? const {'open': ''} : null,
          children: [
            Component.element(
              tag: 'summary',
              classes: 'disclosure-summary',
              children: [
                span([
                  Component.text(
                    'Full spoken transcript (readable without audio)',
                  ),
                ]),
                _iconChevronDown(),
              ],
            ),
            div(classes: 'disclosure-body', [
              p(classes: 'text-body-md ink-primary', [
                Component.text(reset.transcript),
              ]),
            ]),
          ],
        ),
        div(classes: 'recorder-notes-grid', [
          div(classes: 'mechanism-box', [
            span(classes: 'text-label-sm ink-pine', [
              Component.text('Evidence mechanism'),
            ]),
            p(classes: 'text-body-sm ink-primary', [
              Component.text(
                '${_mechanismLabel(reset.evidenceMechanism)}. '
                '${reset.subtitle}.',
              ),
            ]),
            Component.element(
              tag: 'a',
              classes: 'inline-link text-mono-sm',
              attributes: {
                'href': reset.citationUrl,
                'rel': 'noopener noreferrer',
              },
              children: [
                Component.text('View DOI citation'),
                span(classes: 'sr-only', [
                  Component.text(' for ${reset.title}'),
                ]),
              ],
            ),
          ]),
          div(classes: 'missing-callout', [
            span(classes: 'text-label-sm ink-accent', [
              Component.text('Skeptic note'),
            ]),
            p(classes: 'text-body-sm ink-primary', [
              Component.text(reset.skepticNote),
            ]),
          ]),
        ]),
      ],
    );
  }

  Component _buildLifelineCard(LifelineProgram item) {
    final statusLabel = switch (item.liveStatus) {
      LifelineLiveStatus.open => 'Site checked: Active',
      LifelineLiveStatus.verifyOnSite => 'Check fund on site',
      _ => item.liveStatus.label,
    };
    final ctaClasses = item.liveStatus == LifelineLiveStatus.open
        ? 'btn-primary'
        : 'btn-secondary';

    return Component.element(
      tag: 'article',
      classes: 'lifeline-card',
      attributes: {
        'data-category': item.category,
        'data-kids': item.kidsOnly ? 'true' : 'false',
      },
      children: [
        div(classes: 'stack-md', [
          Component.element(
            tag: 'header',
            classes: 'lifeline-head',
            children: [
              div(classes: 'meta-row', [
                span(
                  classes: 'status-stamp status-${item.liveStatus.wireValue}',
                  [Component.text(statusLabel)],
                ),
                span(classes: 'text-mono-sm ink-secondary', [
                  Component.text('~${item.applyMinutes} min'),
                ]),
              ]),
              h3(classes: 'text-headline-md ink-primary', [
                Component.text(item.name),
              ]),
            ],
          ),
          div(classes: 'stack-sm', [
            div(classes: 'stack-xs', [
              span(classes: 'text-label-sm ink-secondary', [
                Component.text('What it actually is'),
              ]),
              p(classes: 'text-body-md ink-primary', [
                Component.text(item.whatItActuallyIs),
              ]),
            ]),
            div(classes: 'stack-xs', [
              span(classes: 'text-label-sm ink-secondary', [
                Component.text('Who really qualifies'),
              ]),
              p(classes: 'text-body-md ink-primary', [
                Component.text(item.whoReallyQualifies),
              ]),
            ]),
            div(classes: 'catch-box', [
              span(classes: 'text-label-sm ink-accent', [
                Component.text('The catch'),
              ]),
              p(classes: 'text-body-sm ink-primary', [
                Component.text(item.theCatch),
              ]),
            ]),
          ]),
        ]),
        Component.element(
          tag: 'a',
          classes: ctaClasses,
          attributes: {'href': item.url, 'rel': 'noopener noreferrer'},
          children: [Component.text('Open ${item.name}')],
        ),
      ],
    );
  }

  Component _hiddenRadio(String id, String name, {bool checked = false}) {
    return Component.element(
      tag: 'input',
      id: id,
      classes: 'sr-only',
      attributes: {'type': 'radio', 'name': name, if (checked) 'checked': ''},
    );
  }

  Component _filterLabel(String forId, String label) {
    return Component.element(
      tag: 'label',
      classes: 'filter-pill',
      attributes: {'for': forId},
      children: [Component.text(label)],
    );
  }

  Component _aboutBody(Map<String, Object?> siteJson) {
    return Component.fragment([
      Component.element(
        tag: 'section',
        classes: 'bookplate-outer',
        attributes: const {'aria-labelledby': 'dedication-heading'},
        children: [
          div(classes: 'bookplate-inner', [
            span(classes: 'mono-kicker', [
              Component.text('Ex Libris - Chairside'),
            ]),
            h1(
              id: 'dedication-heading',
              classes: 'text-display-md italic ink-primary',
              [Component.text(siteJson['dedicationHeading']! as String)],
            ),
            div(classes: 'bookplate-rule', const []),
            p(classes: 'text-body-md ink-primary prose-limit', [
              Component.text(siteJson['dedicationParagraphOne']! as String),
            ]),
            p(classes: 'text-body-md ink-secondary prose-limit', [
              Component.text(siteJson['dedicationParagraphTwo']! as String),
            ]),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        id: 'standards',
        classes: 'section-ruled',
        attributes: const {'aria-labelledby': 'about-standards-heading'},
        children: [
          h2(
            id: 'about-standards-heading',
            classes: 'text-headline-lg ink-primary',
            [Component.text('How Chairside checks sources')],
          ),
          p(classes: 'text-body-md ink-primary', [
            Component.text(
              'Every research dispatch begins with primary trial registries, '
              'peer-reviewed journals, or public regulatory and nonprofit '
              'announcements, never commercial wire press releases or '
              'supplement pitches. We state the exact Evidence Stage and list '
              'what is still unknown in a dedicated margin box.',
            ),
          ]),
          p(classes: 'text-body-md ink-primary', [
            Component.text(
              'If a day passes without a study that clears clinical review, we '
              'publish a quiet edition rather than padding the front page.',
            ),
          ]),
          Component.element(
            tag: 'a',
            classes: 'inline-link text-label-md',
            attributes: const {'href': '/editorial-standards'},
            children: [Component.text('Read full editorial standards')],
          ),
        ],
      ),
      Component.element(
        tag: 'section',
        id: 'verification',
        classes: 'two-col-grid section-ruled',
        attributes: const {'aria-label': 'Privacy and public ledger'},
        children: [
          div(classes: 'paper-card', [
            h2(classes: 'text-headline-sm ink-primary', [
              Component.text('Zero tracking'),
            ]),
            p(classes: 'text-body-sm ink-secondary', [
              Component.text(
                'No analytics pixels, no ad retargeting, no cookies, and no '
                'client-side scripts. Reading about a diagnosis at 2 a.m. stays '
                'private to your browser.',
              ),
            ]),
            Component.element(
              tag: 'a',
              classes: 'inline-link text-label-md',
              attributes: const {'href': '/privacy'},
              children: [Component.text('Privacy and verification details')],
            ),
          ]),
          div(classes: 'paper-card', [
            h2(classes: 'text-headline-sm ink-primary', [
              Component.text('Corrections ledger'),
            ]),
            p(classes: 'text-body-sm ink-secondary', [
              Component.text(
                'When a grant fund closes or a trial endpoint updates, we log '
                'the date and exact change in our public edition ledger rather '
                'than silently editing history.',
              ),
            ]),
            Component.element(
              tag: 'a',
              classes: 'inline-link text-label-md',
              attributes: const {'href': '/corrections'},
              children: [Component.text('Open corrections ledger')],
            ),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        id: 'accessibility',
        classes: 'pine-callout',
        attributes: const {'aria-labelledby': 'about-a11y-heading'},
        children: [
          h2(
            id: 'about-a11y-heading',
            classes: 'text-headline-sm ink-primary',
            [Component.text('Accessibility & Dynamic Type')],
          ),
          p(classes: 'text-body-sm ink-primary', [
            Component.text(
              'Every page reflows cleanly from 0.85x to 3.1x text scaling with '
              'minimum 52px primary touch targets and strict WCAG 2.2 AAA '
              'primary ink contrast on warm book paper.',
            ),
          ]),
          Component.element(
            tag: 'a',
            classes: 'inline-link text-label-md',
            attributes: const {'href': '/accessibility'},
            children: [Component.text('Read accessibility statement')],
          ),
        ],
      ),
    ]);
  }

  Component _editorialStandardsBody() {
    return Component.fragment([
      div(classes: 'stack-xs', [
        p(classes: 'mono-kicker', [Component.text('Editorial Policy')]),
        h1(classes: 'text-display-lg ink-primary', [
          Component.text('Editorial Standards'),
        ]),
      ]),
      p(classes: 'text-body-lg ink-secondary', [
        Component.text(
          'Chairside polls 17 primary oncology, regulatory, and supportive-care '
          'discovery sources alongside 24 weekly-checked US assistance lifelines.',
        ),
      ]),
      div(classes: 'paper-card', [
        h2(classes: 'text-headline-md ink-primary', [
          Component.text('Cross-tier isolated verification'),
        ]),
        p(classes: 'text-body-md ink-primary', [
          Component.text(
            'Drafts are checked by two fresh zero-context review sessions: '
            'verbatim quote grounding against the public source document and '
            'clinical safety auditing, paired with the applicable subsets of our '
            '82-rule deterministic catalog covering prose, numeric grounding, '
            'source verification, A2UI schema, audio, and accessibility invariants. '
            'All backend calls disable conversation and application storage and '
            'process public documents only.',
          ),
        ]),
      ]),
      div(classes: 'missing-callout', [
        h2(classes: 'text-headline-sm ink-accent', [
          Component.text('What stays out'),
        ]),
        p(classes: 'text-body-sm ink-primary', [
          Component.text(
            'Commercial press releases, supplement pitches, hospital promotions, '
            'animal-only studies, protocols without results, war metaphors, toxic '
            'positivity, and exclamation marks are blocked automatically.',
          ),
        ]),
      ]),
    ]);
  }

  Component _correctionsBody(List<CorrectionEntry> corrections) {
    return Component.fragment([
      div(classes: 'stack-xs', [
        p(classes: 'mono-kicker', [Component.text('Public Record')]),
        h1(classes: 'text-display-lg ink-primary', [
          Component.text('Corrections and Retractions'),
        ]),
      ]),
      if (corrections.isEmpty)
        div(classes: 'paper-card-inset', [
          p(classes: 'text-body-md ink-primary', [
            Component.text(
              'No retractions, corrections, or retired lifelines have been '
              'recorded yet. Every future change will appear here with its UTC '
              'date and plain-language note.',
            ),
          ]),
        ])
      else
        for (final entry in corrections)
          div(classes: 'paper-card', [
            p(classes: 'mono-kicker', [
              Component.text(
                '${_formatShortDate(entry.createdAt)} - ${_actionKindLabel(entry.actionKind)}',
              ),
            ]),
            h2(classes: 'text-headline-sm ink-primary', [
              Component.text(
                entry.targetTitle != null &&
                        entry.targetTitle!.trim().isNotEmpty
                    ? '${entry.targetTitle} (${entry.targetId})'
                    : entry.targetId,
              ),
            ]),
            p(classes: 'text-body-md ink-primary', [
              Component.text(entry.publicNote),
            ]),
          ]),
    ]);
  }

  Component _accessibilityBody() {
    return Component.fragment([
      div(classes: 'stack-xs', [
        p(classes: 'mono-kicker', [Component.text('Reading Comfort')]),
        h1(classes: 'text-display-lg ink-primary', [
          Component.text('Accessibility'),
        ]),
      ]),
      div(classes: 'paper-card', [
        h2(classes: 'text-headline-md ink-primary', [
          Component.text('Contrast and warm paper palettes'),
        ]),
        p(classes: 'text-body-md ink-primary', [
          Component.text(
            'Every Chairside palette targets WCAG 2.2 AAA primary ink contrast '
            '(at least 7.0:1), non-text border contrast (at least 3.0:1), zero '
            'pure white or black surfaces, and an anti-hospital-blue ceiling.',
          ),
        ]),
      ]),
      div(classes: 'pine-callout', [
        h2(classes: 'text-headline-sm ink-primary', [
          Component.text('Dynamic Type, motion, and touch targets'),
        ]),
        p(classes: 'text-body-sm ink-primary', [
          Component.text(
            'The iOS and iPadOS app scales text from 0.85x to 3.1x with 52pt '
            'pills, 56pt dock tabs, VoiceOver labels, Reduce Motion static '
            'fallbacks, and a left-or-right dock handedness switch.',
          ),
        ]),
      ]),
    ]);
  }

  Component _privacyBody() {
    return Component.fragment([
      div(classes: 'stack-xs', [
        p(classes: 'mono-kicker', [Component.text('Zero Tracking')]),
        h1(classes: 'text-display-lg ink-primary', [
          Component.text('Privacy & Edition Verification'),
        ]),
      ]),
      div(classes: 'paper-card', [
        h2(classes: 'text-headline-md ink-primary', [
          Component.text('Data Not Collected'),
        ]),
        p(classes: 'text-body-md ink-primary', [
          Component.text(
            'Chairside runs with zero accounts, zero analytics, zero cookies, '
            'zero scripts on the web, and zero tracking SDKs.',
          ),
        ]),
        p(classes: 'text-body-md ink-secondary', [
          Component.text(
            'The iOS app performs only two anonymous, cookieless GET requests: '
            'the Ed25519-signed daily edition manifest and optional user-tapped '
            'SHA-256-verified reset audio clips.',
          ),
        ]),
      ]),
      div(classes: 'paper-card-inset', [
        h2(classes: 'text-headline-sm ink-primary', [
          Component.text('Independent cryptographic verification'),
        ]),
        p(classes: 'text-body-sm ink-primary', [
          Component.text(
            'Every edition at readchairside.com/edition/v1/latest.json is '
            'signed with Ed25519 and verifiable offline with OpenSSL 3 against '
            'the public keys published in config/edition_keys.json on GitHub.',
          ),
        ]),
        p(classes: 'text-body-sm ink-secondary', [
          Component.text(
            'Zero user data ever touches AI. Backend editorial synthesis sends '
            'public medical and nonprofit text to Google Gemini with application '
            'and conversation storage turned off. Google retains '
            'temporary Paid Tier abuse-monitoring logs for up to 55 days before '
            'automatic deletion, and these inputs are not used for model '
            "training. Chairside's own Google AI Studio and Cloud project logging retention is set to "
            'the 7-day minimum with zero saved datasets.',
          ),
        ]),
      ]),
    ]);
  }

  Component _supportBody() {
    return Component.fragment([
      Component.element(
        tag: 'section',
        classes: 'stack-sm',
        attributes: const {'aria-labelledby': 'support-heading'},
        children: [
          p(classes: 'mono-kicker', [Component.text('Confidential - Free')]),
          h1(id: 'support-heading', classes: 'text-display-lg ink-primary', [
            Component.text('Quiet, direct help right now'),
          ]),
          p(classes: 'text-body-lg ink-secondary', [
            Component.text(
              'For either chair: whether you are in treatment, sitting beside '
              'someone who cannot sleep, or carrying more than you can hold '
              'tonight.',
            ),
          ]),
        ],
      ),
      Component.element(
        tag: 'aside',
        classes: 'missing-callout',
        attributes: const {'aria-labelledby': 'urgent-symptoms-heading'},
        children: [
          h2(
            id: 'urgent-symptoms-heading',
            classes: 'text-label-md ink-accent',
            [Component.text('Urgent medical symptoms')],
          ),
          p(classes: 'text-body-sm ink-primary', [
            Component.text(AppCopy.urgentMedicalGuidance),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'paper-card',
        attributes: const {'aria-labelledby': 'crisis-988-heading'},
        children: [
          div(classes: 'meta-row', [
            span(classes: 'mono-kicker mono-kicker-pine', [
              Component.text('24 / 7 - Call or Text'),
            ]),
            span(classes: 'text-mono-sm ink-secondary', [
              Component.text('US & Canada'),
            ]),
          ]),
          h2(
            id: 'crisis-988-heading',
            classes: 'text-headline-lg ink-primary',
            [Component.text(AppCopy.crisis988Label)],
          ),
          p(classes: 'text-body-md ink-secondary', [
            Component.text(
              'Free, confidential support from a trained counselor. You do not '
              'need to be in immediate physical danger to call or text.',
            ),
          ]),
          div(classes: 'two-col-grid', [
            Component.element(
              tag: 'a',
              classes: 'support-cta btn-primary',
              attributes: const {'href': 'tel:988'},
              children: [
                _iconPhone(cssClass: 'icon-svg-lg'),
                span([Component.text('Call 988')]),
              ],
            ),
            Component.element(
              tag: 'a',
              classes: 'support-cta btn-inset',
              attributes: const {'href': 'sms:988'},
              children: [
                _iconMessage(cssClass: 'icon-svg-lg ink-pine'),
                span([Component.text('Text 988')]),
              ],
            ),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'paper-card',
        attributes: const {'aria-labelledby': 'cancer-helpline-heading'},
        children: [
          div(classes: 'meta-row', [
            span(classes: 'mono-kicker', [
              Component.text('Oncology Social Workers & Navigators'),
            ]),
            span(classes: 'text-mono-sm ink-secondary', [
              Component.text(AppCopy.cancerHelplineNumber),
            ]),
          ]),
          h2(
            id: 'cancer-helpline-heading',
            classes: 'text-headline-lg ink-primary',
            [Component.text(AppCopy.cancerHelplineLabel)],
          ),
          p(classes: 'text-body-md ink-secondary', [
            Component.text(
              'Staffed by licensed oncology social workers and financial '
              'navigators for both patients and caregivers. Hours: '
              '${AppCopy.cancerHelplineHours}',
            ),
          ]),
          div(classes: 'two-col-grid', [
            Component.element(
              tag: 'a',
              classes: 'support-cta btn-pine',
              attributes: const {'href': 'tel:8887939355'},
              children: [
                _iconPhone(cssClass: 'icon-svg-lg'),
                span([Component.text('Call 888-793-9355')]),
              ],
            ),
            Component.element(
              tag: 'a',
              classes: 'support-cta btn-inset',
              attributes: const {'href': '/field-guide'},
              children: [
                span([Component.text('Browse financial lifelines')]),
              ],
            ),
          ]),
        ],
      ),
      div(classes: 'paper-card-inset', [
        h2(classes: 'text-headline-sm ink-primary', [
          Component.text('Contact Chairside'),
        ]),
        p(classes: 'text-body-sm ink-secondary', [
          Component.text('Editorial corrections: editorial@readchairside.com'),
        ]),
        p(classes: 'text-body-sm ink-secondary', [
          Component.text('Security reports: security@readchairside.com'),
        ]),
        p(classes: 'text-body-sm ink-secondary', [
          Component.text('Privacy questions: privacy@readchairside.com'),
        ]),
      ]),
    ]);
  }

  Component _notFoundBody() {
    return Component.fragment([
      div(classes: 'stack-xs', [
        p(classes: 'mono-kicker', [Component.text('404 - Page Not Found')]),
        h1(classes: 'text-display-lg ink-primary', [
          Component.text('Page not found'),
        ]),
      ]),
      p(classes: 'text-body-lg ink-secondary', [
        Component.text(
          'That page is not part of Chairside. You can return to Today, open '
          'the US assistance Field Guide, or view 988 and support lines.',
        ),
      ]),
      div(classes: 'cta-row', [
        Component.element(
          tag: 'a',
          classes: 'btn-primary',
          attributes: const {'href': '/'},
          children: [Component.text('Go to Today')],
        ),
        Component.element(
          tag: 'a',
          classes: 'btn-secondary',
          attributes: const {'href': '/field-guide'},
          children: [Component.text('Open Field Guide')],
        ),
        Component.element(
          tag: 'a',
          classes: 'btn-secondary',
          attributes: const {'href': '/support'},
          children: [Component.text('988 & Support')],
        ),
      ]),
    ]);
  }

  Component _iconPhone({String cssClass = 'icon-svg'}) {
    return Component.element(
      tag: 'svg',
      classes: cssClass,
      attributes: const {
        'width': '18',
        'height': '18',
        'viewBox': '0 0 24 24',
        'fill': 'none',
        'stroke': 'currentColor',
        'stroke-width': '1.8',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round',
        'aria-hidden': 'true',
      },
      children: [
        Component.element(
          tag: 'path',
          attributes: const {
            'd': 'M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72c.12.9.33 1.78.63 2.62a2 2 0 0 1-.45 2.11L8 9.73a16 16 0 0 0 6 6l1.28-1.29a2 2 0 0 1 2.11-.45c.84.3 1.72.51 2.62.63A2 2 0 0 1 22 16.92z',
          },
        ),
      ],
    );
  }

  Component _iconMessage({String cssClass = 'icon-svg'}) {
    return Component.element(
      tag: 'svg',
      classes: cssClass,
      attributes: const {
        'width': '18',
        'height': '18',
        'viewBox': '0 0 24 24',
        'fill': 'none',
        'stroke': 'currentColor',
        'stroke-width': '1.8',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round',
        'aria-hidden': 'true',
      },
      children: [
        Component.element(
          tag: 'path',
          attributes: const {
            'd':
                'M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z',
          },
        ),
      ],
    );
  }

  Component _iconArrowRight() {
    return Component.element(
      tag: 'svg',
      classes: 'icon-svg',
      attributes: const {
        'width': '18',
        'height': '18',
        'viewBox': '0 0 24 24',
        'fill': 'none',
        'stroke': 'currentColor',
        'stroke-width': '1.8',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round',
        'aria-hidden': 'true',
      },
      children: [
        Component.element(
          tag: 'path',
          attributes: const {'d': 'M5 12h14M13 6l6 6-6 6'},
        ),
      ],
    );
  }

  Component _iconChevronDown() {
    return Component.element(
      tag: 'svg',
      classes: 'icon-svg detail-chevron',
      attributes: const {
        'width': '18',
        'height': '18',
        'viewBox': '0 0 24 24',
        'fill': 'none',
        'stroke': 'currentColor',
        'stroke-width': '1.8',
        'stroke-linecap': 'round',
        'stroke-linejoin': 'round',
        'aria-hidden': 'true',
      },
      children: [
        Component.element(tag: 'path', attributes: const {'d': 'M6 9l6 6 6-6'}),
      ],
    );
  }

  String _actionKindLabel(String kind) => switch (kind) {
    'retract-story' || 'retract-item' => 'Retraction',
    'correct-story' || 'correct-item' => 'Correction',
    'retire-lifeline' => 'Retired program',
    _ => 'Ledger update',
  };

  String _mechanismLabel(String wire) => switch (wire) {
    'cyclic_sighing_rct' => 'Cyclic sighing',
    'act_cognitive_defusion' => 'Cognitive defusion',
    'threat_system_compassion' => 'Threat-system reset',
    'cbt_i_stimulus_control' => 'Sleep stimulus control',
    'evening_downshift' => 'Evening downshift',
    'somatic_pmr' => 'Muscle release',
    'dyadic_coping' => 'Partner grounding',
    _ => wire.replaceAll('_', ' '),
  };

  String _formatTimingSeconds(int ms) {
    final fixed = (ms / 1000.0).toStringAsFixed(1);
    return fixed.replaceFirst(RegExp(r'\.0$'), '');
  }

  String _cadenceLabel(HapticPattern p) {
    final inSec = _formatTimingSeconds(p.inhaleMs);
    final topSec = p.topUpInhaleMs > 0
        ? _formatTimingSeconds(p.topUpInhaleMs)
        : null;
    final exSec = _formatTimingSeconds(p.exhaleMs);
    final restSec = _formatTimingSeconds(p.pauseMs);
    if (topSec != null) {
      return 'Breathing guide: ${inSec}s+${topSec}s in, ${exSec}s out, ${restSec}s rest';
    }
    if (p.holdMs > 0) {
      final holdSec = _formatTimingSeconds(p.holdMs);
      final restSuffix = p.pauseMs > 0 ? ', ${restSec}s rest' : '';
      return 'Breathing guide: ${inSec}s in, ${holdSec}s hold, ${exSec}s out$restSuffix';
    }
    return 'Breathing guide: ${inSec}s in, ${exSec}s out, ${restSec}s rest';
  }

  String _formatDuration(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  DateTime _toUsPacific(DateTime instant) =>
      EditionPayload.toUsPacific(instant);

  String _formatIsoDate(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  String _formatDateline(DateTime dt) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${weekdays[dt.weekday - 1]}, ${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _formatShortDate(String isoDate) {
    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return isoDate;
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  String _formatEditionStamp(String isoDate) =>
      '${isoDate.replaceAll('-', '.')}-A';

  static const String _faviconSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
      '<rect width="64" height="64" rx="12" fill="#F6F1E7" stroke="#7A7062" stroke-width="2"/>'
      '<rect x="7" y="7" width="50" height="50" rx="8" fill="none" stroke="#773C00" stroke-width="1.5"/>'
      '<text x="32" y="44" text-anchor="middle" font-family="Georgia, serif" font-size="38" fill="#1C1915">C</text>'
      '</svg>\n';

  static const String _securityTxt =
      'Contact: mailto:security@readchairside.com\n'
      'Expires: 2027-12-31T00:00:00.000Z\n'
      'Preferred-Languages: en\n'
      'Canonical: https://readchairside.com/.well-known/security.txt\n'
      'Policy: https://readchairside.com/privacy\n';
}
