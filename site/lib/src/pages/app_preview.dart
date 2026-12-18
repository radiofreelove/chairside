import 'package:chairside_model/chairside_model.dart';
import 'package:jaspr/jaspr.dart';

import '../html.dart';

/// A working preview of the Chairside reading screen, built from HTML form
/// controls and CSS only (the site's policy forbids scripts).
///
/// Every interaction is a radio button or checkbox, and the stylesheet reacts
/// with `:has()`:
///
/// - `pos-*` radios choose which card shows (Next card and Back to top),
/// - `sheet-*` and `done-*` radios open and close the four sheets,
/// - `f-*` radios in the Filter sheet filter the cards on the page,
/// - `nod-*`, `save-*` and `listen-*` checkboxes are the card actions; saving
///   adds the story to the Saved filter and to Clinic Visit Prep.
///
/// The selectors that tie these together live in `site/web/styles.css` under
/// "App preview". Their ids are fixed by the stylesheet, so change both
/// together. `tools/site_a11y` clicks through every state.

/// A story in the preview's sample edition.
///
/// The sample stories report real, published studies. Every number is taken
/// from the study's abstract, and the stories follow the same word limits and
/// language rules as published stories (see docs/editorial-rules.md).
class SampleStory {
  const SampleStory({
    required this.key,
    required this.filterId,
    required this.tag,
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.studyNotes,
    required this.studyContext,
    required this.terms,
    required this.sourceName,
    required this.sourceUrl,
  });

  /// Short key used in element ids: `a` or `b`.
  final String key;

  /// The id of the filter radio this story belongs to.
  final String filterId;
  final String tag;
  final String badge;
  final String headline;
  final String whyItMatters;
  final String studyNotes;
  final String studyContext;
  final List<(String, String)> terms;
  final String sourceName;
  final String sourceUrl;
}

/// The diagnosis filter: All Cancer Advances, the 13 cancer tags, Saved.
const previewFilters = <(String, String)>[
  ('f-all', 'All Cancer Advances'),
  ('f-breast', 'Breast'),
  ('f-lung', 'Lung'),
  ('f-gi', 'Colorectal & GI'),
  ('f-blood', 'Blood & Marrow'),
  ('f-prostate', 'Prostate'),
  ('f-gyn', 'Gynecologic'),
  ('f-melanoma', 'Melanoma'),
  ('f-kidney', 'Kidney & Bladder'),
  ('f-brain', 'Brain & CNS'),
  ('f-head-neck', 'Head & Neck'),
  ('f-sarcoma', 'Sarcoma'),
  ('f-other', 'Other & Multi-Cancer'),
  ('f-supportive', 'Supportive Care'),
  ('f-saved', 'Saved'),
];

const _randomizedTrial = (
  'Randomized trial',
  'A study in which chance decides which group each person joins, so the '
      'groups can be compared fairly.',
);

/// The sample edition. Sources: the abstracts in PubMed (PMID 40450658 and
/// PMID 28196254), read on 15 December 2026.
const sampleStories = <SampleStory>[
  SampleStory(
    key: 'a',
    filterId: 'f-gi',
    tag: 'Colorectal & GI',
    badge: 'Phase 3 trial, colon cancer',
    headline:
        'A three-year exercise program after chemotherapy helped more people '
        'treated for colon cancer stay alive and free of cancer for longer.',
    whyItMatters:
        'In a trial of 889 people who had finished surgery and chemotherapy '
        'for colon cancer, 445 were assigned to a structured exercise program '
        'and 444 received health-education materials only. Five years later, '
        '80.3 percent of the exercise group were alive and free of cancer, '
        'compared with 73.9 percent of the education group. The program ran '
        'for three years and began soon after chemotherapy ended. If you are '
        'thinking about being more active, your care team can help you plan '
        'what is safe for you.',
    studyNotes:
        'Disease-free survival counts the time people live without their '
        'cancer coming back, a new cancer, or death. Over a median of 7.9 '
        'years, the exercise group had a 28 percent lower relative risk of any '
        'of those events (hazard ratio 0.72). After eight years, 90.3 percent '
        'of the exercise group were alive, compared with 83.2 percent of the '
        'education group. The researchers describe this as consistent with '
        'longer overall survival, which was not the main measure of the trial. '
        'Muscle and joint problems were more common with exercise, in '
        '18.5 percent of people compared with 11.5 percent.',
    studyContext:
        'Phase 3 randomized trial at 55 centers, published in The New England '
        'Journal of Medicine in July 2025. People joined between 2009 and '
        '2024. Everyone had already had surgery and chemotherapy for colon '
        'cancer, so the trial does not show what exercise does during '
        'treatment or for other cancers. Funded by the Canadian Cancer Society '
        'and others; registered as NCT00819208.',
    terms: [
      (
        'Disease-free survival',
        'How long people live with no return of their cancer, no new cancer '
            'and no death from any cause.',
      ),
      (
        'Hazard ratio',
        'Compares how often something happens in one group with another over '
            'time. Below 1 means it happened less often in the first group.',
      ),
      _randomizedTrial,
    ],
    sourceName: 'The New England Journal of Medicine, July 2025',
    sourceUrl: 'https://doi.org/10.1056/NEJMoa2502760',
  ),
  SampleStory(
    key: 'b',
    filterId: 'f-supportive',
    tag: 'Supportive Care',
    badge: 'Randomized trial, hair loss during chemotherapy',
    headline:
        'Cooling the scalp during chemotherapy helped about half of women with '
        'early breast cancer keep most of their hair.',
    whyItMatters:
        'In a trial at 7 sites in the United States, women with stage 1 or 2 '
        'breast cancer were assigned to use a scalp cooling device during '
        'chemotherapy, or not. After 4 cycles of chemotherapy, 48 of 95 women '
        'who used cooling (50.5 percent) had lost less than half of their '
        'hair, compared with 0 of 47 women without it. The trial stopped early '
        'because the difference was clear. Ask your care team whether scalp '
        'cooling suits your chemotherapy.',
    studyNotes:
        'A clinician who did not know which group each woman was in judged '
        'hair loss on a standard scale. Keeping hair meant no hair loss, or '
        'loss of less than half that did not need a wig. Quality-of-life '
        'scores showed no significant difference between the groups. 54 side '
        'effects from the device were reported, all mild or moderate, and none '
        'were serious.',
    studyContext:
        'Randomized trial published in JAMA in February 2017. 182 women joined '
        'between December 2013 and September 2016, and the results come from '
        'a planned early look at 142 of them. All received taxane or '
        'anthracycline chemotherapy, so the results may not apply to other '
        'drugs, and longer-term effects need more study. One author is listed '
        'with Paxman Coolers Ltd. Registered as NCT01986140.',
    terms: [
      (
        'Taxane and anthracycline',
        'Two families of chemotherapy drugs used for breast cancer.',
      ),
      (
        'Planned early look',
        'An interim analysis: the trial checks its results partway through, '
            'and can stop if one group is clearly doing better.',
      ),
      _randomizedTrial,
    ],
    sourceName: 'JAMA, February 2017',
    sourceUrl: 'https://doi.org/10.1001/jama.2016.20939',
  ),
];

/// A radio or checkbox that is visually hidden; a label elsewhere shows it.
Component _hiddenInput(
  String id,
  String type,
  String name, {
  bool checked = false,
  String? ariaLabel,
}) => el(
  'input',
  id: id,
  attrs: {
    'type': type,
    'name': name,
    'value': id,
    if (checked) 'checked': '',
    'aria-label': ?ariaLabel,
  },
);

/// A checkbox or radio drawn as a pill, with optional on and off wording.
Component _pill(
  String id,
  String type,
  String name,
  String off, {
  String? on,
  bool checked = false,
  String cls = 'app-pill',
}) => el(
  'div',
  cls: cls,
  children: [
    el(
      'input',
      id: id,
      attrs: {
        'type': type,
        'name': name,
        'value': id,
        if (checked) 'checked': '',
      },
    ),
    el(
      'label',
      attrs: {'for': id},
      children: on == null
          ? [t(off)]
          : [
              el('span', cls: 'when-off', children: [t(off)]),
              el('span', cls: 'when-on', children: [t(on)]),
            ],
    ),
  ],
);

/// Decorative stroke icons for the thumb bar. Labels carry the meaning.
const _icons = {
  'filter': 'M4 7h16M7 12h10M10 17h4',
  'comfort': 'M4 19 9 6l5 13M6 15h6M15 19l3-8 3 8M16 17h4',
  'visit': 'M8 4h8v3H8zM6 6H5v14h14V6h-1M8 11h8M8 15h5',
  'about': 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 11v6M12 7v1',
  'next': 'M12 5v14M6 13l6 6 6-6',
  'top': 'M12 19V5M6 11l6-6 6 6',
};

Component _icon(String name) => el(
  'svg',
  cls: 'thumb-icon',
  attrs: {
    'viewBox': '0 0 24 24',
    'width': '20',
    'height': '20',
    'aria-hidden': 'true',
    'focusable': 'false',
    'fill': 'none',
    'stroke': 'currentColor',
    'stroke-width': '2',
    'stroke-linecap': 'round',
    'stroke-linejoin': 'round',
  },
  children: [
    el('path', attrs: {'d': _icons[name]!}),
  ],
);

Component _thumb(String forId, String icon, String text, {String cls = ''}) =>
    el(
      'label',
      cls: 'thumb $cls'.trim(),
      attrs: {'for': forId},
      children: [
        _icon(icon),
        el('span', children: [t(text)]),
      ],
    );

Component _storyCard(SampleStory story) => el(
  'article',
  cls: 'app-card card-${story.key}',
  attrs: {'aria-labelledby': 'headline-${story.key}'},
  children: [
    pp([
      el('span', cls: 'app-badge', children: [t(story.badge)]),
      el('span', cls: 'app-tag', children: [t(story.tag)]),
    ], cls: 'app-badges'),
    el(
      'h4',
      id: 'headline-${story.key}',
      cls: 'app-headline',
      children: [t(story.headline)],
    ),
    p(story.whyItMatters, cls: 'app-why'),
    pp([
      t('Source: '),
      link(story.sourceName, story.sourceUrl),
    ], cls: 'app-source'),
    el(
      'details',
      cls: 'app-notes',
      children: [
        el('summary', children: [t('Study notes')]),
        p(story.studyNotes, cls: 'app-body'),
        pp([
          strong('Study context and limits. '),
          t(story.studyContext),
        ], cls: 'app-body app-context'),
        p('Plain-language terms', cls: 'app-terms-title'),
        el(
          'dl',
          cls: 'app-terms',
          children: [
            for (final (term, definition) in story.terms)
              el(
                'div',
                children: [
                  el('dt', children: [t(term)]),
                  el('dd', children: [t(definition)]),
                ],
              ),
          ],
        ),
      ],
    ),
    el(
      'fieldset',
      cls: 'app-actions',
      children: [
        el('legend', cls: 'vh', children: [t('Actions for this story')]),
        _pill(
          'save-${story.key}',
          'checkbox',
          'save-${story.key}',
          AppCopy.saveAction,
          on: AppCopy.saveActiveAction,
          cls: 'app-pill pill-save',
        ),
        _pill(
          'nod-${story.key}',
          'checkbox',
          'nod-${story.key}',
          AppCopy.nodAction,
          on: AppCopy.nodActiveAction,
          cls: 'app-pill pill-nod',
        ),
        _pill(
          'listen-${story.key}',
          'checkbox',
          'listen-${story.key}',
          AppCopy.listenAction,
          on: AppCopy.listenActiveAction,
          cls: 'app-pill pill-listen',
        ),
      ],
    ),
    p(
      'Saved on this device only. Add a question for your oncologist in Visit '
      'prep.',
      cls: 'app-status-line when-saved',
    ),
    p(
      "Reading aloud with this iPhone's own voice. Nothing is sent anywhere.",
      cls: 'app-status-line when-listening',
    ),
    p(
      'Noted quietly. Your nod stays on this device.',
      cls: 'app-status-line when-nodded',
    ),
  ],
);

Component _sheet(String key, String title, List<Component> children) => el(
  'div',
  cls: 'sheet sheet-$key',
  attrs: {'role': 'group', 'aria-labelledby': 'sheet-title-$key'},
  children: [
    el(
      'div',
      cls: 'sheet-head',
      children: [
        el('h4', id: 'sheet-title-$key', children: [t(title)]),
        el(
          'label',
          cls: 'sheet-done',
          attrs: {'for': 'done-$key'},
          children: [t('Done')],
        ),
      ],
    ),
    ...children,
  ],
);

Component _filterSheet() => _sheet('filter', 'Diagnosis filter', [
  el(
    'fieldset',
    cls: 'filter-chips',
    children: [
      el('legend', children: [t('Show stories about')]),
      for (final (id, label) in previewFilters)
        _pill(
          id,
          'radio',
          'preview-filter',
          label,
          checked: id == 'f-all',
          cls: 'app-pill chip',
        ),
    ],
  ),
  p(
    'Filtering happens on this device. Your choice is never sent anywhere.',
    cls: 'sheet-note',
  ),
]);

Component _value(String cls, String text) =>
    el('span', cls: 'value $cls', children: [t(text)]);

Component _comfortSheet() => _sheet('comfort', 'Comfort settings', [
  el(
    'dl',
    cls: 'sheet-settings',
    children: [
      el(
        'div',
        children: [
          el('dt', children: [t('Palette')]),
          el(
            'dd',
            children: [
              _value('v-dark', 'Warm Dark'),
              _value('v-paper', 'Warm Paper'),
              _value('v-contrast', ', high contrast'),
            ],
          ),
        ],
      ),
      el(
        'div',
        children: [
          el('dt', children: [t('Text size')]),
          el(
            'dd',
            children: [
              _value('v-100', 'Standard (1.0)'),
              _value('v-120', 'Larger (1.2)'),
              _value('v-140', 'Largest (1.4)'),
            ],
          ),
        ],
      ),
      el(
        'div',
        children: [
          el('dt', children: [t('Thumb bar')]),
          el(
            'dd',
            children: [
              _value('v-right', 'Right hand'),
              _value('v-left', 'Left hand'),
            ],
          ),
        ],
      ),
    ],
  ),
  p(
    'In the app you change these here. On this page, use the controls above '
    'the preview.',
    cls: 'sheet-note',
  ),
  p(
    'Text also follows the size you choose for your whole iPhone, and when '
    'Increase Contrast is on, Chairside switches to its high-contrast palette '
    'by itself.',
    cls: 'sheet-note',
  ),
]);

Component _visitSheet() => _sheet('visit', 'Clinic Visit Prep', [
  p(
    'Nothing saved yet. Stories you save for your oncologist appear here, with '
    'room for a question.',
    cls: 'visit-empty',
  ),
  for (final story in sampleStories)
    el(
      'div',
      cls: 'visit-item visit-${story.key}',
      children: [
        p(story.headline, cls: 'visit-headline'),
        el(
          'label',
          attrs: {'for': 'question-${story.key}'},
          children: [
            t('Question for my oncologist (private, up to 280 characters)'),
          ],
        ),
        el(
          'textarea',
          id: 'question-${story.key}',
          attrs: {'rows': '3', 'maxlength': '280'},
        ),
      ],
    ),
  el(
    'label',
    cls: 'visit-note-label',
    attrs: {'for': 'visit-note'},
    children: [t('Visit note')],
  ),
  el('textarea', id: 'visit-note', attrs: {'rows': '3', 'maxlength': '1000'}),
  el(
    'details',
    cls: 'visit-list',
    children: [
      el('summary', children: [t('Preview the visit list')]),
      el(
        'div',
        cls: 'visit-plain',
        children: [
          p('Chairside visit list'),
          p('Saved for my oncologist:'),
          for (final story in sampleStories)
            p(story.headline, cls: 'visit-line visit-line-${story.key}'),
          p('No saved stories yet.', cls: 'visit-line-none'),
          p('Your questions and visit note are added here in the app.'),
        ],
      ),
    ],
  ),
  p(
    "In the app, Share visit list and Print visit list open your iPhone's own "
    'share sheet and print dialog. Nothing leaves the device until you choose '
    'to share it.',
    cls: 'sheet-note',
  ),
]);

Component _aboutSheet() =>
    _sheet('about', 'About, safety & editorial standards', [
      p(
        'Chairside is educational news about cancer research, not medical '
        'advice. Please talk with your care team before making any decision '
        'about your care.',
      ),
      p(
        'Each story is drafted with AI assistance from a public source, '
        'checked by code against that source, and approved by an editor.',
      ),
      el(
        'ul',
        cls: 'sheet-links',
        children: [
          el(
            'li',
            children: [link('Editorial standards', '/editorial-standards')],
          ),
          el('li', children: [link('Privacy policy', '/privacy')]),
        ],
      ),
      p(
        'No account and no tracking. What you save, nod to or write stays on '
        'this device.',
        cls: 'sheet-note',
      ),
    ]);

/// The working phone preview.
Component appPreview() => el(
  'div',
  cls: 'device',
  attrs: {'role': 'group', 'aria-labelledby': 'device-title'},
  children: [
    el(
      'h3',
      id: 'device-title',
      cls: 'vh',
      children: [t('Working preview of the Chairside app')],
    ),
    el(
      'fieldset',
      cls: 'vh',
      children: [
        el('legend', children: [t('Card shown in the preview')]),
        _hiddenInput(
          'pos-1',
          'radio',
          'preview-card',
          checked: true,
          ariaLabel: 'Back to top: first card',
        ),
        _hiddenInput(
          'pos-2',
          'radio',
          'preview-card',
          ariaLabel: 'Next card: second story',
        ),
        _hiddenInput(
          'pos-end-a',
          'radio',
          'preview-card',
          ariaLabel: 'Next card: end of the edition',
        ),
        _hiddenInput(
          'pos-end-b',
          'radio',
          'preview-card',
          ariaLabel: 'Next card: end of the edition, after the second story',
        ),
      ],
    ),
    el(
      'fieldset',
      cls: 'vh',
      children: [
        el('legend', children: [t('Sheet open in the preview')]),
        _hiddenInput(
          'sheet-closed',
          'radio',
          'preview-sheet',
          checked: true,
          ariaLabel: 'No sheet open',
        ),
        for (final (key, name) in [
          ('filter', 'Filter'),
          ('comfort', 'Comfort'),
          ('visit', 'Visit prep'),
          ('about', 'About'),
        ]) ...[
          _hiddenInput(
            'sheet-$key',
            'radio',
            'preview-sheet',
            ariaLabel: 'Open $name',
          ),
          _hiddenInput(
            'done-$key',
            'radio',
            'preview-sheet',
            ariaLabel: 'Done, close $name',
          ),
        ],
        _hiddenInput(
          'sheet-visit-end',
          'radio',
          'preview-sheet',
          ariaLabel: 'Open Clinic Visit Prep',
        ),
      ],
    ),
    el(
      'div',
      cls: 'device-frame',
      children: [
        el(
          'div',
          cls: 'screen',
          children: [
            el(
              'div',
              cls: 'app-status',
              attrs: {'aria-hidden': 'true'},
              children: [
                el('span', cls: 'app-time', children: [t('9:41')]),
                el('span', cls: 'app-island'),
                el('span', cls: 'app-battery'),
              ],
            ),
            el(
              'div',
              cls: 'app-scroll',
              attrs: {
                'role': 'region',
                'aria-label': 'Chairside reading screen',
                'tabindex': '0',
              },
              children: [
                el(
                  'div',
                  cls: 'app-masthead',
                  children: [
                    p('Chairside', cls: 'app-title'),
                    pp([
                      el(
                        'span',
                        cls: 'app-dot',
                        attrs: {'aria-hidden': 'true'},
                      ),
                      t('Curated for quiet company in the chair'),
                    ], cls: 'app-presence'),
                    p(
                      'Curated oncology research summaries · Educational '
                      'only, not medical advice',
                      cls: 'app-disclaimer',
                    ),
                  ],
                ),
                pp([
                  t('Sample edition'),
                  el(
                    'span',
                    cls: 'app-showing',
                    children: [
                      t(' · Showing '),
                      for (final (id, label) in previewFilters)
                        el('span', cls: 'show-$id', children: [t(label)]),
                    ],
                  ),
                ], cls: 'app-edition'),
                for (final story in sampleStories) _storyCard(story),
                el(
                  'div',
                  cls: 'app-card card-empty',
                  children: [
                    p(
                      'Nothing in this sample edition matches this filter.',
                      cls: 'empty-topic',
                    ),
                    p(
                      'No saved stories yet. Use Save for my oncologist on a '
                      'story to keep it here.',
                      cls: 'empty-saved',
                    ),
                    p(
                      'Change the filter with the Filter button below. Your '
                      'choice stays on this device.',
                      cls: 'app-body',
                    ),
                  ],
                ),
                el(
                  'div',
                  cls: 'app-card card-end',
                  children: [
                    p(AppCopy.endCardTitle, cls: 'end-title'),
                    p(AppCopy.endCardReminder, cls: 'app-body'),
                    el(
                      'label',
                      cls: 'end-visit',
                      attrs: {'for': 'sheet-visit-end'},
                      children: [t(AppCopy.visitSheetTitle)],
                    ),
                  ],
                ),
              ],
            ),
            el(
              'div',
              cls: 'thumbbar',
              children: [
                el(
                  'div',
                  cls: 'thumb-sheets',
                  children: [
                    _thumb(
                      'sheet-filter',
                      'filter',
                      'Filter',
                      cls: 'thumb-filter',
                    ),
                    _thumb('sheet-comfort', 'comfort', 'Comfort'),
                    _thumb(
                      'sheet-visit',
                      'visit',
                      'Visit prep',
                      cls: 'thumb-visit',
                    ),
                    _thumb('sheet-about', 'about', 'About'),
                  ],
                ),
                _thumb('pos-2', 'next', 'Next card', cls: 'thumb-move next-2'),
                _thumb(
                  'pos-end-a',
                  'next',
                  'Next card',
                  cls: 'thumb-move next-end-a',
                ),
                _thumb(
                  'pos-end-b',
                  'next',
                  'Next card',
                  cls: 'thumb-move next-end-b',
                ),
                _thumb(
                  'pos-1',
                  'top',
                  'Back to top',
                  cls: 'thumb-move back-top',
                ),
              ],
            ),
            el('div', cls: 'scrim', attrs: {'aria-hidden': 'true'}),
            _filterSheet(),
            _comfortSheet(),
            _visitSheet(),
            _aboutSheet(),
          ],
        ),
      ],
    ),
  ],
);
