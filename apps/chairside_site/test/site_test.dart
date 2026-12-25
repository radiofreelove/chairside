import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_site/chairside_site.dart';
import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:html/dom.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/build.dart';
import 'support/page_verifier.dart';

const _pages = [
  '/index.html',
  '/about.html',
  '/editorial-standards.html',
  '/corrections.html',
  '/accessibility.html',
  '/privacy.html',
  '/support.html',
  '/404.html',
];

void main() {
  final sites = <String, Map<String, Uint8List>>{};

  setUpAll(() async {
    for (final MapEntry(key: name, value: launch) in launchStates.entries) {
      sites[name] = await build(launch);
    }
  });

  for (final name in launchStates.keys) {
    group(name, () {
      for (final path in _pages) {
        test('$path has no problems', () {
          expect(PageVerifier(sites[name]!).problemsOf(path), isEmpty);
        });
      }

      test('holds the eight pages and the files they need', () {
        final paths = sites[name]!.keys.toSet();
        expect(paths.where((path) => path.endsWith('.html')), _pages.toSet());
        expect(
          paths.difference(_pages.toSet())
            ..removeWhere((path) => path.startsWith('/assets/styles.')),
          {
            '/_headers',
            '/.well-known/security.txt',
            '/apple-touch-icon.png',
            '/favicon.svg',
            '/fonts/ChairsideDisplay-Variable.woff2',
            '/fonts/ChairsideFigures-Variable.woff2',
            '/fonts/ChairsideText-Variable.woff2',
            '/robots.txt',
            '/sitemap.xml',
            '/social-card.png',
          },
        );
      });
    });
  }

  group('files', () {
    late Map<String, Uint8List> site;
    setUp(() => site = sites['repository public']!);

    test('names the style sheet after its content', () {
      final path = site.keys.singleWhere((path) => path.startsWith('/assets/'));
      final digest = '${sha256.convert(site[path]!)}'.substring(0, 12);
      expect(path, '/assets/styles.$digest.css');
      for (final page in _pages) {
        final link = pageOf(
          site,
          page,
        ).querySelectorAll('link[rel="stylesheet"]').single;
        expect(link.attributes['href'], path, reason: page);
      }
    });

    test('carries the reviewed header rules', () {
      expect(
        site['/_headers'],
        File(p.join(repositoryRoot().path, 'edge', 'site_headers'))
            .readAsBytesSync(),
      );
    });

    test('lists every page but the not-found page in the sitemap', () {
      final text = utf8.decode(site['/sitemap.xml']!);
      expect(
        RegExp('<loc>(.*?)</loc>').allMatches(text).map((match) => match[1]),
        [
          'https://readchairside.com/',
          'https://readchairside.com/about',
          'https://readchairside.com/editorial-standards',
          'https://readchairside.com/corrections',
          'https://readchairside.com/accessibility',
          'https://readchairside.com/privacy',
          'https://readchairside.com/support',
        ],
      );
    });

    test('lets search engines in', () {
      expect(utf8.decode(site['/robots.txt']!).split('\n'), [
        'User-agent: *',
        'Allow: /',
        '',
        'Sitemap: https://readchairside.com/sitemap.xml',
        '',
      ]);
    });

    test('says how to report a security problem for one year', () {
      final lines = utf8.decode(site['/.well-known/security.txt']!).split('\n');
      expect(lines, contains('Contact: mailto:editorial@readchairside.com'));
      expect(lines, contains('Expires: 2028-01-15T00:00:00Z'));
      expect(
        lines,
        contains(
          'Canonical: https://readchairside.com/.well-known/security.txt',
        ),
      );
      expect(
        lines,
        contains(
          'Contact: https://github.com/radiofreelove/chairside/security/'
          'advisories/new',
        ),
      );
      expect(
        utf8.decode(sites['before launch']!['/.well-known/security.txt']!),
        isNot(contains('github.com')),
      );
    });

    test('has pictures of the right size with no see-through parts', () {
      for (final (path, width, height) in [
        ('/apple-touch-icon.png', 180, 180),
        ('/social-card.png', 1200, 630),
      ]) {
        final data = ByteData.sublistView(site[path]!);
        expect(data.getUint32(0), 0x89504e47, reason: path);
        expect(data.getUint32(16), width, reason: path);
        expect(data.getUint32(20), height, reason: path);
        // Color type 2 is red, green, and blue with no alpha channel.
        expect(data.getUint8(25), 2, reason: path);
      }
    });

    test('comes out the same every time', () async {
      final again = await build(repositoryPublic);
      expect(again.keys, site.keys);
      for (final MapEntry(key: path, value: bytes) in again.entries) {
        expect(
          const ListEquality<int>().equals(bytes, site[path]),
          isTrue,
          reason: path,
        );
      }
    });
  });

  group('launch switches', () {
    test('the committed switches show a public repository and no app', () {
      final launch = SiteInputs.read(repositoryRoot(), now: buildTime).launch;
      expect(launch.sourceRepoUrl, repositoryPublic.sourceRepoUrl);
      expect(launch.appStoreId, isNull);
      expect(launch.preOrder, isFalse);
      expect(launch.calibration, isNull);
    });

    test('never link to an app or a repository that is not public', () {
      for (final page in _pages) {
        final text = utf8.decode(sites['before launch']![page]!);
        expect(text, isNot(contains('apps.apple.com')), reason: page);
        expect(text, isNot(contains('github.com')), reason: page);
        expect(text, isNot(contains('apple-itunes-app')), reason: page);
      }
      expect(
        wordsOf(pageOf(sites['before launch']!, '/index.html').body),
        contains('not in the App Store yet'),
      );
    });

    test('link to the repository once it is public', () {
      expect(
        pageOf(
          sites['repository public']!,
          '/about.html',
        ).querySelectorAll('main a').map((link) => link.attributes['href']),
        contains('https://github.com/radiofreelove/chairside'),
      );
    });

    test('link to the App Store once the app is there', () {
      for (final (name, words) in [
        ('App Store live', 'Get Chairside on the App Store'),
        ('pre-order', 'Pre-order Chairside on the App Store'),
      ]) {
        final page = pageOf(sites[name]!, '/index.html');
        final links = page.querySelectorAll(
          'a[href^="https://apps.apple.com"]',
        );
        expect(links, isNotEmpty, reason: name);
        for (final link in links) {
          expect(
            link.attributes['href'],
            'https://apps.apple.com/us/app/id1234567890',
          );
          expect(wordsOf(link), words);
        }
        expect(
          page
              .querySelector('meta[name="apple-itunes-app"]')
              ?.attributes['content'],
          'app-id=1234567890',
        );
        expect(wordsOf(page.body), isNot(contains('not in the App Store yet')));
      }
    });

    test('read every value', () {
      final launch = LaunchSettings.parse(
        '{"app_store_id":"6740000000","pre_order":true,'
        '"source_repo_url":"https://github.com/x/y",'
        '"calibration":{"finished_on":"2027-02-01","stories":30,'
        '"stories_with_errors":1}}',
      );
      expect(launch.appStoreId, '6740000000');
      expect(launch.preOrder, isTrue);
      expect(launch.sourceRepoUrl, 'https://github.com/x/y');
      expect(launch.calibration!.finishedOn, CalendarDate.parse('2027-02-01'));
      expect(launch.calibration!.stories, 30);
      expect(launch.calibration!.storiesWithErrors, 1);
    });

    test('refuse a broken setting', () {
      for (final text in [
        '{}',
        '{"app_store_id":"abc","pre_order":false,"source_repo_url":null,'
            '"calibration":null}',
        '{"app_store_id":null,"pre_order":true,"source_repo_url":null,'
            '"calibration":null}',
        '{"app_store_id":null,"pre_order":false,'
            '"source_repo_url":"http://github.com/x/y","calibration":null}',
        '{"app_store_id":null,"pre_order":false,"source_repo_url":null,'
            '"calibration":{"finished_on":"2027-02-01","stories":29,'
            '"stories_with_errors":0}}',
        '{"app_store_id":null,"pre_order":false,"source_repo_url":null,'
            '"calibration":{"finished_on":"2027-02-01","stories":30,'
            '"stories_with_errors":31}}',
      ]) {
        expect(
          () => LaunchSettings.parse(text),
          throwsA(isA<EditionFormatException>()),
          reason: text,
        );
      }
    });
  });

  group('every page', () {
    test('names the publisher in microdata, never in a script', () {
      for (final page in _pages) {
        final organization = pageOf(
          sites['repository public']!,
          page,
        ).querySelector('[itemtype="https://schema.org/Organization"]')!;
        String? value(String name) {
          final element = organization.querySelector('[itemprop="$name"]');
          return element?.attributes['href'] ?? element?.text;
        }

        expect(organization.attributes.containsKey('itemscope'), isTrue);
        expect(value('name'), 'Chairside');
        expect(value('url'), 'https://readchairside.com/');
        expect(value('email'), 'mailto:editorial@readchairside.com');
        expect(
          value('sameAs'),
          'https://github.com/radiofreelove/chairside',
          reason: page,
        );
      }
    });

    test('says that it is not medical advice and credits Apple', () {
      for (final page in _pages) {
        final footer = wordsOf(
          pageOf(sites['repository public']!, page).querySelector('footer'),
        );
        expect(footer, contains('not medical advice'), reason: page);
        expect(footer, contains('trademarks of Apple Inc.'), reason: page);
      }
    });

    test('has its own title and description', () {
      final titles = <String>{};
      final descriptions = <String>{};
      for (final path in _pages) {
        final page = pageOf(sites['repository public']!, path);
        titles.add(page.querySelector('title')!.text);
        descriptions.add(
          page
              .querySelector('meta[name="description"]')!
              .attributes['content']!,
        );
      }
      expect(titles, hasLength(_pages.length));
      expect(descriptions, hasLength(_pages.length));
    });

    test('loads the two reading fonts early', () {
      for (final path in _pages) {
        final fonts = pageOf(
          sites['repository public']!,
          path,
        ).querySelectorAll('link[rel="preload"][as="font"]');
        expect(fonts.map((link) => link.attributes['href']), [
          '/fonts/ChairsideDisplay-Variable.woff2',
          '/fonts/ChairsideText-Variable.woff2',
        ]);
        expect(
          fonts.every((link) => link.attributes.containsKey('crossorigin')),
          isTrue,
        );
      }
    });
  });

  group('home', () {
    late Document page;
    setUp(() => page = pageOf(sites['repository public']!, '/index.html'));

    test('promises six stories, which is the limit in the code', () {
      expect(wordsOf(page.querySelector('h1')), startsWith('Six '));
      expect(Edition.maxStories, 6);
    });

    test('says who drafts, who checks, and that no person reads first', () {
      final words = wordsOf(page.querySelector('main'));
      for (final text in [
        'Gemini Helium',
        'Llama 4 Scout',
        'Mistral Small 3.1',
        '${RuleId.values.length} code rules',
        'No person reads each story before it is published',
        'Data Not Collected',
      ]) {
        expect(words, contains(text));
      }
    });

    test('explains the seven checks in order', () {
      final steps = page.querySelectorAll('ol.gates > li');
      expect(steps, hasLength(7));
    });

    test('places Words to know in the main story, not inside Study notes', () {
      final terms = page.querySelectorAll('#an-ending dl.terms dt');
      final meanings = page.querySelectorAll('#an-ending dl.terms dd');
      expect(terms.map(wordsOf), [
        'The finding',
        'Why it matters',
        AppCopy.glossaryHeading,
        'Study notes',
        'The source',
      ]);
      final byTerm = {
        for (var i = 0; i < terms.length; i++)
          wordsOf(terms[i]): wordsOf(meanings[i]),
      };
      expect(byTerm[AppCopy.glossaryHeading], contains('clinical words'));
      expect(byTerm[AppCopy.glossaryHeading], contains('main story'));
      expect(byTerm[AppCopy.glossaryHeading], contains('when needed'));
      expect(byTerm['Study notes'], contains('How it works'));
      expect(byTerm['Study notes'], contains('still unknown'));
      expect(byTerm['Study notes'], contains('publisher'));
      expect(byTerm['Study notes'], contains('publication date'));
      expect(byTerm['Study notes'], contains('NCT, PMID, DOI'));
      expect(byTerm['Study notes'], isNot(contains('clinical words')));
    });

    test('shows pre-launch hero actions before the App Store link is set', () {
      for (final name in ['before launch', 'repository public']) {
        final home = pageOf(sites[name]!, '/index.html');
        final actions = home.querySelector('.hero-actions');
        expect(actions, isNotNull, reason: name);
        final primary = actions!.querySelector('a.main-link');
        expect(primary?.attributes['href'], '#studio-title', reason: name);
        expect(wordsOf(primary), 'Try the sample edition', reason: name);
        final secondary = actions.querySelector('a.secondary-link');
        expect(
          secondary?.attributes['href'],
          '/editorial-standards',
          reason: name,
        );
        expect(
          wordsOf(secondary),
          'Read our editorial standards',
          reason: name,
        );
        expect(
          wordsOf(home.querySelector('.hero-words .note')),
          contains('not in the App Store yet'),
          reason: name,
        );
        expect(
          home.querySelectorAll('a[href^="https://apps.apple.com"]'),
          isEmpty,
          reason: name,
        );
      }
    });

    test(
      'replaces pre-launch hero actions with the App Store link at launch',
      () {
        for (final name in ['App Store live', 'pre-order']) {
          final home = pageOf(sites[name]!, '/index.html');
          expect(home.querySelector('.hero-actions'), isNull, reason: name);
          final primary = home.querySelector('.hero-words a.main-link');
          expect(
            primary?.attributes['href'],
            'https://apps.apple.com/us/app/id1234567890',
            reason: name,
          );
        }
      },
    );
  });

  group('about', () {
    test('says that the publisher is not a clinician and takes no ads', () {
      final words = wordsOf(
        pageOf(
          sites['repository public']!,
          '/about.html',
        ).querySelector('main'),
      );
      expect(words, contains('not a doctor'));
      expect(words, contains('no ads'));
      expect(words, contains('MIT'));
    });
  });

  group('editorial standards', () {
    late Document page;
    late String words;
    setUp(() {
      page = pageOf(sites['repository public']!, '/editorial-standards.html');
      words = wordsOf(page.querySelector('main'));
    });

    test('names every source with its credit and its terms', () {
      final registry = SourceRegistry.parse(
        File(p.join(repositoryRoot().path, 'config', 'sources.json'))
            .readAsStringSync(),
      );
      expect(registry.sources, hasLength(12));
      final links = {
        for (final link in page.querySelectorAll('main a'))
          link.attributes['href'],
      };
      for (final source in registry.sources) {
        expect(words, contains(source.name));
        expect(links, contains(source.termsUrl), reason: source.id);
        if (source.credit case final credit? when !credit.contains('{')) {
          expect(words, contains(credit));
        }
      }
    });

    test('states the same limits that the code enforces', () {
      for (final text in [
        '${RuleId.values.length}',
        '80 out of 100',
        '20 out of 25',
        r'$15 a month',
        r'$0.75 a day',
        r'$20',
        '90 days',
        '30 days',
      ]) {
        expect(words, contains(text));
      }
    });

    test('places Words to know in the first layer, not inside study notes', () {
      final paragraphs = page
          .querySelectorAll('#story p')
          .map(wordsOf)
          .toList();
      expect(paragraphs.length, greaterThanOrEqualTo(2));
      expect(paragraphs[0], contains(AppCopy.glossaryHeading));
      expect(paragraphs[0], contains('clinical words'));
      expect(paragraphs[0], contains('when needed'));
      expect(paragraphs[1], contains('study notes'));
      expect(paragraphs[1], contains('how it works'));
      expect(paragraphs[1], contains('still unknown'));
      expect(paragraphs[1], contains('publisher'));
      expect(paragraphs[1], contains('publication date'));
      expect(paragraphs[1], contains('NCT, PMID, DOI'));
      expect(paragraphs[1], isNot(contains('clinical words')));
      expect(paragraphs[1], isNot(contains(AppCopy.glossaryHeading)));
    });

    test('lists every rule group with counts that sum to the catalog', () {
      final amounts = [
        for (final cell in page.querySelectorAll('#rules tbody td.amount'))
          int.parse(cell.text.trim()),
      ];
      expect(amounts, [
        for (final group in RuleGroup.values)
          RuleId.values.where((rule) => rule.group == group).length,
      ]);
      expect(amounts.sum, RuleId.values.length);
    });

    test(
      'says what the companies behind the models keep, and for how long',
      () {
        expect(words, contains('keeps a log of each request for 55 days'));
        expect(words, contains('Cloudflare does not keep'));
        final links = {
          for (final link in page.querySelectorAll('main a'))
            link.attributes['href'],
        };
        expect(
          links,
          containsAll([
            'https://aistudio.google.com/docs/usage-policies',
            'https://developers.cloudflare.com/workers-ai/platform/data-usage/',
          ]),
        );
      },
    );

    test('says plainly that the 30-story review is not finished', () {
      expect(words, contains('has not been finished'));
      expect(words, isNot(contains('30 of 30')));
    });

    test('shows the result of the 30-story review once there is one', () async {
      final site = await build(
        LaunchSettings(
          sourceRepoUrl: repositoryPublic.sourceRepoUrl,
          calibration: CalibrationRecord(
            finishedOn: CalendarDate.parse('2027-02-01'),
            stories: 30,
            storiesWithErrors: 1,
          ),
        ),
      );
      final words = wordsOf(
        pageOf(site, '/editorial-standards.html').querySelector('main'),
      );
      expect(words, contains('29 of 30'));
      expect(words, contains('1 February 2027'));
      expect(words, isNot(contains('has not been finished')));
      expect(
        PageVerifier(site).problemsOf('/editorial-standards.html'),
        isEmpty,
      );
    });

    test('wraps each table in a keyboard-focusable scroll region', () {
      final tables = page.querySelectorAll('table');
      expect(tables, hasLength(2));
      for (final table in tables) {
        final wrapper = table.parent;
        expect(wrapper?.localName, 'div');
        expect(wrapper?.classes, contains('table-scroll'));
        expect(wrapper?.attributes['role'], 'region');
        expect(wrapper?.attributes['tabindex'], '0');
        final caption = table.querySelector('caption');
        expect(caption, isNotNull);
        expect(caption!.id, isNotEmpty);
        expect(wrapper?.attributes['aria-labelledby'], caption.id);
      }
    });
  });

  group('corrections', () {
    test('says so when there are none', () {
      final page = pageOf(sites['repository public']!, '/corrections.html');
      expect(page.querySelectorAll('.correction'), isEmpty);
      expect(
        wordsOf(page.querySelector('main')),
        contains('No corrections or retractions yet.'),
      );
    });

    test('shows each one with its date, note, and source', () async {
      final site = await build(
        repositoryPublic,
        corrections: CorrectionsLog.fromJson({
          'format': 'chairside.corrections',
          'version': 1,
          'entries': [
            {
              'kind': 'retraction',
              'date': '2027-03-01',
              'story_id': '5b0e6c52-7a1f-4d0e-9c1b-2f6a8d3e4b01',
              'headline': 'A trial <b>found</b> a "result".',
              'note': 'The journal withdrew the paper.',
              'source_url': 'https://doi.org/10.1000/one',
            },
            {
              'kind': 'correction',
              'date': '2027-02-03',
              'story_id': '5b0e6c52-7a1f-4d0e-9c1b-2f6a8d3e4b02',
              'headline': 'Another trial.',
              'note': 'The first version gave the wrong year.',
              'source_url': 'https://doi.org/10.1000/two',
            },
          ],
        }),
      );
      final page = pageOf(site, '/corrections.html');
      final entries = page.querySelectorAll('.correction');
      expect(entries, hasLength(2));
      expect(wordsOf(entries.first), contains('Retraction'));
      expect(wordsOf(entries.first), contains('1 March 2027'));
      expect(wordsOf(entries.first), contains('A trial <b>found</b>'));
      expect(wordsOf(entries.first), contains('The journal withdrew'));
      expect(
        entries.last.querySelector('a')!.attributes['href'],
        'https://doi.org/10.1000/two',
      );
      expect(PageVerifier(site).problemsOf('/corrections.html'), isEmpty);
    });

    test('explains how Visit prep flags and excludes retracted stories', () {
      final words = wordsOf(
        pageOf(
          sites['repository public']!,
          '/corrections.html',
        ).querySelector('main'),
      );
      for (final text in [
        AppCopy.dockVisitPrep,
        'flags any retracted saved story',
        'count until you remove it',
        'leaves retracted stories out when you share or print',
      ]) {
        expect(words, contains(text));
      }
    });
  });

  group('privacy', () {
    test('covers the app, the website, and the drafting pipeline', () {
      final words = wordsOf(
        pageOf(
          sites['repository public']!,
          '/privacy.html',
        ).querySelector('main'),
      );
      for (final text in [
        'Data Not Collected',
        'https://readchairside.com/edition/v1/latest.json',
        'no cookies',
        'IP address',
        'never receives anything about readers',
      ]) {
        expect(words, contains(text));
      }
    });
  });

  group('support', () {
    test('sends emergencies to emergency services first', () {
      final page = pageOf(sites['repository public']!, '/support.html');
      final words = wordsOf(page.querySelector('main'));
      expect(words, contains('911'));
      expect(words, contains('editorial@readchairside.com'));
      expect(page.querySelectorAll('main details').length, greaterThan(4));
    });

    test('renders all FAQ answers open by default', () {
      for (final MapEntry(key: name, value: site) in sites.entries) {
        final details = pageOf(
          site,
          '/support.html',
        ).querySelectorAll('main details');
        expect(details, hasLength(14), reason: name);
        for (final item in details) {
          expect(
            item.attributes.containsKey('open'),
            isTrue,
            reason: '$name: ${item.querySelector('summary')?.text}',
          );
        }
      }
    });

    test('names retry, read-aloud, and deletion safety controls', () {
      final words = wordsOf(
        pageOf(
          sites['repository public']!,
          '/support.html',
        ).querySelector('main'),
      );
      for (final text in [
        'Press ${AppCopy.retry} in the app',
        AppCopy.listenPause,
        AppCopy.listenResume,
        AppCopy.listenOn,
        'pauses on its own',
        AppCopy.visitRemove,
        'private question or came from an earlier edition',
        'confirm',
        AppCopy.visitUndo,
      ]) {
        expect(words, contains(text));
      }
    });
  });

  group('accessibility', () {
    test('names the standard and how to report a barrier', () {
      final words = wordsOf(
        pageOf(
          sites['repository public']!,
          '/accessibility.html',
        ).querySelector('main'),
      );
      for (final text in ['WCAG 2.2', 'VoiceOver', 'Reduce Motion', '3.1']) {
        expect(words, contains(text));
      }
    });
  });
}
