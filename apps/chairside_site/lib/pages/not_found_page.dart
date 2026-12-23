import 'package:jaspr/jaspr.dart';

import '../components/inner_page.dart';
import '../components/prose.dart';
import '../site_inputs.dart';

/// The page for an address that does not exist.
class NotFoundPage extends StatelessComponent {
  /// Creates the page.
  const NotFoundPage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) => InnerPage(
    tokens: inputs.tokens,
    title: "This page isn't here",
    lead: 'The address may have changed, or a letter may be missing.',
    sections: [
      PageSection('where-to-go', 'Where to go from here', [
        bullets(const [
          '[Go to the front page](/)',
          '[Get help with the app](/support)',
          '[See how stories are made](/editorial-standards)',
          '[See corrections and retractions](/corrections)',
        ]),
      ]),
    ],
  );
}
