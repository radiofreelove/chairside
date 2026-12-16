import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../corrections.dart';
import '../html.dart';
import '../launch.dart';

/// How to report an error, what happens next, and the public log of every
/// correction and retraction.
Component correctionsPage(Launch _) => wrap([
  el(
    'div',
    cls: 'page-head prose',
    children: [
      h1('Corrections'),
      p(
        'When Chairside gets something wrong, it says so. This page lists every correction and '
        'retraction, newest first.',
        cls: 'lead',
      ),
    ],
  ),
  el(
    'div',
    cls: 'doc prose',
    children: [
      h2('Report an error'),
      pp([
        t('Email '),
        link(editorialEmail, editorialMailto),
        t(
          " with the story's headline, the date of its edition and what you think is wrong. "
          'Please leave out medical records and personal health details.',
        ),
      ]),
      h2('What happens next'),
      p(
        'The editor checks the story against its source. If the story is wrong, it is corrected '
        'and carries a short note saying what changed. If its source was retracted, or the story '
        'should not have run, it is removed, and the app marks any copy a reader saved. Each '
        'week, published stories are also checked again for retracted sources and changes in '
        'trial status. Every correction and retraction is listed below.',
      ),
      h2('Log'),
      if (corrections.isEmpty)
        p('No corrections or retractions have been published yet.')
      else
        el(
          'ol',
          cls: 'corrections',
          children: [
            for (final entry in corrections)
              el(
                'li',
                children: [
                  el('h3', children: [t(entry.headline)]),
                  p(
                    '${entry.kind.label} on ${entry.date}. '
                    'First published in the edition of ${entry.editionDate}.',
                    cls: 'note',
                  ),
                  p(entry.note),
                ],
              ),
          ],
        ),
    ],
  ),
]);
