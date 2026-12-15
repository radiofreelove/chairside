import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../html.dart';

/// The home page.
Component homePage() => Component.fragment([
  wrap([_hero()]),
  wrap([_trust()], cls: 'section'),
  wrap([_finite()], cls: 'section'),
  wrap([_chair()], cls: 'section'),
  wrap([_visitPrep()], cls: 'section'),
  wrap([_howItIsMade()], cls: 'section'),
  wrap([_privacy()], cls: 'section'),
  wrap([_contact()], cls: 'section'),
]);

Component _hero() => el(
  'div',
  cls: 'hero',
  children: [
    el(
      'div',
      cls: 'hero-text',
      children: [
        p('For iPhone and iPad · Coming soon to the App Store', cls: 'eyebrow'),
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
    el(
      'h2',
      id: 'comfort-title',
      cls: 'eyebrow',
      children: [t('Try the comfort settings')],
    ),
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
        _fieldset('Controls', [
          _choice('hand', 'hand-right', 'Right hand', checked: true),
          _choice('hand', 'hand-left', 'Left hand'),
        ]),
      ],
    ),
    el(
      'div',
      cls: 'phone',
      attrs: {
        'role': 'img',
        'aria-label': 'Preview of a Chairside story card in your chosen palette, text size and thumb bar position.',
      },
      children: [
        el(
          'div',
          cls: 'phone-masthead',
          children: [
            p('Chairside', cls: 'phone-title'),
            p('Curated for quiet company in the chair', cls: 'phone-presence'),
          ],
        ),
        el(
          'div',
          cls: 'phone-card',
          children: [
            p('Sample story · Supportive care', cls: 'phone-badge'),
            p(
              'Headlines are one plain sentence, never hype.',
              cls: 'phone-headline',
            ),
            p(
              'Why it matters comes first, in a few short sentences you can take in at a glance. '
              'Study notes wait behind a tap.',
              cls: 'phone-body',
            ),
            el(
              'div',
              cls: 'phone-actions',
              children: [
                el(
                  'span',
                  cls: 'phone-pill',
                  children: [t('Leave a quiet nod')],
                ),
                el(
                  'span',
                  cls: 'phone-pill saved',
                  children: [t('Saved for my oncologist')],
                ),
              ],
            ),
          ],
        ),
        el(
          'div',
          cls: 'phone-thumbbar',
          children: [
            for (final label in ['Filter', 'Comfort', 'Visit prep', 'Next'])
              el('span', cls: 'phone-thumb', children: [t(label)]),
          ],
        ),
      ],
    ),
    p(
      'This preview works with plain HTML. The website runs no scripts at all.',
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
      el(
        'p',
        cls: 'endcard',
        children: [t("You're all caught up for today. Rest easy.")],
      ),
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
      for (final (title, body) in [
        (
          'Controls within reach',
          'A thumb bar at the bottom of the screen, on the left or the right. Nothing to tap '
              'at the top. Every button is large and easy to hit.',
        ),
        (
          'Text that grows with you',
          'Works with your iPhone or iPad text size, up to the largest accessibility sizes, '
              'and adds its own comfort setting on top. Nothing gets cut off.',
        ),
        (
          'Warm, calm colors',
          'Warm dark and warm paper palettes with no glaring white, plus high-contrast versions '
              'that switch on with your device setting.',
        ),
        (
          'Built for VoiceOver',
          'Every screen is labeled for VoiceOver, and Chairside respects Reduce Motion. A '
              'Listen button reads stories aloud on your device.',
        ),
      ])
        el('div', cls: 'card', children: [h3(title), p(body)]),
    ],
  ),
], labelledBy: 'chair-title');

Component _visitPrep() => section([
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
        ],
      ),
      el(
        'ul',
        cls: 'ticks card',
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
], labelledBy: 'visit-title');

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
          p('App Store privacy label', cls: 'eyebrow'),
          h3('Data Not Collected'),
          p('Chairside does not collect any data from the app.'),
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
