import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../html.dart';
import '../launch.dart';

/// The accessibility statement for the app and this website.
///
/// The app's App Store accessibility details (Accessibility Nutrition Labels)
/// can link here. Keep every claim true: the app section describes what the
/// app is built and tested to do before release (docs/accessibility.md).
Component accessibilityPage(Launch _) => wrap([
  el(
    'div',
    cls: 'page-head prose',
    children: [
      h1('Accessibility'),
      p(
        'Chairside is made for readers who may be tired, in pain, reading with one hand, or '
        'listening instead of reading. Accessibility is part of the design, not an extra.',
        cls: 'lead',
      ),
    ],
  ),
  el(
    'div',
    cls: 'doc prose',
    children: [
      h2('The app'),
      p(
        'Chairside for iPhone and iPad is still being built. It is built and tested to these '
        'requirements before release:',
      ),
      ul([
        'VoiceOver: every screen has headings to move between, every control has a label, and '
            'buttons announce their state, such as when a story is saved.',
        'Larger Text: text follows your device text size up to the largest accessibility sizes, '
            'plus extra comfort sizes, and is tested on small screens so nothing is cut off.',
        'Contrast: warm colors with text contrast well above the usual minimum, and '
            'high-contrast versions that switch on with Increase Contrast.',
        'Dark and light: a warm dark palette and a warm paper palette, with no pure white.',
        'Reduced Motion: when it is on, nothing animates.',
        'One hand: the buttons sit low on the screen, on your left or right side, and are large. '
            'Nothing you need to tap is at the top of the screen.',
        'No gestures required: every swipe has a button that does the same thing.',
        'Color is never the only signal: saved and acknowledged stories also change their label '
            'and icon.',
        'Read aloud: any story can be read aloud on your device, and it pauses when VoiceOver '
            'speaks.',
        'Voice Control, Switch Control and Full Keyboard Access on iPad.',
      ]),
      h2('This website'),
      p(
        'This website aims to meet the Web Content Accessibility Guidelines (WCAG) 2.2 at level '
        'AA. Every change is checked automatically with the axe accessibility engine on every '
        'page, at desktop and phone widths, including each step of the app preview on the home '
        'page. The site uses no JavaScript. The app preview is made of ordinary radio buttons and '
        'checkboxes, so it works with a keyboard and a screen reader, and it honors your '
        'reduced motion setting.',
      ),
      h2('Known limits'),
      ul([
        'The app has not been released, so it has not yet been tested by readers. This page '
            'will be updated with what they tell us.',
        'Chairside is in English only.',
        'Stories link to their sources, such as journal articles and regulator notices. '
            'Those pages are run by others, and some may be harder to use.',
      ]),
      h2('Tell us about a barrier'),
      pp([
        t(
          'If anything in the app or on this site is hard to use, please email ',
        ),
        link(editorialEmail, editorialMailto),
        t(
          '. Say what you were trying to do and what got in the way. Accessibility problems are '
          'fixed before other work.',
        ),
      ]),
    ],
  ),
]);
