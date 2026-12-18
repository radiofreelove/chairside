import 'package:chairside_model/chairside_model.dart';
import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../html.dart';
import '../launch.dart';
import 'app_preview.dart';

/// The home page.
Component homePage(Launch launch) => Component.fragment([
  wrap([_hero(launch)]),
  wrap([_trust()], cls: 'section'),
  wrap([_finite()], cls: 'section'),
  wrap([_chair()], cls: 'section'),
  wrap([_visitPrep()], cls: 'section'),
  wrap([_howItIsMade()], cls: 'section'),
  wrap([_privacy()], cls: 'section'),
  wrap([_contact()], cls: 'section'),
]);

Component _availability(Launch launch) {
  final url = launch.appStoreUrl;
  if (url == null) {
    return p(
      'For iPhone and iPad · Coming soon to the App Store',
      cls: 'eyebrow',
    );
  }
  return pp([
    t('For iPhone and iPad · '),
    link(launch.appStoreCallToAction, url),
  ], cls: 'eyebrow');
}

Component _hero(Launch launch) => el(
  'div',
  cls: 'hero',
  children: [
    el(
      'div',
      cls: 'hero-text',
      children: [
        _availability(launch),
        el(
          'h1',
          children: [
            t('Quiet company '),
            el('span', cls: 'display', children: [t('in the chair.')]),
          ],
        ),
        p(
          'Chairside is a short daily edition of cancer research news for people in treatment and '
          'the people beside them. Six stories at most, in plain language, each checked against its '
          'source and approved by a person. Then it ends, so you can rest.',
          cls: 'lead',
        ),
        p(
          'Educational news, not medical advice. Bring your questions to your care team.',
          cls: 'note',
        ),
        el(
          'dl',
          cls: 'hero-facts',
          children: [
            for (final (figure, label) in [
              ('6 max', 'Stories per edition, then rest'),
              ('0', 'Accounts, ads or tracking'),
              ('4 steps', 'Source, draft, code check, editor'),
            ])
              el(
                'div',
                children: [
                  el('dt', children: [t(figure)]),
                  el('dd', children: [t(label)]),
                ],
              ),
          ],
        ),
      ],
    ),
    _comfortPreview(),
  ],
);

Component _choice(
  String group,
  String id,
  String label, {
  bool checked = false,
}) => el(
  'div',
  cls: 'choice',
  children: [
    el(
      'input',
      id: id,
      attrs: {
        'type': 'radio',
        'name': group,
        'value': id,
        if (checked) 'checked': '',
      },
    ),
    el('label', attrs: {'for': id}, children: [t(label)]),
  ],
);

Component _fieldset(String legend, List<Component> choices) => el(
  'fieldset',
  children: [
    el('legend', children: [t(legend)]),
    ...choices,
  ],
);

Component _comfortPreview() => el(
  'section',
  cls: 'comfort',
  attrs: {'aria-labelledby': 'comfort-title'},
  children: [
    el('h2', id: 'comfort-title', cls: 'eyebrow', children: [t('Try the app')]),
    el(
      'div',
      cls: 'comfort-controls',
      children: [
        _fieldset('Palette', [
          _choice('palette', 'palette-dark', 'Warm Dark', checked: true),
          _choice('palette', 'palette-paper', 'Warm Paper'),
        ]),
        _fieldset('Text size', [
          _choice('size', 'size-100', 'Standard', checked: true),
          _choice('size', 'size-120', 'Larger'),
          _choice('size', 'size-140', 'Largest'),
        ]),
        _fieldset('Thumb bar', [
          _choice('hand', 'hand-right', 'Right hand', checked: true),
          _choice('hand', 'hand-left', 'Left hand'),
        ]),
        _fieldset('iPhone setting', [
          el(
            'div',
            cls: 'choice',
            children: [
              el(
                'input',
                id: 'contrast-more',
                attrs: {
                  'type': 'checkbox',
                  'name': 'contrast',
                  'value': 'more',
                },
              ),
              el(
                'label',
                attrs: {'for': 'contrast-more'},
                children: [t('Increase Contrast')],
              ),
            ],
          ),
        ]),
      ],
    ),
    appPreview(),
    p(
      'A working preview built from two real studies. Open Study notes, leave '
      'a nod, save a story, then try Filter, Visit prep and Next card. It runs '
      'on plain HTML, with no scripts.',
      cls: 'comfort-caption',
    ),
  ],
);

Component _trust() => section([
  h2('What you can count on', id: 'trust-title'),
  el(
    'ul',
    cls: 'trust',
    children: [
      for (final (title, body) in [
        (
          'No account',
          'Open the app and read. There is nothing to sign up for.',
        ),
        (
          'Nothing tracked',
          'No analytics, no advertising, no tracking of any kind.',
        ),
        (
          'Every source linked',
          'Each story links the study, guideline or notice it comes from.',
        ),
        (
          'A person approves',
          'An editor reads and approves every story before it is published.',
        ),
      ])
        el('li', children: [strong(title), t(body)]),
    ],
  ),
], labelledBy: 'trust-title');

Component _finite() => section([
  el(
    'div',
    cls: 'split',
    children: [
      el(
        'div',
        children: [
          h2('An edition that ends, on purpose', id: 'finite-title'),
          p(
            'Treatment days are long enough. Chairside never asks you to keep scrolling. Each '
            'day brings at most six stories, chosen because they matter to patients now: new '
            'approvals, trials that change practice, updated guidelines, safety notices and '
            'advances in supportive care.',
          ),
          p(
            'There are no streaks, no badges and no notifications. When you reach the end, '
            'Chairside says so.',
          ),
        ],
      ),
      el('p', cls: 'endcard', children: [t(AppCopy.endCardTitle)]),
    ],
  ),
], labelledBy: 'finite-title');

Component _chair() => section([
  h2('Made for one hand and a tired day', id: 'chair-title'),
  p(
    'Chairside is designed for reading in an infusion chair, with an IV in one arm and a '
    'device in the other hand.',
    cls: 'prose',
  ),
  el(
    'div',
    cls: 'grid',
    children: [
      for (final (metric, title, body) in [
        (
          '56 pt',
          'Controls within reach',
          'A thumb bar at the bottom of the screen, on the left or the right. Nothing tappable '
              'sits in the top quarter. Every button is large and easy to hit.',
        ),
        (
          '3.1x',
          'Text that grows with you',
          'Works with your iPhone or iPad text size, up to the largest accessibility sizes, '
              'and adds its own comfort setting on top. Nothing gets cut off.',
        ),
        (
          '4 palettes',
          'Warm, calm colors',
          'Warm dark and warm paper palettes with no glaring white, plus high-contrast versions '
              'that switch on with your device setting.',
        ),
        (
          'Read aloud',
          'Built for VoiceOver',
          'Every screen will be labeled for VoiceOver, and Chairside will respect Reduce '
              'Motion. A Listen button will read stories aloud on your device.',
        ),
      ])
        el(
          'article',
          cls: 'card feature-card',
          children: [
            p(metric, cls: 'metric'),
            h3(title),
            p(body),
          ],
        ),
    ],
  ),
], labelledBy: 'chair-title');

Component _visitPrep() {
  final sample = sampleStories.first;
  final sampleList =
      'Chairside: Clinic Visit Prep\n'
      'Saved locally on this device\n\n'
      '1. ${sample.headline}\n'
      '${sample.tag} · ${sample.sourceName}\n\n'
      '${AppCopy.questionLabel}:\n'
      'Would a structured exercise program make sense after my treatment?\n\n'
      'Primary source: ${sample.sourceUrl}';

  return section([
    el(
      'div',
      cls: 'split',
      children: [
        el(
          'div',
          children: [
            h2('Clinic Visit Prep', id: 'visit-title'),
            p(
              'Save a story for your oncologist and add a private question to it. Keep a short '
              'visit note. Before your appointment, share or print one tidy list to bring along.',
            ),
            p('All of it stays on your device. Chairside never sees it.'),
            el(
              'ul',
              cls: 'ticks',
              children: [
                for (final item in [
                  'Save for my oncologist',
                  'A question for each saved story, up to 280 characters',
                  'A visit note for anything else',
                  'Share or print the list for your appointment',
                ])
                  el('li', children: [t(item)]),
              ],
            ),
          ],
        ),
        el(
          'article',
          cls: 'visit-sample',
          children: [
            el(
              'div',
              cls: 'visit-sample-head',
              children: [
                h3('Plain-text visit list preview'),
                p('Saved locally on device', cls: 'visit-sample-meta'),
              ],
            ),
            el('pre', children: [t(sampleList)]),
          ],
        ),
      ],
    ),
  ], labelledBy: 'visit-title');
}

Component _howItIsMade() => section([
  h2('How a story is made', id: 'how'),
  p(
    'Every story passes four steps. If any step fails, the story does not run.',
    cls: 'prose',
  ),
  el(
    'ol',
    cls: 'steps',
    children: [
      for (final (title, body) in [
        (
          'Gathered from public sources',
          'Regulators such as the FDA, medical journals, the ClinicalTrials.gov registry and '
              'cancer institutes. Press releases, opinion pieces and animal-only studies are left out.',
        ),
        (
          'Drafted with AI assistance',
          "A language model drafts a plain-language summary from the source's public text, and "
              'nothing else.',
        ),
        (
          'Checked by code',
          'Every number, unit and comparison must match the source. Survival claims are checked '
              'sentence by sentence. Hype words are blocked.',
        ),
        (
          'Approved by a person',
          'An editor reads the source and the draft side by side, then approves, edits or '
              'rejects it. Nothing is published automatically.',
        ),
      ])
        el('li', children: [h3(title), p(body)]),
    ],
  ),
  pp([
    t('Read the full method in our '),
    link('editorial standards', '/editorial-standards'),
    t('.'),
  ]),
], labelledBy: 'how');

Component _privacy() => section([
  el(
    'div',
    cls: 'band split',
    children: [
      el(
        'div',
        children: [
          h2('Your reading stays yours', id: 'privacy-title'),
          p(
            'Chairside has no accounts, no analytics and no advertising. The app downloads one '
            'public edition file, the same for everyone, and keeps your filters, saved stories, '
            'questions and notes on your device.',
          ),
          pp([
            t('Details are in our '),
            link('privacy policy', '/privacy'),
            t('.'),
          ]),
        ],
      ),
      el(
        'div',
        cls: 'label-card',
        children: [
          p('Planned App Store privacy label', cls: 'eyebrow'),
          h3('Data Not Collected'),
          p('Chairside will not collect any data from the app.'),
        ],
      ),
    ],
  ),
], labelledBy: 'privacy-title');

Component _contact() => section([
  h2('Write to the editor', id: 'contact-title'),
  p(
    'Questions, corrections and ideas are welcome. If a story has an error, tell us which one '
    'and we will review it.',
    cls: 'prose',
  ),
  pp([link(editorialEmail, editorialMailto)], cls: 'contact'),
], labelledBy: 'contact-title');
