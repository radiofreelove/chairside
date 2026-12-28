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
    final editionDate = edition?.editionDate ?? '2026-12-28';
    final dateline = _formatDateline(editionDate);
    final editionStamp = _formatEditionStamp(editionDate);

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
        title: "Chairside - Today's Edition",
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
          hasLiveEdition: edition != null,
        ),
      ),
      'field-guide/index.html': _pageShell(
        title: 'Chairside - Field Guide',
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
        currentPath: '/editorial-standards',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _editorialStandardsBody(),
      ),
      'about/index.html': _pageShell(
        title: 'Chairside - About and Dedication',
        currentPath: '/about',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _aboutBody(siteJson),
      ),
      'corrections/index.html': _pageShell(
        title: 'Chairside - Corrections Ledger',
        currentPath: '/corrections',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _correctionsBody(corrections),
      ),
      'accessibility/index.html': _pageShell(
        title: 'Chairside - Accessibility',
        currentPath: '/accessibility',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _accessibilityBody(),
      ),
      'privacy/index.html': _pageShell(
        title: 'Chairside - Privacy and Edition Verification',
        currentPath: '/privacy',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _privacyBody(),
      ),
      'support/index.html': _pageShell(
        title: 'Chairside - 988 and Support',
        currentPath: '/support',
        dateline: dateline,
        editionStamp: editionStamp,
        narrow: true,
        body: _supportBody(),
      ),
      '404.html': _pageShell(
        title: 'Chairside - Page not found',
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
    required bool hasLiveEdition,
  }) {
    final isQuietDay = hasLiveEdition && stories.isEmpty;
    final leadStory = stories.isNotEmpty ? stories.first : null;
    final extraStories = stories.length > 1
        ? stories.sublist(1)
        : const <ResearchStory>[];
    final leadDrop = drops.isNotEmpty ? drops.first : null;
    final shortDate = _formatShortDate(editionDate);

    return div(classes: 'today-stage stack-xl', [
      Component.element(
        tag: 'section',
        classes: 'opener-section',
        attributes: const {'aria-labelledby': 'opener-heading'},
        children: [
          p(classes: 'mono-kicker', [
            Component.text('Morning Edition - $shortDate'),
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
          div(classes: 'stack-xs no-print', [
            p(classes: 'text-label-sm ink-secondary', [
              Component.text('Reading lens (highlights notes for your chair)'),
            ]),
            _hiddenRadio('lens-both', 'chair-lens', checked: true),
            _hiddenRadio('lens-treatment', 'chair-lens'),
            _hiddenRadio('lens-beside', 'chair-lens'),
            Component.element(
              tag: 'div',
              classes: 'lens-bar',
              attributes: const {
                'role': 'radiogroup',
                'aria-label': 'Reading lens',
              },
              children: [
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
              ],
            ),
          ]),
        ],
      ),
      Component.element(
        tag: 'section',
        classes: 'newspaper-grid',
        attributes: const {'aria-labelledby': 'dispatch-heading'},
        children: [
          div(classes: 'lead-column stack-lg', [
            if (leadStory != null)
              _buildDispatchCard(
                story: leadStory,
                shortDate: shortDate,
                headingId: 'dispatch-heading',
              )
            else if (isQuietDay)
              _buildQuietLeadCard(shortDate: shortDate)
            else
              _buildEditorialDispatchPreview(shortDate: shortDate),
            for (final story in extraStories)
              _buildDispatchCard(story: story, shortDate: shortDate),
          ]),
          Component.element(
            tag: 'aside',
            classes: 'rail-column stack-lg',
            attributes: const {'aria-label': 'Edition status and pocket guide'},
            children: [
              div(classes: 'paper-card-inset', [
                p(classes: 'mono-kicker', [
                  Component.text('Quiet Edition State'),
                ]),
                h3(classes: 'text-headline-sm ink-primary', [
                  Component.text('Quiet research day'),
                ]),
                p(classes: 'text-body-sm ink-secondary', [
                  Component.text(
                    'When no new studies clear clinical review, Chairside holds '
                    'the page calm instead of padding it with filler. Checked '
                    'lifelines and grounded resets remain ready below.',
                  ),
                ]),
              ]),
              div(classes: 'paper-card', [
                p(classes: 'mono-kicker mono-kicker-pine', [
                  Component.text('In the Pocket Guide'),
                ]),
                h3(classes: 'text-headline-sm ink-primary', [
                  Component.text(
                    openCount > 0
                        ? '$openCount of $totalLifelines programs open for intake'
                        : '$totalLifelines vetted US assistance programs',
                  ),
                ]),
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
          div(classes: 'drop-grid', [
            div(classes: 'stack-sm', [
              h3(classes: 'text-headline-sm ink-primary', [
                Component.text(leadDrop?.headline ?? stillUsPrompt.title),
              ]),
              p(classes: 'text-body-md ink-primary', [
                Component.text(leadDrop?.body ?? stillUsPrompt.body),
              ]),
            ]),
            div(classes: 'missing-callout', [
              div(classes: 'stack-xs', [
                span(classes: 'text-label-sm ink-accent', [
                  Component.text('Skeptic note'),
                ]),
                p(classes: 'text-body-sm ink-primary', [
                  Component.text(
                    leadDrop?.skepticNote ??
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

  Component _buildDispatchCard({
    required ResearchStory story,
    required String shortDate,
    String? headingId,
  }) {
    final step = story.evidenceStage.stepIndex;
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
                Component.text('$shortDate - ONCOLOGY'),
              ]),
            ]),
            h2(id: headingId, classes: 'text-display-md ink-primary', [
              Component.text(story.headline),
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
                  for (var i = 0; i < story.takeaways.length; i++)
                    Component.element(
                      tag: 'li',
                      attributes: {
                        if (i == 0) 'data-lens-note': 'treatment',
                        if (i == 1) 'data-lens-note': 'beside',
                      },
                      children: [
                        Component.element(
                          tag: 'strong',
                          children: [
                            Component.text('${story.takeaways[i].label}: '),
                          ],
                        ),
                        Component.text(story.takeaways[i].text),
                      ],
                    ),
                ],
              ),
            ]),
          Component.element(
            tag: 'aside',
            classes: 'missing-callout',
            children: [
              h3(classes: 'text-label-md ink-accent', [
                Component.text('What is still missing'),
              ]),
              p(classes: 'text-body-sm ink-primary', [
                Component.text(story.whatsMissing),
              ]),
            ],
          ),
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
          Component.text('No new research dispatches cleared review today'),
        ]),
        p(classes: 'text-body-md ink-primary prose-limit', [
          Component.text(
            'When a day brings only press releases, early lab findings, or '
            'studies with unanswered safety checks, Chairside publishes a quiet '
            'edition rather than stretching thin evidence into news.',
          ),
        ]),
        div(classes: 'missing-callout prose-limit', [
          h3(classes: 'text-label-md ink-accent', [
            Component.text('Ready offline right now'),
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

  Component _buildEditorialDispatchPreview({required String shortDate}) {
    return Component.element(
      tag: 'article',
      classes: 'dispatch-card',
      children: [
        Component.element(
          tag: 'header',
          classes: 'stack-md',
          children: [
            div(classes: 'meta-row', [
              span(classes: 'stage-badge', [Component.text('Phase 3 Trial')]),
              span(classes: 'text-mono-sm ink-secondary', [
                Component.text('$shortDate - ONCOLOGY'),
              ]),
            ]),
            h2(id: 'dispatch-heading', classes: 'text-display-md ink-primary', [
              Component.text(
                'Structured walking during adjuvant chemotherapy reduced severe fatigue scores',
              ),
            ]),
            _buildEvidenceMeter(EvidenceStage.phase3Rct),
          ],
        ),
        div(classes: 'stack-md prose-limit', [
          div(classes: 'stack-xs', [
            h3(classes: 'text-headline-sm ink-primary', [
              Component.text('Why it matters'),
            ]),
            p(classes: 'text-body-md ink-primary', [
              Component.text(
                'Most patients are told to "stay active if you can," which is '
                'vague enough to feel like another chore on a hard Tuesday. '
                'Clinical trials increasingly test smaller routines: short '
                'flat-ground walks scaled down whenever counts or nausea spike.',
              ),
            ]),
          ]),
          div(classes: 'takeaways-block', [
            h3(classes: 'text-label-md ink-primary', [
              Component.text('Key takeaways'),
            ]),
            Component.element(
              tag: 'ul',
              classes: 'takeaways-list text-body-md ink-primary',
              children: [
                Component.element(
                  tag: 'li',
                  attributes: const {'data-lens-note': 'treatment'},
                  children: [
                    Component.text(
                      'For the patient chair: symptom-paced walking plans adjust '
                      'effort downward during infusion week rather than forcing '
                      'a fixed step count.',
                    ),
                  ],
                ),
                Component.element(
                  tag: 'li',
                  attributes: const {'data-lens-note': 'beside'},
                  children: [
                    Component.text(
                      'For the partner chair: walking the first five minutes '
                      'together keeps momentum steady without turning rest days '
                      'into a lecture.',
                    ),
                  ],
                ),
                Component.element(
                  tag: 'li',
                  children: [
                    Component.text(
                      'Every published dispatch links directly to the primary '
                      'registry or journal record and states its exact stage.',
                    ),
                  ],
                ),
              ],
            ),
          ]),
          Component.element(
            tag: 'aside',
            classes: 'missing-callout',
            children: [
              h3(classes: 'text-label-md ink-accent', [
                Component.text('What is still missing'),
              ]),
              p(classes: 'text-body-sm ink-primary', [
                Component.text(
                  'Always check safe activity thresholds with your oncology team '
                  'if you have neuropathy, low platelets, fever, or new shortness '
                  'of breath. Live daily editions are signed and published at '
                  'readchairside.com/edition/v1/latest.json.',
                ),
              ]),
            ],
          ),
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
                    children: [Component.text('Editorial method: ')],
                  ),
                  Component.text(
                    'Every live dispatch starts from public peer-reviewed '
                    'journals, NCI, Cochrane, or regulatory registries and '
                    'passes 82 deterministic editorial checks before publication.',
                  ),
                ]),
                p(classes: 'text-body-sm ink-secondary', [
                  Component.element(
                    tag: 'strong',
                    children: [Component.text('Adjuvant: ')],
                  ),
                  Component.text(
                    'Treatment given after primary surgery to lower the chance '
                    'of cancer returning. ',
                  ),
                  Component.element(
                    tag: 'strong',
                    children: [Component.text('Progression-free survival: ')],
                  ),
                  Component.text(
                    'The length of time before cancer grows on scans or worsens.',
                  ),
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
                attributes: const {
                  'href':
                      'https://www.cancer.gov/news-events/cancer-currents-blog',
                  'rel': 'noopener noreferrer',
                },
                children: [
                  Component.text('National Cancer Institute - Primary source'),
                ],
              ),
              Component.element(
                tag: 'a',
                classes: 'inline-link text-mono-sm',
                attributes: const {'href': '/privacy'},
                children: [Component.text('Verify signed edition')],
              ),
            ],
          ),
        ]),
      ],
    );
  }

  Component _buildEvidenceMeter(EvidenceStage stage) {
    final step = stage.stepIndex;
    const labels = ['Phase 2', 'Phase 3 RCT', 'Guideline', 'Approved'];
    return Component.element(
      tag: 'div',
      classes: 'evidence-box',
      attributes: {
        'aria-label': 'Evidence stage: ${stage.label}, $step of 4 stages',
      },
      children: [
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
      ],
    );
  }

  Component _fieldGuideBody({
    required List<LifelineProgram> lifelines,
    required List<GroundedReset> resets,
    required List<BoundaryScript> scripts,
  }) {
    final leadReset = resets.first;
    final audioUrl =
        leadReset.audio?.url ??
        'https://readchairside.com/audio/v1/${leadReset.id}.m4a';
    final durationLabel = _formatDuration(leadReset.durationSeconds);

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
      _hiddenRadio('cat-all', 'fg-cat', checked: true),
      _hiddenRadio('cat-house', 'fg-cat'),
      _hiddenRadio('cat-money', 'fg-cat'),
      _hiddenRadio('cat-work', 'fg-cat'),
      _hiddenRadio('cat-travel', 'fg-cat'),
      _hiddenRadio('cat-resets', 'fg-cat'),
      _hiddenRadio('cat-peer', 'fg-cat'),
      _hiddenRadio('cat-kids', 'fg-cat'),
      Component.element(
        tag: 'input',
        id: 'kids-toggle',
        classes: 'sr-only',
        attributes: const {'type': 'checkbox'},
      ),
      div(classes: 'filter-sticky no-print', [
        Component.element(
          tag: 'div',
          classes: 'filter-bar',
          attributes: const {
            'role': 'group',
            'aria-label': 'Filter lifelines by category',
          },
          children: [
            _filterLabel('cat-all', 'All ${lifelines.length}'),
            _filterLabel('cat-house', 'House & meals'),
            _filterLabel('cat-money', 'Money & bills'),
            _filterLabel('cat-work', 'Work & legal'),
            _filterLabel('cat-travel', 'Travel & flights'),
            _filterLabel('cat-resets', 'Resets & retreats'),
            _filterLabel('cat-peer', 'Peer low-pressure'),
            _filterLabel('cat-kids', 'Kids at home'),
            Component.element(
              tag: 'label',
              classes: 'filter-pill kids-pill',
              attributes: const {'for': 'kids-toggle'},
              children: [
                _iconFamily(),
                span([Component.text(AppCopy.kidsToggleLabel)]),
              ],
            ),
          ],
        ),
      ]),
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
            tag: 'article',
            classes: 'recorder-card',
            children: [
              Component.element(
                tag: 'header',
                classes: 'recorder-header',
                children: [
                  div(classes: 'stack-xs', [
                    span(classes: 'text-mono-sm ink-secondary', [
                      Component.text('TRACK 01 - $durationLabel - AUDIO PACER'),
                    ]),
                    h3(classes: 'text-headline-md ink-primary', [
                      Component.text(leadReset.title),
                    ]),
                  ]),
                  span(classes: 'stage-badge', [
                    Component.text(
                      _mechanismLabel(leadReset.evidenceMechanism),
                    ),
                  ]),
                ],
              ),
              div(classes: 'recorder-deck', [
                Component.element(
                  tag: 'audio',
                  classes: 'recorder-audio',
                  attributes: {
                    'controls': '',
                    'preload': 'none',
                    'aria-label': '${leadReset.title} audio reset',
                  },
                  children: [
                    Component.element(
                      tag: 'source',
                      attributes: {'src': audioUrl, 'type': 'audio/mp4'},
                    ),
                  ],
                ),
                Component.element(
                  tag: 'input',
                  id: 'pacer-pause-lead',
                  classes: 'sr-only pacer-pause-input',
                  attributes: const {'type': 'checkbox'},
                ),
                div(classes: 'pacer-controls', [
                  span(classes: 'text-mono-sm ink-secondary', [
                    Component.text(_cadenceLabel(leadReset.hapticPattern)),
                  ]),
                  Component.element(
                    tag: 'label',
                    classes: 'pacer-pause-label no-print',
                    attributes: const {'for': 'pacer-pause-lead'},
                    children: [Component.text('Pause / resume bar')],
                  ),
                ]),
                div(classes: 'pacer-track', [
                  div(classes: 'pacer-fill', const []),
                ]),
              ]),
              Component.element(
                tag: 'details',
                classes: 'disclosure-box',
                attributes: const {'open': ''},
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
                      Component.text(leadReset.transcript),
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
                      '${_mechanismLabel(leadReset.evidenceMechanism)}. '
                      '${leadReset.subtitle}.',
                    ),
                  ]),
                  Component.element(
                    tag: 'a',
                    classes: 'inline-link text-mono-sm',
                    attributes: {
                      'href': leadReset.citationUrl,
                      'rel': 'noopener noreferrer',
                    },
                    children: [Component.text('View DOI citation')],
                  ),
                ]),
                div(classes: 'missing-callout', [
                  span(classes: 'text-label-sm ink-accent', [
                    Component.text('Skeptic note'),
                  ]),
                  p(classes: 'text-body-sm ink-primary', [
                    Component.text(leadReset.skepticNote),
                  ]),
                ]),
              ]),
            ],
          ),
          if (resets.length > 1)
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
                        'View all ${resets.length} grounded reset scripts',
                      ),
                    ]),
                    _iconChevronDown(),
                  ],
                ),
                div(classes: 'disclosure-body', [
                  for (var i = 1; i < resets.length; i++)
                    div(classes: 'stack-xs', [
                      span(classes: 'text-mono-sm ink-secondary', [
                        Component.text(
                          'TRACK ${(i + 1).toString().padLeft(2, '0')} - '
                          '${_formatDuration(resets[i].durationSeconds)} - '
                          '${_mechanismLabel(resets[i].evidenceMechanism)}',
                        ),
                      ]),
                      h3(classes: 'text-headline-sm ink-primary', [
                        Component.text(resets[i].title),
                      ]),
                      p(classes: 'text-body-sm ink-secondary', [
                        Component.text(resets[i].skepticNote),
                      ]),
                    ]),
                ]),
              ],
            ),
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
                  p(classes: 'shield-script', [Component.text(script.body)]),
                ],
              ),
          ]),
        ],
      ),
    ]);
  }

  Component _buildLifelineCard(LifelineProgram item) {
    final statusLabel = item.liveStatus == LifelineLiveStatus.open
        ? 'Checked live: Open'
        : item.liveStatus.label;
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
        children: [
          h2(classes: 'text-headline-lg ink-primary', [
            Component.text('How Chairside checks sources'),
          ]),
          p(classes: 'text-body-md ink-primary', [
            Component.text(
              'Every research dispatch begins with the primary trial registry '
              'or peer-reviewed manuscript, never a hospital press release or '
              'supplement summary. We state the exact Evidence Stage and list '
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
        children: [
          div(classes: 'paper-card', [
            h3(classes: 'text-headline-sm ink-primary', [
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
            h3(classes: 'text-headline-sm ink-primary', [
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
        children: [
          h2(classes: 'text-headline-sm ink-primary', [
            Component.text('Accessibility & Dynamic Type'),
          ]),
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
          'Chairside tracks 20 primary oncology, regulatory, supportive-care, '
          'and nonprofit sources and enforces 82 deterministic checks before any '
          'edition is signed and published.',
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
            'clinical safety auditing, paired with 82 deterministic Dart rules. '
            'All backend calls send store=false over public documents only.',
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
              Component.text('${entry.createdAt} - ${entry.actionKind}'),
            ]),
            h2(classes: 'text-headline-sm ink-primary', [
              Component.text(entry.targetId),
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
            'public medical and nonprofit text to Google Gemini with store=false; '
            'Paid-Tier abuse-monitoring logs stay on the 7-day minimum window '
            'and are never used for model training.',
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
          p(classes: 'mono-kicker', [
            Component.text('Confidential - Free - 24/7'),
          ]),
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
              'navigators for both patients and caregivers.',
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
      Component.element(
        tag: 'aside',
        classes: 'missing-callout',
        children: [
          p(classes: 'text-body-sm ink-primary', [
            Component.text(
              'For urgent fever, new shortness of breath, or infusion-line '
              "symptoms, call your oncology clinic's 24-hour on-call nurse line "
              'first.',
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

  Component _iconFamily() {
    return Component.element(
      tag: 'svg',
      classes: 'icon-svg-sm',
      attributes: const {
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
            'd': 'M3 10.5L12 3l9 7.5V20a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z',
          },
        ),
      ],
    );
  }

  String _mechanismLabel(String wire) => switch (wire) {
    'cyclic_sighing_rct' => 'Cyclic sighing',
    'act_cognitive_defusion' => 'Cognitive defusion',
    'threat_system_compassion' => 'Threat-system reset',
    'cbt_i_stimulus_control' => 'Sleep stimulus control',
    'somatic_pmr' => 'Muscle release',
    'dyadic_coping' => 'Partner grounding',
    _ => wire.replaceAll('_', ' '),
  };

  String _cadenceLabel(HapticPattern p) {
    final inSec = (p.inhaleMs / 1000).round();
    final topSec = (p.topUpInhaleMs / 1000).round();
    final exSec = (p.exhaleMs / 1000).round();
    if (topSec > 0) {
      return 'DOUBLE INHALE - ${inSec}s+${topSec}s IN - ${exSec}s OUT';
    }
    return 'STEADY BREATH - ${inSec}s IN - ${exSec}s OUT';
  }

  String _formatDuration(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String _formatDateline(String isoDate) {
    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return isoDate;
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
}
