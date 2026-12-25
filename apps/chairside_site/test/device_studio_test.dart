import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:chairside_site/data/sample_studies.dart';
import 'package:html/dom.dart';
import 'package:test/test.dart';

import 'support/build.dart';

void main() {
  late Element studio;

  setUpAll(() async {
    studio = pageOf(
      await build(repositoryPublic),
      '/index.html',
    ).querySelector('.studio')!;
  });

  test('shows the CHALLENGE and SCALP studies', () {
    expect(sampleStudies.map((story) => story.primarySource.identifiers.doi), [
      '10.1056/NEJMoa2502760',
      '10.1001/jama.2016.20939',
    ]);
    expect(studio.querySelectorAll('article'), hasLength(2));
    for (final story in sampleStudies) {
      final words = wordsOf(studio);
      expect(words, contains(story.headline));
      expect(words, contains(story.whyItMatters));
      expect(words, contains(story.howItWorks));
      expect(words, contains(story.whatsMissing));
      for (final item in story.keyTakeaways) {
        expect(words, contains(item.label));
        expect(words, contains(item.text));
      }
      for (final item in story.glossary) {
        expect(words, contains(item.term));
        expect(words, contains(item.definition));
      }
      expect(
        studio.querySelectorAll('a').map((link) => link.attributes['href']),
        contains(story.primarySource.url),
      );
    }
  });

  test('places Words to know in layer one above actions, not inside notes', () {
    for (final article in studio.querySelectorAll('article.story')) {
      final children = article.children;
      final takeaways = children.indexWhere(
        (el) => el.classes.contains('takeaways'),
      );
      final glossary = children.indexWhere(
        (el) => el.classes.contains('glossary'),
      );
      final actions = children.indexWhere(
        (el) => el.classes.contains('actions'),
      );
      expect(glossary, greaterThan(takeaways));
      expect(glossary, lessThan(actions));
      expect(wordsOf(children[glossary]), contains(AppCopy.glossaryHeading));
      expect(children[glossary].querySelectorAll('details.word'), isNotEmpty);

      final notes = article.querySelector('details.notes')!;
      expect(notes.querySelectorAll('details.word'), isEmpty);
      expect(wordsOf(notes), isNot(contains(AppCopy.glossaryHeading)));
    }
  });

  test('shows full source citations inside study notes', () {
    final articles = studio.querySelectorAll('article.story');
    expect(articles, hasLength(sampleStudies.length));
    for (var i = 0; i < sampleStudies.length; i++) {
      final story = sampleStudies[i];
      final notes = articles[i].querySelector('details.notes')!;
      final paragraphs = notes.querySelectorAll('p').map(wordsOf).toList();
      final citation = formatSourceCitation(
        story.primarySource,
        nonBreakingDots: true,
      );
      expect(paragraphs, contains(story.primarySource.title));
      expect(notes.querySelectorAll('p.note').map(wordsOf), contains(citation));
    }
  });

  test('shows stories that pass every editorial rule', () {
    for (final story in sampleStudies) {
      final source = sampleSources[story.id]!;
      expect(checkDraft(StoryDraft.fromStory(story), source), isEmpty);
    }
  });

  test('never claims that a sample went through the AI checks', () {
    final words = wordsOf(studio);
    expect(words, contains('Sample story'));
    expect(words, isNot(contains(AppCopy.verificationFooter)));
    expect(words, isNot(contains('Gemini')));
    expect(words, isNot(contains('Llama')));
    expect(words, isNot(contains('Drafted by')));
  });

  test('has a working choice for every feature', () {
    List<String> choices(String name) => [
      for (final input in studio.querySelectorAll('input[name="$name"]'))
        wordsOf(studio.querySelector('label[for="${input.id}"]')),
    ];
    expect(choices('studio-look'), [
      AppCopy.lookMatch,
      AppCopy.lookDaylight,
      AppCopy.lookEvening,
    ]);
    expect(choices('studio-text'), [
      AppCopy.textStandard,
      AppCopy.textLarger,
      AppCopy.textLargest,
    ]);
    expect(choices('studio-hand'), [AppCopy.handRight, AppCopy.handLeft]);
    expect(studio.querySelectorAll('input[name="studio-page"]'), isEmpty);
    expect(studio.querySelectorAll('input[name="studio-topic"]'), hasLength(2));
    expect(studio.querySelectorAll('input[name="studio-save"]'), hasLength(2));
    expect(
      studio.querySelectorAll('summary').map(wordsOf),
      contains(AppCopy.layerTwoToggle),
    );
  });

  test('has every button of the dock in sight', () {
    final dock = studio.querySelector('.dock')!;
    expect(
      dock
          .querySelectorAll('summary')
          .map((summary) => wordsOf(summary.querySelector('span'))),
      [
        AppCopy.dockFilter,
        AppCopy.dockComfort,
        AppCopy.dockVisitPrep,
        AppCopy.dockAbout,
      ],
    );
    final filterSummary = dock.querySelector('.tool-filter > summary')!;
    expect(
      wordsOf(filterSummary.querySelector('.filter-one')),
      AppCopy.dockFilterCount(1),
    );
    expect(
      wordsOf(filterSummary.querySelector('.filter-two')),
      AppCopy.dockFilterCount(2),
    );
    final visitSummary = dock.querySelector('.tool-visit > summary')!;
    expect(
      wordsOf(visitSummary.querySelector('.visit-one')),
      AppCopy.dockVisitPrepCount(1),
    );
    expect(
      wordsOf(visitSummary.querySelector('.visit-two')),
      AppCopy.dockVisitPrepCount(2),
    );
    final turns = dock.querySelector('nav.turns')!;
    expect(turns.attributes['aria-label'], 'Sample edition pages');
    final links = turns.querySelectorAll('a.turn');
    expect(links, hasLength(6));
    expect(links.map(wordsOf).toSet(), {
      AppCopy.dockPrevious,
      AppCopy.dockNext,
      AppCopy.dockTop,
    });
    expect(
      {
        for (final link in links)
          link.classes.last: (link.attributes['href'], wordsOf(link)),
      },
      {
        'back-to-first': ('#studio-page-1', AppCopy.dockPrevious),
        'back-to-second': ('#studio-page-2', AppCopy.dockPrevious),
        'on-to-second': ('#studio-page-2', AppCopy.dockNext),
        'on-to-end': ('#studio-page-end', AppCopy.dockNext),
        'to-top-first': ('#studio-page-1', AppCopy.dockTop),
        'to-top-second': ('#studio-page-2', AppCopy.dockTop),
      },
    );
  });

  test('names each story page by its headline and gives each page an id', () {
    final pages = studio.querySelectorAll('.sheet-page');
    expect(pages.map((page) => page.id), [
      'studio-page-1',
      'studio-page-2',
      'studio-page-end',
    ]);
    for (final page in pages) {
      expect(page.attributes['role'], 'region');
      expect(page.attributes['tabindex'], '0');
    }
    for (var number = 1; number <= sampleStudies.length; number++) {
      final page = studio.querySelector('#studio-page-$number')!;
      expect(page.attributes['aria-labelledby'], 'studio-headline-$number');
      expect(page.attributes.containsKey('aria-label'), isFalse);
    }
    expect(
      studio.querySelector('#studio-page-end')!.attributes['aria-label'],
      AppCopy.railEnd,
    );
  });

  test('opens with the masthead and gives later stories a short header', () {
    final front = wordsOf(studio.querySelector('.page-1'));
    expect(front, contains(AppCopy.mastheadPresenceLine));
    expect(front, contains(AppCopy.mastheadDisclaimer));
    expect(studio.querySelector('.page-1 .running-head'), isNull);
    expect(
      wordsOf(studio.querySelector('.page-2 .running-head')),
      AppCopy.mastheadTitle,
    );
  });

  test('lets a reader scroll a long sheet with the keyboard', () {
    final bodies = studio.querySelectorAll('.tool-sheet > .sheet-body');
    expect(bodies, hasLength(4));
    for (final body in bodies) {
      expect(body.attributes['tabindex'], '0');
      expect(body.attributes['role'], 'region');
      expect(body.attributes['aria-label'], isNotEmpty);
    }
  });

  test('keeps the header free of buttons', () {
    for (final header in studio.querySelectorAll(
      '.masthead, .running-head, .rail',
    )) {
      expect(header.querySelectorAll('a, button, input, label'), isEmpty);
    }
  });

  test('says that a real edition has up to six stories', () {
    expect(
      wordsOf(studio.querySelector('.studio-words')),
      contains('up to six'),
    );
    expect(Edition.maxStories, 6);
  });

  test('ends with the resting card', () {
    final end = studio.querySelector('#studio-page-end')!;
    final words = wordsOf(end);
    expect(words, contains(AppCopy.endCardHeadline));
    expect(words, contains(AppCopy.endCardFilteredHeadline));
    expect(words, contains(AppCopy.endCardReminder));
    expect(wordsOf(end.querySelector('h3.rest-all')), AppCopy.endCardHeadline);
    expect(
      wordsOf(end.querySelector('h3.rest-filtered')),
      AppCopy.endCardFilteredHeadline,
    );
    expect(
      end.querySelectorAll(
        'a, button, input, summary, label, select, textarea, [tabindex]',
      ),
      isEmpty,
    );
  });

  test('starts on the first story with the look of the device', () {
    expect(
      studio
          .querySelectorAll('input')
          .where((input) => input.attributes.containsKey('checked'))
          .map((input) => input.id),
      unorderedEquals([
        'studio-look-match',
        'studio-text-standard',
        'studio-hand-right',
      ]),
    );
  });

  test('asks readers for nothing in writing', () {
    expect(studio.querySelectorAll('textarea'), isEmpty);
    expect(
      studio.querySelectorAll('input').map((input) => input.attributes['type']),
      everyElement(anyOf('radio', 'checkbox')),
    );
  });
}
