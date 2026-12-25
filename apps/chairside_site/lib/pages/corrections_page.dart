import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/inner_page.dart';
import '../components/prose.dart';
import '../site_inputs.dart';

/// How to report an error, and every correction so far.
class CorrectionsPage extends StatelessComponent {
  /// Creates the page.
  const CorrectionsPage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) {
    final entries = inputs.corrections.entries;
    return InnerPage(
      tokens: inputs.tokens,
      title: 'Corrections and retractions',
      lead: 'What was wrong, when it changed, and why.',
      sections: [
        PageSection('log', 'Published changes', [
          if (entries.isEmpty)
            paragraph('No corrections or retractions yet.')
          else
            for (final entry in entries) _entry(entry),
        ]),
        PageSection('report', 'Report an error', [
          paragraph(
            'Email [${AppLinks.reportEmail}](mailto:${AppLinks.reportEmail}) '
            'with the headline and what looks wrong. Please leave out health '
            'details about yourself or anyone else.',
          ),
        ]),
        PageSection('promise', 'What happens next', [
          paragraph(
            'If a fact is wrong, the story is corrected, marked, and listed '
            'here.',
          ),
          paragraph(
            'If a source is retracted, the story comes out of the edition the '
            'same day that we learn of it. Every Monday, software looks up '
            'each published study again.',
          ),
          paragraph(
            'Saved copies get the same note the next time the app downloads '
            'an edition. ${AppCopy.dockVisitPrep} flags any retracted saved '
            'story, shows a count until you remove it, and leaves retracted '
            'stories out when you share or print your visit list.',
          ),
        ]),
      ],
    );
  }

  static Component _entry(CorrectionEntry entry) =>
      article(classes: 'correction', [
        h3([.text(entry.headline)]),
        p(classes: 'correction-date', [
          .text(
            '${switch (entry.kind) {
              CorrectionKind.correction => 'Correction',
              CorrectionKind.retraction => 'Retraction',
            }}, ${formatLongDate(entry.date)}',
          ),
        ]),
        p([.text(entry.note)]),
        p([
          a(href: entry.sourceUrl, const [.text(AppCopy.sourceLink)]),
        ]),
      ]);
}
