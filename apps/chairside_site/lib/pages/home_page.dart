import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/device_studio.dart';
import '../components/facts.dart';
import '../components/prose.dart';
import '../components/window_light.dart';
import '../site_inputs.dart';

/// The front page: one long sheet with a fold down the middle.
///
/// What Chairside promises lies on the lit side. What backs it up lies on the
/// shaded side.
class HomePage extends StatelessComponent {
  /// Creates the page.
  const HomePage(this.inputs, {super.key});

  /// What the website is built from.
  final SiteInputs inputs;

  @override
  Component build(BuildContext context) => .fragment([
    _hero(),
    _ending(),
    _gates(),
    _authors(),
    _privacy(),
    _rest(),
  ]);

  Component _hero() => section(
    classes: 'spread hero',
    attributes: const {'aria-labelledby': 'promise'},
    [
      div(classes: 'lit', [
        const FoldLight.onPage(),
        div(classes: 'hero-words', [
          const h1(id: 'promise', [
            .text('Six cancer research stories at most. '),
            span(classes: 'then', [.text('Then rest.')]),
          ]),
          const p(classes: 'lead', [
            .text(
              'A short daily edition for people in cancer treatment and the '
              'people beside them. Every number is checked against its public '
              'source.',
            ),
          ]),
          const p([.text('No account. No ads. Nothing tracked.')]),
          _status(),
        ]),
      ]),
      div(classes: 'shade', [
        const FoldLight.onFold(),
        DeviceStudio(inputs.tokens),
      ]),
    ],
  );

  /// Where to get the app, or actions to try the sample before launch.
  Component _status() {
    final launch = inputs.launch;
    final url = launch.appStoreUrl;
    if (url != null) {
      return p([
        a(href: url, classes: 'main-link', [.text(launch.appStoreLabel)]),
      ]);
    }
    return const .fragment([
      div(classes: 'hero-actions', [
        a(href: '#studio-title', classes: 'main-link', [
          .text('Try the sample edition'),
        ]),
        a(href: '/editorial-standards', classes: 'secondary-link', [
          .text('Read our editorial standards'),
        ]),
      ]),
      p(classes: 'note', [
        .text(
          'Chairside is being built for iPhone and iPad. It is not in the App '
          'Store yet.',
        ),
      ]),
    ]);
  }

  static Component _ending() => _spread(
    id: 'an-ending',
    title: 'It has a last page',
    lit: [
      paragraph(
        'Cancer news can feel endless. An edition of Chairside is over after '
        'six stories or fewer. Then the window on the last page is fully lit, '
        'and the app tells you to rest.',
      ),
      paragraph(
        'Nothing waits below the last page. The app keeps no streaks, sends '
        'no notifications, and never asks you to sign in.',
      ),
    ],
    shade: [
      dl(classes: 'terms', [
        for (final (term, meaning) in const [
          (
            'The finding',
            'One sentence that says what was learned, and a plain label for '
                'how settled it is.',
          ),
          (
            'Why it matters',
            'A short paragraph and two or three key points, with real numbers '
                'for each group. Side effects and limits are there when the '
                'source reports them.',
          ),
          (
            AppCopy.glossaryHeading,
            'Plain definitions for clinical words, shown in the main story '
                'when needed.',
          ),
          (
            'Study notes',
            'How it works, what is still unknown, and the primary source with '
                'its publisher, publication date, and clinical identifiers '
                '(NCT, PMID, DOI). They stay folded until you open them.',
          ),
          ('The source', 'A link to the paper, notice, or decision itself.'),
        ]) ...[
          dt([.text(term)]),
          dd([.text(meaning)]),
        ],
      ]),
    ],
  );

  Component _gates() => _spread(
    id: 'seven-checks',
    title: 'Seven checks come first',
    lit: [
      paragraph(
        'Software does this work every morning. A story has to pass all seven '
        'checks, in this order. If anything is uncertain, the story is held '
        'back, and on some days that means there is no new edition.',
      ),
      paragraph('[Read the full method](/editorial-standards)'),
    ],
    shade: [
      ol(classes: 'gates', [
        for (final (name, meaning) in [
          (
            'A public source',
            'The story starts with one of ${inputs.sources.sources.length} '
                'reviewed sources, such as the FDA, PubMed, or '
                'ClinicalTrials.gov. Company press releases, opinion pieces, '
                'and animal studies are dropped.',
          ),
          (
            'A second look at the study',
            'The paper and its trial are looked up again. Retracted papers '
                'and stopped trials are dropped.',
          ),
          (
            'The kind of evidence',
            'Gemini Helium says what kind of evidence it is, and code '
                'compares that with the source.',
          ),
          (
            'A plain draft',
            'Gemini Helium writes the story from the public source text and '
                'nothing else.',
          ),
          (
            '$ruleCount code rules',
            'Code compares every number and unit, what was measured, who was '
                'compared, and any claim that people lived longer.',
          ),
          (
            'Two other AI models',
            'Llama 4 Scout has to find a word-for-word quote for each claim. '
                'Mistral Small 3.1 looks for overstatement, missing harms, '
                'and advice.',
          ),
          (
            'A score and a signature',
            'The lowest score from each judge counts, and a story needs '
                '$minCompositeScore out of ${maxAxisScore * 4}. The edition '
                'is signed, so the app can tell that nobody changed it.',
          ),
        ])
          li([
            strong([.text(name)]),
            p([.text(meaning)]),
          ]),
      ]),
    ],
  );

  static Component _authors() => _spread(
    id: 'who-writes',
    title: 'AI writes the stories',
    lit: [
      paragraph(
        'Gemini Helium, an AI model from Google, drafts every story. Two '
        'models from other companies check it: Llama 4 Scout from Meta and '
        'Mistral Small 3.1 from Mistral AI.',
      ),
      paragraph(
        'No person reads each story before it is published. A human editor '
        'handles corrections, retractions, and errors that readers report.',
      ),
    ],
    shade: [
      paragraph(
        'AI models make mistakes that sound right. That is why code checks '
        'the facts, why one objection stops a story, and why every story '
        'links to its source.',
        classes: 'lead',
      ),
      paragraph(
        'When a mistake gets through, the story is corrected or withdrawn, '
        'and the change is listed in public. '
        '[See corrections](/corrections)',
      ),
    ],
  );

  Component _privacy() => _spread(
    id: 'privacy',
    title: 'The app asks for one file',
    lit: [
      paragraph(
        'It downloads the edition of the day. Your topics, saved stories, '
        'questions, and notes stay on your device.',
      ),
      paragraph(
        inputs.launch.appStoreUrl == null
            ? 'The App Store privacy label will say Data Not Collected. This '
                  'website has no scripts, no cookies, and no analytics '
                  'either.'
            : 'The App Store privacy label says Data Not Collected. This '
                  'website has no scripts, no cookies, and no analytics '
                  'either.',
      ),
      paragraph('[Read the privacy policy](/privacy)'),
    ],
    shade: [
      const p(classes: 'request', [
        code([.text(AppLinks.editionUrl)]),
      ]),
      paragraph(
        'That is the only address the app contacts by itself. The request '
        'carries no account, no cookie, and nothing that you typed or chose.',
      ),
    ],
  );

  Component _rest() => section(
    classes: 'ending',
    attributes: const {'aria-labelledby': 'rest'},
    [
      WindowWash(inputs.tokens, WindowLightPlace.endCard),
      div(classes: 'ending-words', [
        const h2(id: 'rest', [.text(AppCopy.endCardHeadline)]),
        const p(classes: 'lead', [.text(AppCopy.endCardReminder)]),
      ]),
    ],
  );

  static Component _spread({
    required String id,
    required String title,
    required List<Component> lit,
    required List<Component> shade,
  }) => section(
    id: id,
    classes: 'spread',
    attributes: {'aria-labelledby': '$id-title'},
    [
      div(classes: 'lit', [
        div(classes: 'claim', [
          h2(id: '$id-title', [.text(title)]),
          ...lit,
        ]),
      ]),
      div(classes: 'shade', [div(classes: 'evidence-side', shade)]),
    ],
  );
}
