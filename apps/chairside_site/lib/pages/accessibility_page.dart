import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/jaspr.dart';

import '../components/inner_page.dart';
import '../components/prose.dart';
import '../site_inputs.dart';

/// What the app and the website do for disabled readers, and what is missing.
class AccessibilityPage extends StatelessComponent {
  /// Creates the page.
  const AccessibilityPage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) {
    final tokens = inputs.tokens;
    final target = tokens.target;
    return InnerPage(
      tokens: tokens,
      title: 'Accessibility',
      lead: 'Chairside is made for days when reading is hard.',
      sections: [
        PageSection('text', 'Text and color', [
          paragraph(
            "Text in the app follows your device's text size, up to "
            '${_plain(tokens.textScale.max)} times the standard size. It is '
            'checked at that size on the smallest supported screen, so that '
            'nothing is cut off.',
          ),
          paragraph(
            'Main text has a contrast of at least 7 to 1, and outlines of '
            'buttons at least 3 to 1. There is a light look and a low-glare '
            'evening look. If you turn on Increase Contrast, both get '
            'stronger. Color never carries a meaning alone.',
          ),
        ]),
        PageSection('touch', 'Touch', [
          paragraph(
            'Everything has a button. Nothing needs a swipe, a long press, or '
            'a second finger.',
          ),
          paragraph(
            'Main buttons are at least ${_plain(target.primaryHeight)} points '
            'high. The buttons at the bottom of the screen are at least '
            '${_plain(target.dock)} points wide and high, and they can move '
            'to the side of either thumb.',
          ),
        ]),
        PageSection('listening', 'Screen readers and listening', [
          paragraph(
            'The app is built for VoiceOver, with headings, labels, and a '
            'sensible reading order. The progress panes and the evidence '
            'steps are described in words.',
          ),
          paragraph(
            'The app can also read a story aloud. Its voice is silent while '
            'VoiceOver is on, so two voices never talk at once.',
          ),
        ]),
        PageSection('motion', 'Motion and transparency', [
          paragraph(
            'With Reduce Motion on, nothing moves. With Reduce Transparency '
            'on, the bar at the bottom of the screen is solid.',
          ),
        ]),
        PageSection('website', 'This website', [
          paragraph(
            'The website aims for WCAG 2.2 at level AA, and for level AAA '
            'contrast in main text. It works with a keyboard, at 400% zoom, '
            'and without scripts. Every change is checked by software for '
            'headings, labels, links, and contrast.',
          ),
        ]),
        PageSection('limits', 'What is not tested yet', [
          paragraph(
            'Software finds only some barriers. People who use a screen '
            'reader, a switch, or a magnifier every day have not tested '
            'Chairside yet.',
          ),
        ]),
        PageSection('report', 'Report a barrier', [
          paragraph(
            'Email [${AppLinks.reportEmail}](mailto:${AppLinks.reportEmail}) '
            'and say what you wanted to do and what got in the way. The name '
            'of your device or assistive technology helps. You do not have to '
            'say anything about your health.',
          ),
        ]),
      ],
    );
  }

  static String _plain(double value) =>
      value == value.roundToDouble() ? '${value.round()}' : '$value';
}
