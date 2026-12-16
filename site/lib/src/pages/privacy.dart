import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../html.dart';
import '../launch.dart';

/// The privacy policy. Plain language; every statement must stay true of
/// the app and the website as built. See docs/privacy-and-security.md.
Component privacyPage(Launch _) => wrap([
  el(
    'div',
    cls: 'page-head',
    children: [
      h1('Privacy'),
      p('Last updated $policiesUpdated', cls: 'updated'),
    ],
  ),
  el(
    'div',
    cls: 'doc prose',
    children: [
      p(
        'Chairside does not collect personal data. There are no accounts, no analytics, no '
        'advertising and no tracking, in the app or on this website. This page explains exactly '
        'what happens when you use either one.',
        cls: 'lead',
      ),
      h2('The Chairside app'),
      h3('What the app downloads'),
      p(
        'The app makes one kind of request: it downloads the current edition, a single public file '
        'that is the same for every reader, from readchairside.com. The request carries no account, '
        'no device identifier, no settings and nothing about what you read or save. The app checks '
        'the file\'s digital signature before showing it, so you know it came from Chairside.',
      ),
      h3('What stays on your device'),
      p('These never leave your iPhone or iPad:'),
      ul([
        'your diagnosis filter and comfort settings,',
        'stories you save, and the questions you add to them,',
        'your visit note,',
        'which stories you gave a quiet nod.',
      ]),
      p(
        'Chairside does not sync this between devices. If your device is backed up to iCloud or a '
        'computer, your settings and saved stories may be included in that backup, which you control. '
        'The cached edition is stored where backups do not include it.',
      ),
      h3('Read aloud, share and print'),
      p(
        'Listen uses your device\'s built-in speech, on the device. When you share or print your '
        'visit list, you choose where it goes, using your device\'s own share and print options.',
      ),
      h3('Deleting your data'),
      p(
        'You can remove saved stories, questions and notes in the app at any time. Deleting the app '
        'deletes everything it stored. Because we never receive this data, there is nothing for us '
        'to delete on our side.',
      ),
      h2('This website'),
      p(
        'readchairside.com sets no cookies, runs no scripts, loads nothing from other companies and '
        'uses no analytics. Pages and fonts come from this site alone.',
      ),
      p(
        'The site and the edition file are hosted by Cloudflare. Like any web host, Cloudflare '
        'receives the technical details every web request carries, such as your IP address and '
        'browser type, to deliver pages and protect the site from abuse, under its own privacy '
        'policy. Cloudflare shows us overall traffic totals. We do not use them to identify, '
        'follow or profile anyone.',
      ),
      p(
        'Because we do not track anyone, a Do Not Track signal from your browser changes nothing: '
        'every visit is treated the same way.',
      ),
      h2('Email'),
      pp([
        t('If you write to '),
        link(editorialEmail, editorialMailto),
        t(
          ', we receive your email address and your message. We use them only to reply to you and, '
          'when you report an error, to keep a record of the correction. We never add you to a '
          'mailing list or share your message.',
        ),
      ]),
      h2('How stories are drafted'),
      p(
        'Stories are drafted with the help of Google\'s Gemini API, using only public research and '
        'regulatory text. No information about readers is ever sent to Gemini or any other AI '
        'service, because Chairside has none to send.',
      ),
      h2('Children'),
      p(
        'Chairside is written for adults and is not directed to children under 13. It collects no '
        'personal information from anyone, including children.',
      ),
      h2('Changes to this policy'),
      p(
        'If this policy changes, we will update this page and the date at the top. If a change ever '
        'affected what the app does with your data, we would say so in the app before it took effect.',
      ),
      h2('Contact'),
      pp([
        t('Questions about privacy: '),
        link(editorialEmail, editorialMailto),
        t('.'),
      ]),
    ],
  ),
]);
