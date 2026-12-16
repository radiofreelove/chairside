import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../html.dart';
import '../launch.dart';

/// Support page, linked from App Store Connect.
Component supportPage(Launch launch) => wrap([
  el('div', cls: 'page-head', children: [h1('Support')]),
  el(
    'div',
    cls: 'doc prose',
    children: [
      pp([
        t(
          'For help with the app, a question about a story, or to report an error, email ',
        ),
        link(editorialEmail, editorialMailto),
        t('. A person reads every message.'),
      ], cls: 'lead'),
      p(
        'Please do not include medical records or personal health details. We cannot give advice '
        'about anyone\'s care, and we do not need those details to help with the app.',
      ),
      h2('Common questions'),
      el(
        'dl',
        cls: 'faq',
        children: [
          ..._whereToGet(launch),
          for (final (question, answer) in _faq) ...[
            el('dt', children: [t(question)]),
            el('dd', children: [t(answer)]),
          ],
        ],
      ),
    ],
  ),
]);

List<Component> _whereToGet(Launch launch) {
  final url = launch.appStoreUrl;
  return [
    el('dt', children: [t('Where can I get Chairside?')]),
    el(
      'dd',
      children: [
        if (url == null)
          t(
            'Chairside for iPhone and iPad is coming soon to the App Store in the United States. '
            'It will need iOS 17 or later.',
          )
        else ...[
          t(
            'Chairside for iPhone and iPad is on the App Store in the United States and needs '
            'iOS 17 or later: ',
          ),
          link(launch.appStoreCallToAction, url),
          t('.'),
        ],
      ],
    ),
  ];
}

const _faq = [
  (
    'Do I need an account?',
    'No. Open the app and read. There is nothing to sign up for.',
  ),
  (
    'Where are my saved stories and notes?',
    'On your device only. Chairside does not sync them between devices, and deleting the app '
        'deletes them. You can share or print your visit list to keep a copy.',
  ),
  (
    'Why are there only six stories?',
    'On purpose. Treatment days are long, and Chairside is meant to end. Each edition holds at '
        'most six stories, then lets you rest.',
  ),
  (
    'Can I make the text bigger?',
    'Yes. Chairside follows your device text size, including the largest accessibility sizes, '
        'and the Comfort settings add two more steps up. Comfort settings also switch between warm '
        'dark and warm paper colors and move the buttons to your left or right hand.',
  ),
  (
    'Does Chairside work with VoiceOver?',
    'Yes. Every screen is labeled for VoiceOver, and Chairside respects Reduce Motion and '
        'Increase Contrast.',
  ),
  (
    'Can I read without a connection?',
    'Yes. Chairside keeps the most recent edition on your device and shows its date. It fetches '
        'a new one when you are back online.',
  ),
  (
    'How do I report a mistake in a story?',
    'Email editorial@readchairside.com with the story\'s headline and what you think is wrong. '
        'The editor will review it and publish a correction if needed.',
  ),
  (
    'Does Chairside give medical advice?',
    'No. Chairside is educational news. Please talk with your care team about your own care.',
  ),
];
