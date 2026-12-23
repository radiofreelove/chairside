import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'prose.dart';
import 'window_light.dart';

/// Every page but the front page.
///
/// The title lies on a shaded flap with window light on it, and the text lies
/// on the lit page beside it.
class InnerPage extends StatelessComponent {
  /// Creates a page.
  const InnerPage({
    required this.tokens,
    required this.title,
    required this.lead,
    required this.sections,
    super.key,
  });

  /// The design tokens that hold the shape of the light.
  final DesignTokens tokens;

  /// The main heading.
  final String title;

  /// One or two sentences below the heading.
  final String lead;

  /// The parts of the page.
  final List<PageSection> sections;

  /// A short page needs no list of its parts.
  static const _listsPartsFrom = 4;

  @override
  Component build(BuildContext context) => div(classes: 'inner', [
    div(classes: 'flap', [
      WindowWash(tokens, WindowLightPlace.masthead),
      div(classes: 'flap-text', [
        h1([.text(title)]),
        p(classes: 'lead', inline(lead)),
        if (sections.length >= _listsPartsFrom)
          nav(
            classes: 'parts',
            attributes: const {'aria-label': 'On this page'},
            [
              ul([
                for (final part in sections)
                  li([
                    a(href: '#${part.id}', [.text(part.title)]),
                  ]),
              ]),
            ],
          ),
      ]),
    ]),
    div(classes: 'text', [for (final part in sections) part.build()]),
  ]);
}
