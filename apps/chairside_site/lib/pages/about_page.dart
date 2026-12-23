import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/jaspr.dart';

import '../components/facts.dart';
import '../components/inner_page.dart';
import '../components/prose.dart';
import '../site_inputs.dart';

/// Who publishes Chairside, why software writes it, and who pays.
class AboutPage extends StatelessComponent {
  /// Creates the page.
  const AboutPage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) {
    final repository = inputs.launch.sourceRepoUrl;
    final monthlyLimit = shortDollars(SpendCaps.standard.perMonthMicroUsd);
    return InnerPage(
      tokens: inputs.tokens,
      title: AppCopy.aboutTitle,
      lead:
          'Quiet company in the infusion chair, from an independent '
          'publisher.',
      sections: [
        PageSection('publisher', 'Who publishes it', [
          paragraph(
            'Chairside is an independent project. Its publisher is not a '
            'doctor, a nurse, or any other kind of clinician.',
          ),
          paragraph(
            'So the stories report what a public source says, link to it, and '
            'never tell anyone what to do about treatment. Your care team '
            'knows your situation. Chairside does not.',
          ),
        ]),
        PageSection('software', 'Why software writes it', [
          paragraph(
            'New findings come out every day, and most are written for '
            'specialists. Software can read the same public sources every '
            'morning and apply the same rules to each one.',
          ),
          paragraph(
            'It can also be wrong in ways that sound right. For that reason '
            'no single model decides anything: code checks the facts, two '
            'other models check the draft, and one objection stops the story. '
            '[Read the full method](/editorial-standards)',
          ),
        ]),
        PageSection('open-source', 'Why the code is open', [
          if (repository != null)
            paragraph(
              'The rules, the instructions to the AI models, the list of '
              'sources, and the spending limits are public under the MIT '
              'license. Anyone can read them, run the checks, and point out a '
              'mistake. [Read the source code on GitHub]($repository)',
            )
          else
            paragraph(
              'The rules, the instructions to the AI models, the list of '
              'sources, and the spending limits will be public under the MIT '
              'license, so that anyone can read them and point out a mistake.',
            ),
        ]),
        PageSection('tracking', 'Why nothing is tracked', [
          paragraph(
            'What a person reads about cancer says a lot about their life. '
            'The safest way to handle that is never to receive it. The app '
            'has no account and no analytics, and what you save or write '
            'stays on your device. '
            '[Read the privacy policy](/privacy)',
          ),
        ]),
        PageSection('money', 'How it is paid for', [
          paragraph(
            'The app is free. It has no ads, no sponsors, no paid placement, '
            'and nothing to buy. The publisher pays the running costs, and '
            'code stops all AI spending at $monthlyLimit a month.',
          ),
        ]),
        PageSection('contact', 'How to write to us', [
          paragraph(
            'Email [${AppLinks.reportEmail}](mailto:${AppLinks.reportEmail}). '
            'Please leave out details about your own health.',
          ),
        ]),
      ],
    );
  }
}
