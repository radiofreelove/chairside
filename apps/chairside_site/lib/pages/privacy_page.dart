import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/inner_page.dart';
import '../components/prose.dart';
import '../site_inputs.dart';

/// The privacy policy for the app and the website.
class PrivacyPage extends StatelessComponent {
  /// Creates the page.
  const PrivacyPage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  /// The day the text below last changed. Change it with the text.
  static final _lastChanged = CalendarDate.parse('2026-12-23');

  @override
  Component build(BuildContext context) => InnerPage(
    tokens: inputs.tokens,
    title: 'Privacy policy',
    lead:
        'The app collects no data about you. This page covers the app, this '
        'website, and the software that writes the stories.',
    sections: [
      PageSection('short', 'The short version', [
        bullets(const [
          'The app has no account, no ads, no analytics, and no tracking.',
          'What you save, write, and choose stays on your device.',
          'The app makes one kind of request: a download of the daily '
              'edition.',
          'This website has no cookies, no scripts, and no analytics.',
          'The software that writes the stories never receives anything about '
              'readers.',
        ]),
        paragraph(
          'In the App Store, the matching privacy label is Data Not '
          'Collected.',
        ),
      ]),
      PageSection('device', 'What stays on your device', [
        paragraph(
          'Your topics, saved stories, questions, visit notes, quiet nods, '
          'and comfort settings are stored only on your device. We cannot see '
          'them. They leave it only if you share or print them yourself.',
        ),
        paragraph(
          'If you back up your device, that backup includes them, and it is '
          'held by Apple or by your own computer. The downloaded edition is '
          'left out of backups.',
        ),
        paragraph(
          'To delete everything, delete the app. You can also remove saved '
          'stories one by one under ${AppCopy.dockVisitPrep}.',
        ),
      ]),
      PageSection('request', 'The one request', [
        paragraph(
          'When you open the app, and when you come back to it after a few '
          'hours, it asks for this file:',
        ),
        const p(classes: 'request', [
          code([.text(AppLinks.editionUrl)]),
        ]),
        paragraph(
          'The request has no cookie, no account, and no identifier. Like any '
          'download, it comes from an IP address, and iOS adds a few standard '
          'details, such as the version of the app and your language.',
        ),
        paragraph(
          'Links to sources open in your browser, and those websites have '
          'their own policies.',
        ),
      ]),
      PageSection('delivery', 'Who delivers the files', [
        paragraph(
          'Cloudflare delivers the edition and this website. To send a file '
          'to you, it has to handle your IP address, as any web host does. We '
          'see totals, such as the number of requests for each country. If '
          'Cloudflare blocks an attack, its security log can show us the '
          'address that the attack came from. We do not try to find out who '
          'reads Chairside. '
          "[Read Cloudflare's privacy policy]"
          '(https://www.cloudflare.com/privacypolicy/)',
        ),
        paragraph(
          'Apple runs the App Store. It shows developers totals, such as the '
          'number of downloads, and crash reports from people who chose to '
          'share them with developers. '
          "[Read Apple's privacy policy](https://www.apple.com/legal/privacy/)",
        ),
      ]),
      PageSection('website', 'This website', [
        paragraph(
          'The website is made of plain files. It sets no cookies, runs no '
          'scripts, loads nothing from other companies, and has no forms. '
          'What you press on the sample phone is never sent anywhere.',
        ),
      ]),
      PageSection('pipeline', 'The software that writes the stories', [
        paragraph(
          'It runs apart from the app. It sends public text about published '
          'studies and decisions to AI models from Google and on Cloudflare, '
          'and it never receives anything about readers. '
          '[Read the full method](/editorial-standards)',
        ),
      ]),
      PageSection('email', 'If you write to us', [
        paragraph(
          'If you email [${AppLinks.reportEmail}]'
          '(mailto:${AppLinks.reportEmail}), we receive your address and what '
          'you wrote. We use it to answer you and to fix errors, and for '
          'nothing else. Please leave out details about your health. You can '
          'ask us to delete your message at any time.',
        ),
      ]),
      PageSection('children', 'Children', [
        paragraph(
          'Chairside is written for adults. It collects no data from anyone, '
          'so it collects none from children.',
        ),
      ]),
      PageSection('changes', 'Changes to this policy', [
        paragraph(
          'If the policy changes, the new text and its date will be on this '
          'page before the change takes effect. The text last changed on '
          '${formatLongDate(_lastChanged)}.',
        ),
      ]),
    ],
  );
}
