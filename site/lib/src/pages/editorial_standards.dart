import 'package:jaspr/jaspr.dart';

import '../contact.dart';
import '../html.dart';
import '../launch.dart';

/// How Chairside chooses, drafts, checks and corrects stories. Must match
/// docs/editorial-rules.md.
Component editorialStandardsPage(Launch _) => wrap([
  el(
    'div',
    cls: 'page-head',
    children: [
      h1('Editorial standards'),
      p('Last updated $policiesUpdated', cls: 'updated'),
    ],
  ),
  el(
    'div',
    cls: 'doc prose',
    children: [
      p(
        'Chairside publishes short, plain-language news about cancer research for patients and the '
        'people who care for them. This page explains what we publish, where it comes from, how it '
        'is written and checked, and how we fix mistakes.',
        cls: 'lead',
      ),
      h2('Educational news, not medical advice'),
      p(
        'Chairside reports on research and regulatory news. It does not diagnose, recommend '
        'treatments or doses, or interpret anyone\'s own situation. A finding that matters in a '
        'study may or may not apply to you. Please bring questions to your care team, and use '
        'Clinic Visit Prep to collect them.',
      ),
      h2('What we publish'),
      p('Each daily edition has at most six stories, chosen from:'),
      ul([
        'decisions by medicine regulators, such as new approvals and safety notices,',
        'clinical trials with results that may change practice,',
        'new or updated clinical guidelines and systematic reviews,',
        'advances in supportive care: easing symptoms and side effects such as nausea, pain, '
            'fatigue and infection risk.',
      ]),
      p(
        'Up to two places in each edition are held for supportive care when such stories are '
        'available, because quality of life matters every day of treatment.',
      ),
      h2('What we leave out'),
      ul([
        'studies only in animals or cells,',
        'trial plans without results,',
        'opinion pieces, commentaries and letters,',
        'press releases and promotional material,',
        'roundups that bundle many studies or drugs together,',
        'alarming headlines about risk without context,',
        'items older than 30 days, or 90 days for guidelines and systematic reviews.',
      ]),
      h2('Sources'),
      p(
        'Every story links its primary source: the regulator\'s notice, the journal article or the '
        'trial record. When several sources report the same study, we use the most authoritative '
        'one, in this order: the U.S. Food and Drug Administration, a peer-reviewed journal, the '
        'National Cancer Institute or a professional society, then any other source.',
      ),
      p(
        'Before drafting, we check for retracted papers, link papers to their trial registrations, '
        'and check each trial\'s status on ClinicalTrials.gov. Trials that were terminated or '
        'withdrawn are set aside.',
      ),
      h2('How AI is used'),
      p(
        'A language model, Google\'s Gemini, helps in two places: it drafts a first version of each '
        'story from the source\'s public text, and a second pass checks that each claim in the '
        'draft is supported by a sentence in the source. The model only ever sees public research '
        'and regulatory text, never anything about readers. It does not choose what is published.',
      ),
      h2('What the code checks'),
      p(
        'Before an editor sees a draft, and again before it is published, software checks that:',
      ),
      ul([
        'every number, unit and time period appears in the source,',
        'results are reported for the right measure, so a delay in growth is never described as '
            'longer survival,',
        'comparisons between treatments match the source, in the same direction,',
        'claims of longer survival rest on mature, statistically significant results,',
        'relative risk figures come with absolute numbers, so you can judge the size of an effect,',
        'the writing stays short and plain, within fixed limits for each part of the story,',
        'no hype or battle language is used.',
      ]),
      h2('Language'),
      p(
        'We write calmly and plainly. We do not use words such as cure, miracle, breakthrough, '
        'game changer, magic bullet, revolutionary, or the language of war and battle, except in '
        'established clinical terms such as breakthrough pain or the FDA\'s Breakthrough Therapy '
        'designation. We do not use exclamation marks.',
      ),
      h2('Hope, honestly'),
      p(
        'We look for real reasons for hope and report them carefully. When a study shows only a '
        'small benefit, such as a short delay in tumor growth without longer survival, we say so '
        'and keep the framing modest.',
      ),
      h2('A person approves every story'),
      p(
        'An editor reads each draft beside its source, edits it as needed, and approves or rejects '
        'it. Every edit is checked again by the same software. Nothing is published automatically. '
        'If the editor does not approve an edition on a given day, readers keep the last one, '
        'clearly dated.',
      ),
      h2('Corrections and retractions'),
      p(
        'When we get something wrong, we correct the story and add a short correction note that '
        'says what changed. If a source is retracted or a story should not have run, we remove it '
        'and the app marks any saved copy. Each week we re-check published stories against their '
        'sources for retractions and changes in trial status.',
      ),
      pp([
        t('To report an error, email '),
        link(editorialEmail, editorialMailto),
        t(' with the story\'s headline and what you think is wrong.'),
      ]),
      h2('Independence'),
      p(
        'Chairside carries no advertising and has no sponsors. No company pays for a story or '
        'reviews one before it is published.',
      ),
    ],
  ),
]);
