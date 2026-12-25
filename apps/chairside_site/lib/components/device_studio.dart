import 'package:chairside_core/chairside_core.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../data/sample_studies.dart';
import 'icons.dart';
import 'panes.dart';
import 'prose.dart';
import 'window_light.dart';

/// A phone on the page that works without a script.
///
/// Every control is a native one: fragment links turn the page with `:target`,
/// radio buttons set the look, checkboxes choose topics and save stories, and
/// disclosure elements open the notes and the tools. The style sheet reads
/// their state with `:target` and `:has()`.
class DeviceStudio extends StatelessComponent {
  /// Creates the phone from the design [tokens].
  const DeviceStudio(this.tokens, {super.key});

  /// The design tokens that the app uses too.
  final DesignTokens tokens;

  @override
  Component build(BuildContext context) => div(classes: 'studio', [
    div(classes: 'studio-words', [
      const h2(id: 'studio-title', classes: 'studio-title', [
        .text('Try a sample edition'),
      ]),
      const p([
        .text(
          'Turn the page, open study notes, or change the look, with up to '
          'six stories in a real edition.',
        ),
      ]),
    ]),
    div(classes: 'device', [
      for (final (index, story) in sampleStudies.indexed)
        _StoryPage(tokens: tokens, story: story, number: index + 1),
      _restingPage(),
      _dock(),
    ]),
  ]);

  Component _restingPage() => div(
    id: 'studio-page-end',
    classes: 'sheet-page page-end',
    attributes: const {
      'role': 'region',
      'aria-label': AppCopy.railEnd,
      'tabindex': '0',
    },
    [
      WindowWash(tokens, WindowLightPlace.endCard),
      const div(classes: 'rest', [
        h3(classes: 'rest-all', [.text(AppCopy.endCardHeadline)]),
        h3(classes: 'rest-filtered', [.text(AppCopy.endCardFilteredHeadline)]),
        p([.text(AppCopy.endCardReminder)]),
      ]),
    ],
  );

  /// Six buttons in two level rows: the tools, then the way through the
  /// edition. The style sheet shows the two that fit the open page.
  static Component _dock() => div(classes: 'dock', [
    div(classes: 'tools', [
      _tool(
        LineIcon.filter,
        AppCopy.dockFilter,
        _filterSheet(),
        toolClass: 'tool-filter',
        stateLabels: [
          span(classes: 'when-closed filter-one', [
            .text(AppCopy.dockFilterCount(1)),
          ]),
          span(classes: 'when-closed filter-two', [
            .text(AppCopy.dockFilterCount(2)),
          ]),
        ],
      ),
      _tool(LineIcon.comfort, AppCopy.dockComfort, _comfortSheet()),
      _tool(
        LineIcon.visitPrep,
        AppCopy.dockVisitPrep,
        _visitSheet(),
        toolClass: 'tool-visit',
        stateLabels: [
          span(classes: 'when-closed visit-one', [
            .text(AppCopy.dockVisitPrepCount(1)),
          ]),
          span(classes: 'when-closed visit-two', [
            .text(AppCopy.dockVisitPrepCount(2)),
          ]),
        ],
      ),
      _tool(LineIcon.about, AppCopy.dockAbout, _aboutSheet()),
    ]),
    nav(
      classes: 'turns',
      attributes: const {'aria-label': 'Sample edition pages'},
      [
        for (final (page, name) in [('1', 'first'), ('2', 'second')])
          a(href: '#studio-page-$page', classes: 'turn back-to-$name', [
            LineIcon.previous.draw(),
            const span([.text(AppCopy.dockPrevious)]),
          ]),
        for (final (page, name) in [('2', 'second'), ('end', 'end')])
          a(href: '#studio-page-$page', classes: 'turn on on-to-$name', [
            const span([.text(AppCopy.dockNext)]),
            LineIcon.next.draw(),
          ]),
        for (final (page, name) in [('1', 'first'), ('2', 'second')])
          a(href: '#studio-page-$page', classes: 'turn on to-top-$name', [
            const span([.text(AppCopy.dockTop)]),
            LineIcon.top.draw(),
          ]),
      ],
    ),
  ]);

  /// A tool and the sheet that it opens.
  ///
  /// The tools share one name, so opening one closes another.
  static Component _tool(
    LineIcon icon,
    String name,
    List<Component> sheet, {
    String? toolClass,
    List<Component> stateLabels = const [],
  }) => details(
    classes: toolClass == null ? 'tool' : 'tool $toolClass',
    attributes: const {'name': 'studio-tool'},
    [
      summary([
        icon.draw(classes: 'when-closed'),
        span(
          classes: stateLabels.isEmpty
              ? 'when-closed'
              : 'when-closed tool-default',
          [.text(name)],
        ),
        ...stateLabels,
        const span(classes: 'when-open', [.text(AppCopy.sheetClose)]),
      ]),
      div(classes: 'tool-sheet', [
        // The body scrolls, so a keyboard has to be able to reach it.
        div(
          classes: 'sheet-body',
          attributes: {'role': 'region', 'aria-label': name, 'tabindex': '0'},
          sheet,
        ),
      ]),
    ],
  );

  static List<Component> _filterSheet() => [
    const h3([.text(AppCopy.filterTitle)]),
    const p(classes: 'note', [.text(AppCopy.filterIntro)]),
    div(classes: 'choices', [
      for (final (index, story) in sampleStudies.indexed)
        ..._choice(
          InputType.checkbox,
          name: 'studio-topic',
          id: 'studio-topic-${index + 1}',
          text: story.cancerTag.wire,
        ),
    ]),
  ];

  static List<Component> _comfortSheet() => [
    const h3([.text(AppCopy.comfortTitle)]),
    _choices(AppCopy.comfortLook, 'studio-look', const [
      ('match', AppCopy.lookMatch),
      ('daylight', AppCopy.lookDaylight),
      ('evening', AppCopy.lookEvening),
    ]),
    _choices(AppCopy.comfortText, 'studio-text', const [
      ('standard', AppCopy.textStandard),
      ('larger', AppCopy.textLarger),
      ('largest', AppCopy.textLargest),
    ]),
    _choices(AppCopy.comfortHand, 'studio-hand', const [
      ('right', AppCopy.handRight),
      ('left', AppCopy.handLeft),
    ]),
  ];

  static List<Component> _visitSheet() => [
    const h3([.text(AppCopy.visitTitle)]),
    const p(classes: 'note', [.text(AppCopy.visitIntro)]),
    const p(classes: 'visit-empty', [.text(AppCopy.visitEmpty)]),
    for (final (index, story) in sampleStudies.indexed)
      div(classes: 'visit-story visit-story-${index + 1}', [
        h4([.text(story.headline)]),
        const p(classes: 'visit-label', [.text(AppCopy.visitQuestion)]),
        p([.text(sampleQuestions[story.id]!)]),
      ]),
    const p(classes: 'note', [
      .text(
        'The questions here are samples. In the app you write your own, and '
        'you can print or share the list.',
      ),
    ]),
  ];

  static List<Component> _aboutSheet() => [
    const h3([.text(AppCopy.aboutTitle)]),
    const p([.text(AppCopy.aboutWhat)]),
    const p([.text(AppCopy.aboutPrivacy)]),
    const p([.text(AppCopy.aboutReminder)]),
    paragraph('[${AppCopy.aboutMethodLink}](/editorial-standards)'),
  ];
}

/// One story as the app shows it.
///
/// The first story of an edition stands under the masthead. Later stories get
/// a short header, so more of the page is theirs. The style sheet decides,
/// because the topic filter can make the second story the first.
class _StoryPage extends StatelessComponent {
  const _StoryPage({
    required this.tokens,
    required this.story,
    required this.number,
  });

  final DesignTokens tokens;
  final Story story;
  final int number;

  @override
  Component build(BuildContext context) {
    final headlineId = 'studio-headline-$number';
    final certainty = evidenceCertainty(
      story.evidenceStage,
      pathway: story.approvalPathway,
    );
    return div(
      id: 'studio-page-$number',
      classes: 'sheet-page page-$number',
      attributes: {
        'role': 'region',
        'aria-labelledby': headlineId,
        'tabindex': '0',
      },
      [
        div(classes: 'masthead', [
          WindowWash(tokens, WindowLightPlace.masthead),
          const p(classes: 'masthead-name', [.text(AppCopy.mastheadTitle)]),
          const p(classes: 'masthead-date', [.text('Sample edition')]),
          const p(classes: 'masthead-line', [
            .text(AppCopy.mastheadPresenceLine),
          ]),
          const p(classes: 'masthead-notice', [
            .text(AppCopy.mastheadDisclaimer),
          ]),
        ]),
        if (number > 1)
          const p(classes: 'running-head', [.text(AppCopy.mastheadTitle)]),
        _rail(classes: 'rail in-all', number, sampleStudies.length),
        _rail(classes: 'rail in-one', 1, 1),
        article(
          classes: 'story',
          attributes: {'aria-labelledby': headlineId},
          [
            p(classes: 'badge', [.text(story.badgeLine)]),
            h3(id: headlineId, [.text(story.headline)]),
            div(classes: 'evidence', [
              EvidenceSteps(tokens.panes, certainty),
              p([
                .text(
                  AppCopy.evidenceStep(
                    certainty.label,
                    certainty.steps,
                    EvidenceCertainty.maxSteps,
                  ),
                ),
              ]),
            ]),
            p(classes: 'why', [.text(story.whyItMatters)]),
            if (findComparison(story.whyItMatters) case final numbers?)
              ComparisonBars(numbers),
            ul(classes: 'takeaways', [
              for (final item in story.keyTakeaways)
                li([
                  strong([.text(item.label)]),
                  .text(' ${item.text}'),
                ]),
            ]),
            if (story.glossary.isNotEmpty)
              div(classes: 'glossary', [
                const h4([.text(AppCopy.glossaryHeading)]),
                for (final item in story.glossary)
                  details(classes: 'word', [
                    _unfolds(item.term),
                    p([.text(item.definition)]),
                  ]),
              ]),
            div(classes: 'actions', [
              ..._choice(
                InputType.checkbox,
                name: 'studio-save',
                id: 'studio-save-$number',
                text: AppCopy.saveOff,
                chosenText: AppCopy.saveOn,
              ),
              ..._choice(
                InputType.checkbox,
                name: 'studio-nod',
                id: 'studio-nod-$number',
                text: AppCopy.nodOff,
                chosenText: AppCopy.nodOn,
              ),
            ]),
            _notes(),
          ],
        ),
      ],
    );
  }

  Component _rail(int current, int total, {required String classes}) =>
      div(classes: classes, [
        ProgressRail(tokens: tokens.panes, current: current, total: total),
        p([.text(AppCopy.storyPosition(current, total))]),
      ]);

  Component _notes() => details(classes: 'notes', [
    _unfolds(AppCopy.layerTwoToggle),
    const h4([.text(AppCopy.howItWorks)]),
    p([.text(story.howItWorks)]),
    const h4([.text(AppCopy.whatsMissing)]),
    p([.text(story.whatsMissing)]),
    const h4([.text(AppCopy.sourceHeading)]),
    p([.text(story.primarySource.title)]),
    p(classes: 'note', [
      .text(formatSourceCitation(story.primarySource, nonBreakingDots: true)),
    ]),
    p([
      a(href: story.primarySource.url, classes: 'capsule', [
        .text('${AppCopy.sourceLink} at ${story.primarySource.publisher}'),
      ]),
    ]),
    const p(classes: 'note', [.text('Sample story\u00A0· Not medical advice')]),
  ]);
}

/// The button that opens and folds away a piece of text.
Component _unfolds(String text) => summary(classes: 'capsule', [
  .text(text),
  LineIcon.unfold.draw(classes: 'unfold'),
]);

/// A visually hidden native control paired with a visible label.
Component _hiddenInput(
  InputType type, {
  required String name,
  required String id,
  bool isChecked = false,
}) => input<bool>(
  type: type,
  name: name,
  id: id,
  checked: isChecked ? true : null,
  classes: 'visually-hidden',
);

/// A control drawn as a capsule. The words can change once it is chosen.
List<Component> _choice(
  InputType type, {
  required String name,
  required String id,
  required String text,
  String? chosenText,
  bool isChecked = false,
}) => [
  _hiddenInput(type, name: name, id: id, isChecked: isChecked),
  label(htmlFor: id, classes: 'capsule', [
    LineIcon.chosen.draw(classes: 'when-chosen'),
    if (chosenText == null)
      span([.text(text)])
    else ...[
      span(classes: 'when-not-chosen', [.text(text)]),
      span(classes: 'when-chosen', [.text(chosenText)]),
    ],
  ]),
];

/// One question with one answer, such as the look.
Component _choices(String title, String name, List<(String, String)> options) =>
    fieldset(classes: 'choices', [
      legend([.text(title)]),
      for (final (index, (id, text)) in options.indexed)
        ..._choice(
          InputType.radio,
          name: name,
          id: '$name-$id',
          text: text,
          isChecked: index == 0,
        ),
    ]);
