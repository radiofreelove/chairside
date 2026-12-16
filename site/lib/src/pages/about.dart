import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../html.dart';
import '../launch.dart';

/// Who makes Chairside, who edits it and how it is paid for.
///
/// Search engines and readers both ask "who is behind this?" of health news.
/// This page answers plainly, without titles or credentials Chairside does
/// not have.
Component aboutPage(Launch launch) {
  final repository = launch.sourceRepositoryUrl;
  return wrap([
    el(
      'div',
      cls: 'page-head prose',
      children: [
        h1('About Chairside'),
        p(
          'Chairside is an independent daily edition of cancer research news, made for the long '
          'hours of treatment.',
          cls: 'lead',
        ),
      ],
    ),
    el(
      'div',
      cls: 'doc prose',
      children: [
        h2('Why it exists'),
        p(
          'An infusion can take most of a day. Many people spend it with a phone in one hand, '
          'curious about what is new in cancer research and tired of both hype and doom. '
          'Chairside is written for that chair, and for the person sitting beside it: a few calm, '
          'plain stories a day, each tied to its source, and then a clear end.',
        ),
        h2('Who makes it'),
        p(
          'Chairside is run by one independent editor, who reads every story beside its source '
          'and approves, edits or rejects it before anything is published.',
        ),
        p(
          'The editor is not a doctor, nurse or pharmacist, and Chairside is built around that '
          'fact. Every story links its primary source. Software checks every number, comparison '
          'and survival claim against that source before the editor sees a draft, and again '
          'before it is published. Chairside never tells readers what a study means for their '
          'own care: that conversation belongs with their care team.',
        ),
        h2('How stories are made'),
        pp([
          t(
            'Chairside gathers news from public sources such as regulators, medical journals and '
            'the ClinicalTrials.gov registry. A language model drafts each summary from the '
            "source's public text alone, software checks it, and the editor decides. The full "
            'method, including how AI is used, is in our ',
          ),
          link('editorial standards', '/editorial-standards'),
          t('. When we get something wrong, it goes in our '),
          link('corrections log', '/corrections'),
          t('.'),
        ]),
        h2('How it is paid for'),
        p(
          'Chairside carries no advertising and has no sponsors, and no company pays for a story '
          'or reviews one before it is published. Its running costs, mostly the AI service that '
          'drafts summaries, come to a few dollars a month and are paid by the editor.',
        ),
        if (repository != null) ...[
          h2('Open source'),
          pp([
            t(
              'The software behind Chairside is open source under the MIT License. The code, '
              'the editorial rules that check every story and the instructions given to the '
              'language model are all ',
            ),
            link('published on GitHub', repository),
            t('.'),
          ]),
        ],
        h2('Contact'),
        pp([
          t('Questions, corrections and ideas are welcome at '),
          link(editorialEmail, editorialMailto),
          t(
            '. A person reads every message. Please leave out medical records and personal health '
            'details: we cannot advise on anyone\'s care.',
          ),
        ]),
      ],
    ),
  ]);
}
