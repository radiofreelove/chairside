import 'dart:io';
import 'dart:math' as math;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:chairside_site/chairside_site.dart';
import 'package:chairside_site/src/pages/app_preview.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// Forbidden characters and words are built at runtime so this file passes
// the repository's own house-style check.
final _dashes = RegExp(
  '[${String.fromCharCode(0x2013)}${String.fromCharCode(0x2014)}]',
);
final _curlyQuotes = RegExp(
  '[${String.fromCharCodes([0x2018, 0x2019, 0x201C, 0x201D])}]',
);
final _bannedWords = RegExp(
  r'\b(cur(e|es|ed)|miracle|miraculous|breakthrough|game[- ]chang\w*|magic bullet|silver bullet|'
  r'war on cancer|fighting|battl\w*|warriors?|revolution\w*)\b',
  caseSensitive: false,
);

late Directory _out;
late BuildResult _build;
final Map<String, dom.Document> _pages = {};

String _read(String relative) =>
    File(p.join(_out.path, relative)).readAsStringSync();

/// The output file a site-relative URL path serves, or null.
String? _resolve(String path) {
  final clean = path.split('#').first.split('?').first;
  if (clean == '/') {
    return 'index.html';
  }
  final relative = clean.substring(1);
  for (final candidate in [relative, '$relative.html']) {
    if (_build.files.contains(candidate)) {
      return candidate;
    }
  }
  return null;
}

double _luminance(String hex) {
  double channel(int start) {
    final c = int.parse(hex.substring(start, start + 2), radix: 16) / 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5);
}

double _contrast(String a, String b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  setUpAll(() async {
    _out = Directory.systemTemp.createTempSync('chairside_site_test');
    _build = await buildSite(
      siteDir: '.',
      edgeDir: '../edge',
      outputDir: _out.path,
    );
    for (final page in sitePages) {
      _pages[page.file] = html.parse(_read(page.file));
    }
  });

  tearDownAll(() => _out.deleteSync(recursive: true));

  group('output', () {
    test('has every page and support file', () {
      expect(
        _build.files,
        containsAll(<String>[
          'index.html',
          'about.html',
          'accessibility.html',
          'corrections.html',
          'privacy.html',
          'editorial-standards.html',
          'support.html',
          '404.html',
          '_headers',
          'favicon.svg',
          'apple-touch-icon.png',
          'social-card.png',
          'robots.txt',
          'sitemap.xml',
          '.well-known/security.txt',
          'fonts/source-serif-4-latin.woff2',
          'fonts/atkinson-hyperlegible-next-latin.woff2',
          'fonts/atkinson-hyperlegible-mono-latin.woff2',
          _build.stylesheet.substring(1),
        ]),
      );
      expect(
        _build.stylesheet,
        matches(RegExp(r'^/assets/styles\.[0-9a-f]{12}\.css$')),
      );
    });

    test('contains no script anywhere', () {
      for (final file in _build.files) {
        if (file.endsWith('.woff2') || file.endsWith('.png')) {
          continue;
        }
        final text = _read(file).toLowerCase();
        expect(text, isNot(contains('<script')), reason: file);
        expect(text, isNot(contains('javascript:')), reason: file);
      }
    });

    test('sitemap lists the public pages and robots points to it', () {
      final sitemap = _read('sitemap.xml');
      for (final page in sitePages) {
        expect(
          sitemap.contains('<loc>${page.canonicalUrl}</loc>'),
          page.inSitemap,
          reason: page.path,
        );
      }
      expect(
        _read('robots.txt'),
        contains('Sitemap: https://readchairside.com/sitemap.xml'),
      );
    });

    test('security.txt has a contact and a future expiry', () {
      final text = _read('.well-known/security.txt');
      expect(text, contains('Contact: mailto:editorial@readchairside.com'));
      final expires = RegExp(
        r'^Expires: (.+)$',
        multiLine: true,
      ).firstMatch(text)!.group(1)!;
      expect(DateTime.parse(expires).isAfter(DateTime.now()), isTrue);
    });
  });

  group('every page', () {
    for (final page in sitePages) {
      group(page.path, () {
        late dom.Document doc;
        setUp(() => doc = _pages[page.file]!);

        test('has the document basics', () {
          expect(doc.documentElement!.attributes['lang'], 'en');
          expect(doc.querySelectorAll('title'), hasLength(1));
          expect(doc.querySelector('title')!.text, page.fullTitle);
          final description = doc
              .querySelector('meta[name=description]')!
              .attributes['content']!;
          expect(description.length, inInclusiveRange(50, 170));
          expect(doc.querySelector('meta[name=viewport]'), isNotNull);
          expect(doc.querySelector('meta[charset]'), isNotNull);
          expect(
            doc.querySelector('base'),
            isNull,
            reason: 'base-uri is none in the CSP',
          );
          if (page.inSitemap) {
            expect(
              doc.querySelector('link[rel=canonical]')!.attributes['href'],
              page.canonicalUrl,
            );
            expect(doc.querySelector('meta[name=robots]'), isNull);
          } else {
            expect(doc.querySelector('link[rel=canonical]'), isNull);
            expect(
              doc.querySelector('meta[name=robots]')!.attributes['content'],
              'noindex',
            );
          }
        });

        test('has a social card and a touch icon', () {
          String meta(String property) => doc
              .querySelector('meta[property="$property"]')!
              .attributes['content']!;
          expect(meta('og:image'), '$siteOrigin$socialCardPath');
          expect(_resolve(socialCardPath), isNotNull);
          expect(meta('og:image:width'), '1200');
          expect(meta('og:image:height'), '630');
          expect(meta('og:image:alt'), socialCardAlt);
          expect(meta('og:title'), page.fullTitle);
          expect(
            doc
                .querySelector('meta[name="twitter:card"]')!
                .attributes['content'],
            'summary_large_image',
          );
          expect(
            doc.querySelector('link[rel=apple-touch-icon]')!.attributes['href'],
            '/apple-touch-icon.png',
          );
        });

        test('names its publisher in microdata', () {
          final org = doc.querySelector(
            'footer [itemscope][itemtype="https://schema.org/Organization"]',
          )!;
          expect(org.querySelector('[itemprop=name]')!.text, 'Chairside');
          expect(
            org.querySelector('link[itemprop=url]')!.attributes['href'],
            '/',
          );
          expect(
            org.querySelector('meta[itemprop=email]')!.attributes['content'],
            editorialEmail,
          );
        });

        test('matches the current launch switches', () {
          final appId = currentLaunch.appStoreId;
          if (appId == null) {
            expect(doc.querySelector('meta[name=apple-itunes-app]'), isNull);
            expect(
              doc.querySelectorAll('a[href^="https://apps.apple.com"]'),
              isEmpty,
            );
          } else {
            expect(
              doc
                  .querySelector('meta[name=apple-itunes-app]')
                  ?.attributes['content'],
              'app-id=$appId',
            );
          }
          final repository = currentLaunch.sourceRepositoryUrl;
          if (repository == null) {
            expect(
              doc.querySelectorAll('a[href^="https://github.com"]'),
              isEmpty,
            );
          } else {
            expect(
              doc.querySelector('footer a[href="$repository"]'),
              isNotNull,
            );
            if (page.file == 'about.html') {
              expect(
                doc.querySelector('main a[href="$repository"]'),
                isNotNull,
              );
            }
          }
        });

        test('has landmarks, a skip link and one h1', () {
          expect(doc.querySelectorAll('h1'), hasLength(1));
          expect(doc.querySelectorAll('main#main'), hasLength(1));
          expect(doc.querySelector('header'), isNotNull);
          expect(doc.querySelector('footer'), isNotNull);
          expect(doc.querySelector('nav[aria-label=Main]'), isNotNull);
          final first = doc.querySelector('body')!.children.first;
          expect(first.localName, 'a');
          expect(first.attributes['href'], '#main');
        });

        test('never skips a heading level', () {
          var previous = 0;
          for (final heading in doc.querySelectorAll(
            'h1, h2, h3, h4, h5, h6',
          )) {
            final level = int.parse(heading.localName!.substring(1));
            expect(
              level,
              lessThanOrEqualTo(previous + 1),
              reason: heading.text,
            );
            previous = level;
          }
        });

        test('uses no inline styles, inline handlers or style elements', () {
          expect(doc.querySelectorAll('style'), isEmpty);
          for (final element in doc.querySelectorAll('*')) {
            for (final name in element.attributes.keys.map(
              (k) => k.toString(),
            )) {
              expect(name, isNot('style'), reason: element.outerHtml);
              expect(name.startsWith('on'), isFalse, reason: element.outerHtml);
            }
          }
        });

        test('links and resources resolve', () {
          final allowedLaunchLinks = <String>{
            ?currentLaunch.sourceRepositoryUrl,
            ?currentLaunch.appStoreUrl,
          };
          for (final element in doc.querySelectorAll('[href], [src]')) {
            final target =
                element.attributes['href'] ?? element.attributes['src']!;
            if (target.startsWith('#')) {
              expect(
                doc.getElementById(target.substring(1)),
                isNotNull,
                reason: target,
              );
            } else if (target.startsWith('/')) {
              expect(_resolve(target), isNotNull, reason: target);
            } else if (target.startsWith('mailto:')) {
              expect(target, editorialMailto);
            } else if (element.localName == 'link' &&
                element.attributes['rel'] == 'canonical') {
              expect(target, startsWith(siteOrigin));
            } else {
              // The only other references allowed are links (never resources)
              // to a study's DOI in the sample stories, or the current launch
              // targets.
              expect(
                element.localName,
                'a',
                reason: 'External resource: $target',
              );
              if (!allowedLaunchLinks.contains(target)) {
                expect(
                  target,
                  matches(RegExp(r'^https://doi\.org/10\.\d{4,9}/\S+$')),
                  reason: target,
                );
              }
            }
          }
        });

        test('names every form control', () {
          for (final control in doc.querySelectorAll('input, textarea')) {
            final id = control.id;
            expect(id, isNotEmpty);
            final labels = doc.querySelectorAll('label[for="$id"]');
            final ariaLabel = control.attributes['aria-label'] ?? '';
            expect(
              labels.length,
              lessThanOrEqualTo(1),
              reason: '$id has more than one label',
            );
            expect(
              labels.length == 1 || ariaLabel.isNotEmpty,
              isTrue,
              reason: '$id has no name',
            );
            if (control.localName == 'input') {
              var parent = control.parent;
              while (parent != null && parent.localName != 'fieldset') {
                parent = parent.parent;
              }
              expect(parent, isNotNull, reason: '$id is not in a fieldset');
              expect(
                parent!.querySelector('legend'),
                isNotNull,
                reason: '$id fieldset has no legend',
              );
            }
          }
          final ids = doc.querySelectorAll('[id]').map((e) => e.id).toList();
          expect(ids.toSet().length, ids.length, reason: 'duplicate ids');
        });

        test('follows the house style in visible text', () {
          final text = doc.body!.text;
          expect(text, isNot(contains('!')));
          expect(_dashes.hasMatch(text), isFalse);
          expect(_curlyQuotes.hasMatch(text), isFalse);
          if (page.path != '/editorial-standards') {
            final match = _bannedWords.firstMatch(text);
            expect(match, isNull, reason: match?.group(0));
          }
        });
      });
    }
  });

  group('marketing basics', () {
    test('the home page title says what Chairside is', () {
      final title = _pages['index.html']!.querySelector('title')!.text;
      expect(title, contains('cancer research news'));
      expect(title.length, lessThanOrEqualTo(60));
    });

    test('the footer links every footer page', () {
      final footer = _pages['index.html']!.querySelector('footer nav')!;
      final targets = [
        for (final a in footer.querySelectorAll('a')) a.attributes['href'],
      ];
      for (final page in sitePages.where((page) => page.inFooter)) {
        expect(targets, contains(page.path));
      }
      expect(
        targets,
        containsAll(['/about', '/corrections', '/accessibility']),
      );
    });

    test('the footer credits the Apple trademarks the site names', () {
      final legal = _pages['index.html']!.querySelector('footer .legal')!.text;
      for (final mark in ['iPhone', 'iPad', 'App Store']) {
        expect(legal, contains(mark));
      }
      expect(legal, contains('trademarks of Apple Inc.'));
    });

    test(
      'the images have the sizes their tags promise, with no transparency',
      () {
        for (final (file, width, height) in [
          ('social-card.png', 1200, 630),
          ('apple-touch-icon.png', 180, 180),
        ]) {
          final bytes = File(p.join(_out.path, file)).readAsBytesSync();
          int u32(int at) =>
              (bytes[at] << 24) |
              (bytes[at + 1] << 16) |
              (bytes[at + 2] << 8) |
              bytes[at + 3];
          expect(u32(16), width, reason: file);
          expect(u32(20), height, reason: file);
          expect(bytes[25], 2, reason: '$file should be opaque RGB');
          expect(bytes.length, lessThan(1024 * 1024), reason: file);
        }
      },
    );

    test('the corrections log follows the house style, newest first', () {
      final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
      for (final entry in corrections) {
        expect(entry.date, matches(date));
        expect(entry.editionDate, matches(date));
        expect(
          entry.date.compareTo(entry.editionDate),
          greaterThanOrEqualTo(0),
        );
        expect(checkLanguage('headline', entry.headline), isEmpty);
        expect(checkLanguage('correction_note', entry.note), isEmpty);
        expect(entry.note.split(RegExp(r'\s+')).length, lessThanOrEqualTo(80));
      }
      for (var i = 1; i < corrections.length; i++) {
        expect(
          corrections[i - 1].date.compareTo(corrections[i].date),
          greaterThanOrEqualTo(0),
        );
      }
      final log = _pages['corrections.html']!.body!.text;
      if (corrections.isEmpty) {
        expect(
          log,
          contains('No corrections or retractions have been published yet.'),
        );
      } else {
        for (final entry in corrections) {
          expect(log, contains(entry.headline));
        }
      }
    });
  });

  group('before launch', () {
    late Directory out;
    final pages = <String, dom.Document>{};

    setUpAll(() async {
      out = Directory.systemTemp.createTempSync('chairside_site_prelaunch');
      await buildSite(
        siteDir: '.',
        edgeDir: '../edge',
        outputDir: out.path,
        launch: const Launch(),
      );
      for (final page in sitePages) {
        pages[page.file] = html.parse(
          File(p.join(out.path, page.file)).readAsStringSync(),
        );
      }
    });

    tearDownAll(() => out.deleteSync(recursive: true));

    test('shows no App Store banner or source link when switches are off', () {
      for (final MapEntry(key: file, value: doc) in pages.entries) {
        expect(
          doc.querySelector('meta[name=apple-itunes-app]'),
          isNull,
          reason: file,
        );
        expect(
          doc.querySelectorAll('a[href^="https://apps.apple.com"]'),
          isEmpty,
          reason: file,
        );
        expect(
          doc.querySelectorAll('a[href^="https://github.com"]'),
          isEmpty,
          reason: file,
        );
      }
    });
  });

  group('after launch', () {
    const launched = Launch(
      appStoreId: '1234567890',
      sourceRepositoryUrl: 'https://github.com/radiofreelove/chairside',
    );
    late Directory out;
    final pages = <String, dom.Document>{};

    setUpAll(() async {
      out = Directory.systemTemp.createTempSync('chairside_site_launch');
      await buildSite(
        siteDir: '.',
        edgeDir: '../edge',
        outputDir: out.path,
        launch: launched,
      );
      for (final page in sitePages) {
        pages[page.file] = html.parse(
          File(p.join(out.path, page.file)).readAsStringSync(),
        );
      }
    });

    tearDownAll(() => out.deleteSync(recursive: true));

    test('every page carries the Smart App Banner', () {
      for (final MapEntry(key: file, value: doc) in pages.entries) {
        expect(
          doc
              .querySelector('meta[name=apple-itunes-app]')
              ?.attributes['content'],
          'app-id=1234567890',
          reason: file,
        );
      }
    });

    test('the home and support pages link to the listing', () {
      for (final file in ['index.html', 'support.html']) {
        final links = pages[file]!.querySelectorAll(
          'a[href="https://apps.apple.com/us/app/id1234567890"]',
        );
        expect(links, isNotEmpty, reason: file);
        expect(links.first.text, 'Download on the App Store');
      }
    });

    test('a pre-order says so', () {
      const preOrder = Launch(appStoreId: '1234567890', preOrder: true);
      expect(preOrder.appStoreCallToAction, 'Pre-order on the App Store');
    });

    test('the about page and the footer link to the source', () {
      final about = pages['about.html']!;
      expect(
        about.querySelector(
          'main a[href="https://github.com/radiofreelove/chairside"]',
        ),
        isNotNull,
      );
      expect(about.querySelector('main')!.text, contains('MIT License'));
      expect(
        pages['index.html']!.querySelector(
          'footer a[href="https://github.com/radiofreelove/chairside"]',
        ),
        isNotNull,
      );
    });

    test('still follows the house style', () {
      for (final MapEntry(key: file, value: doc) in pages.entries) {
        final text = doc.body!.text;
        expect(text, isNot(contains('!')), reason: file);
        expect(_dashes.hasMatch(text), isFalse, reason: file);
        expect(_curlyQuotes.hasMatch(text), isFalse, reason: file);
      }
    });
  });

  group('headers', () {
    late String headers;
    late List<String> globalRule;

    setUpAll(() {
      headers = _read('_headers');
      final lines = headers.split('\n');
      final start = lines.indexOf('/*');
      globalRule = lines
          .skip(start + 1)
          .takeWhile((line) => line.startsWith('  '))
          .map((l) => l.trim())
          .toList();
    });

    String header(String name) => globalRule.singleWhere(
      (line) => line.toLowerCase().startsWith('${name.toLowerCase()}:'),
    );

    test('send exactly one content security policy, with no scripts', () {
      final policies = RegExp(
        r'^\s+Content-Security-Policy:',
        multiLine: true,
        caseSensitive: false,
      );
      expect(policies.allMatches(headers), hasLength(1));
      final csp = header('Content-Security-Policy');
      for (final directive in [
        "default-src 'none'",
        "script-src 'none'",
        "style-src 'self'",
        "font-src 'self'",
        "img-src 'self'",
        "base-uri 'none'",
        "form-action 'none'",
        "frame-ancestors 'none'",
        "object-src 'none'",
      ]) {
        expect(csp, contains(directive));
      }
    });

    test('send the other security headers', () {
      expect(header('Strict-Transport-Security'), contains('max-age=31536000'));
      expect(header('Strict-Transport-Security'), isNot(contains('preload')));
      expect(header('X-Content-Type-Options'), endsWith('nosniff'));
      expect(header('X-Frame-Options'), endsWith('DENY'));
      expect(header('Referrer-Policy'), endsWith('no-referrer'));
      expect(header('Permissions-Policy'), contains('camera=()'));
      expect(header('Cross-Origin-Opener-Policy'), endsWith('same-origin'));
    });

    test('keep noindex to the preview hostname', () {
      expect(
        globalRule.where(
          (line) => line.toLowerCase().startsWith('x-robots-tag'),
        ),
        isEmpty,
      );
      expect(
        headers,
        contains(
          'https://preview.readchairside.com/*\n  X-Robots-Tag: noindex',
        ),
      );
    });
  });

  group('stylesheet', () {
    late String css;
    setUpAll(() => css = _read(_build.stylesheet.substring(1)));

    test('loads nothing from other origins', () {
      expect(css, isNot(contains('@import')));
      expect(RegExp(r'url\(\s*"?https?:').hasMatch(css), isFalse);
      for (final match in RegExp(r'url\("(/[^"]+)"\)').allMatches(css)) {
        expect(_resolve(match.group(1)!), isNotNull, reason: match.group(1));
      }
    });

    test('has no pure white and no hospital blue', () {
      for (final match in RegExp(
        r'#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b',
      ).allMatches(css)) {
        var hex = match.group(1)!.toLowerCase();
        if (hex.length == 3) {
          hex = hex.split('').map((c) => '$c$c').join();
        }
        expect(hex, isNot('ffffff'));
        final r = int.parse(hex.substring(0, 2), radix: 16) / 255;
        final g = int.parse(hex.substring(2, 4), radix: 16) / 255;
        final b = int.parse(hex.substring(4, 6), radix: 16) / 255;
        expect(b, lessThanOrEqualTo(math.max(r, g) + 0.08), reason: '#$hex');
      }
      expect(
        RegExp(r'(?<![-\w])white(?![-\w])').hasMatch(css),
        isFalse,
        reason: 'the white color keyword',
      );
    });
  });

  group('app preview sample stories', () {
    test(
      'the filter lists All Cancer Advances, the 13 cancer tags and Saved',
      () {
        expect(previewFilters.map((f) => f.$2), [
          for (final filter in FeedFilter.choices) filter.label,
        ]);
      },
    );

    test('the preview shows the app copy word for word', () {
      final preview = _pages['index.html']!.querySelector('.device');
      expect(preview, isNotNull);
      final text = preview!.text.replaceAll(RegExp(r'\s+'), ' ');
      // Network states never appear in a preview with sample stories.
      const notShown = {
        'offlineWithCache',
        'offlineNoCache',
        'editionCheckFailed',
        'editionStale',
        'storyRetractedNotice',
        'tryAgain',
      };
      for (final MapEntry(key: name, value: copy) in AppCopy.all.entries) {
        if (notShown.contains(name)) continue;
        expect(text, contains(copy), reason: name);
      }
    });

    test('the home page shows key facts, ergonomics metrics and a visit list preview', () {
      final home = _pages['index.html']!;
      expect(home.querySelectorAll('.hero-facts dt'), hasLength(3));
      final metrics = [
        for (final el in home.querySelectorAll('.feature-card .metric'))
          el.text,
      ];
      expect(metrics, hasLength(4));
      expect(metrics, contains('Read aloud'));
      expect(
        home.querySelector('.label-card .eyebrow')?.text,
        'Planned App Store privacy label',
      );
      final samplePre = home.querySelector('.visit-sample pre')?.text ?? '';
      expect(samplePre, contains(sampleStories.first.headline));
      expect(samplePre, contains(sampleStories.first.sourceUrl));
    });

    test('card actions place Save for my oncologist first and end card links Visit prep', () {
      final preview = _pages['index.html']!.querySelector('.device')!;
      for (final card in preview.querySelectorAll('.card-a, .card-b')) {
        final pills = card.querySelectorAll('.app-actions .app-pill');
        expect(pills, hasLength(3));
        expect(pills.first.classes, contains('pill-save'));
      }
      final endVisit = preview.querySelector('.card-end label.end-visit');
      expect(endVisit, isNotNull);
      expect(endVisit!.attributes['for'], 'sheet-visit-end');
      expect(endVisit.text, AppCopy.visitSheetTitle);
    });

    for (final story in sampleStories) {
      test('story ${story.key} passes the editorial limits and language', () {
        final fields = {
          DraftField.badge: story.badge,
          DraftField.headline: story.headline,
          DraftField.whyItMatters: story.whyItMatters,
          DraftField.layerTwoBody: story.studyNotes,
          DraftField.studyContext: story.studyContext,
        };
        for (final MapEntry(key: field, value: text) in fields.entries) {
          expect(
            [
              ...checkFieldLimits(field, text),
              ...checkLanguage(field.wire, text),
            ],
            isEmpty,
            reason: field.wire,
          );
        }
        expect(checkOmnibusHeadline(story.headline), isEmpty);
        expect(story.sourceUrl, startsWith('https://doi.org/10.'));
        expect(previewFilters.map((f) => f.$1), contains(story.filterId));
      });
    }
  });

  group('website palette contrast', () {
    const canvas = '#FAF7F2';
    const panel = '#F2ECE2';
    const forest = '#172B21';
    final pairs = <(String, String, String, double)>[
      ('ink on canvas', '#1A211C', canvas, 7),
      ('muted text on canvas', '#465048', canvas, 7),
      ('pine links on canvas', '#1F4E37', canvas, 7),
      ('fig on canvas', '#6E3E53', canvas, 7),
      ('terracotta display type on canvas', '#C45D38', canvas, 3),
      ('ink on panel', '#1A211C', panel, 7),
      ('muted text on panel', '#465048', panel, 4.5),
      ('pine on panel', '#1F4E37', panel, 7),
      ('cream on forest', '#F3EBDD', forest, 7),
      ('marigold on forest', '#D48B32', forest, 4.5),
      ('canvas on pine buttons', canvas, '#1F4E37', 4.5),
      ('focus ring pine on canvas', '#1F4E37', canvas, 3),
      ('choice outline on canvas', '#465048', canvas, 3),
    ];
    for (final (name, fg, bg, minimum) in pairs) {
      test(name, () {
        expect(_contrast(fg, bg), greaterThanOrEqualTo(minimum));
      });
    }
  });
}
