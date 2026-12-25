import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/src/docs/repository_files.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../support/repository.dart';
import '../support/run_engine.dart';

/// Runs the check called [name] on a repository that holds [files], and
/// returns the problems that it prints.
Future<List<String>> problems(String name, Map<String, String> files) async {
  final result = await runInProcess([
    'check',
    name,
  ], root: newRepository(files));
  final lines = const LineSplitter().convert(result.err);
  expect(result.exitCode, lines.isEmpty ? 0 : 1, reason: result.err);
  return [for (final line in lines) line.trim()];
}

/// The text of a file in this repository.
String ours(String path) =>
    File('${repositoryRoot()}/$path').readAsStringSync();

/// The files that `config_and_doc_parity` compares.
const _checkedForParity = [
  'config/app_store_listing.json',
  'config/ai_models.json',
  'config/sources.json',
  'config/design_tokens.json',
  'docs/design-system.md',
  'docs/editorial-rules.md',
  'docs/ai-use.md',
  'docs/spending-caps.md',
  'docs/autonomous-pipeline.md',
];

void main() {
  test('all ten checks pass on this repository', () async {
    final result = await runInProcess([
      'check',
    ], root: Directory(repositoryRoot()));
    expect(result.err, isEmpty);
    expect(result.exitCode, 0);
    for (final name in [
      'docs_index_coverage',
      'wiki_structure_and_sidebar',
      'markdown_link_and_anchor_integrity',
      'wiki_examples_live_test',
      'house_style_docs',
      'design_token_and_swift_codegen_parity',
      'config_and_doc_parity',
      'zero_banned_vendors_and_secrets',
      'workflow_sha_pinning_and_permissions',
      'fonts_and_notices_integrity',
    ]) {
      expect(result.out, contains('passed  $name\n'));
    }
    expect(result.out, endsWith('All 10 checks passed.\n'));
  });

  test('one check alone needs no total', () async {
    final result = await runInProcess([
      'check',
      'fonts_and_notices_integrity',
    ], root: Directory(repositoryRoot()));
    expect(result.out, 'passed  fonts_and_notices_integrity\n');
  });

  test('a check that does not exist is a wrong command line', () async {
    final result = await runInProcess([
      'check',
      'spelling',
    ], root: newRepository({}));
    expect(result.exitCode, 64);
    expect(result.err, contains('house_style_docs'));
  });

  test('a missing or broken file is named, and the rest still runs', () async {
    final result = await runInProcess([
      'check',
      'fonts_and_notices_integrity',
      'house_style_docs',
    ], root: newRepository({'README.md': 'Calm.\n'}));
    expect(result.exitCode, 1);
    expect(result.err, 'assets/fonts/fonts.json is missing.\n');
    expect(result.out, contains('passed  house_style_docs\n'));

    expect(
      await problems('config_and_doc_parity', {
        for (final path in _checkedForParity) path: ours(path),
        'config/app_store_listing.json': '{"name": "Chairside"}',
      }),
      [
        allOf(
          startsWith('config/app_store_listing.json: '),
          endsWith(': missing'),
        ),
      ],
    );
    expect(
      await problems('fonts_and_notices_integrity', {
        'assets/fonts/fonts.json': 'fonts',
      }),
      ['assets/fonts/fonts.json is not JSON.'],
    );
  });

  test('files that git ignores are not part of the repository', () async {
    expect(
      await problems('house_style_docs', {
        '.gitignore': 'build/\n',
        'build/notes.md': 'Wow!\n',
        'README.md': 'Calm.\n',
      }),
      isEmpty,
    );
  });

  group('docs_index_coverage', () {
    Future<List<String>> check(Map<String, String> files) =>
        problems('docs_index_coverage', files);

    test('every page in docs/ stands in the index', () async {
      expect(
        await check({
          'docs/README.md': '[One](one.md) and [two](setup/two.md#part).',
          'docs/one.md': '',
          'docs/setup/two.md': '## Part\n',
          'docs/decisions/0000-template.md': '',
        }),
        isEmpty,
      );
    });

    test('an orphan is named', () async {
      expect(
        await check({
          'docs/README.md': 'See `[one](one.md)`.',
          'docs/one.md': '[Two](decisions/0001-two.md)',
          'docs/decisions/0001-two.md': '',
        }),
        [
          'docs/README.md does not link to docs/decisions/0001-two.md.',
          'docs/README.md does not link to docs/one.md.',
        ],
      );
    });

    test('there has to be an index', () async {
      expect(await check({'docs/one.md': ''}), ['docs/README.md is missing.']);
    });
  });

  group('wiki_structure_and_sidebar', () {
    Future<List<String>> check(Map<String, String> files) =>
        problems('wiki_structure_and_sidebar', files);

    test('a flat wiki with a full sidebar passes', () async {
      expect(
        await check({
          'wiki/Home.md': '',
          'wiki/How-a-story-is-made.md': '',
          'wiki/FAQ.md': '',
          'wiki/_Sidebar.md':
              '[Home](Home.md) [Story](How-a-story-is-made.md) [FAQ](FAQ.md)',
          'wiki/_Footer.md': '',
        }),
        isEmpty,
      );
    });

    test('missing pages, folders, names, and links are reported', () async {
      expect(
        await check({
          'wiki/How_it_works.md': '',
          'wiki/more/Deep.md': '',
          'wiki/chair.png': '',
          'wiki/Glossary.md': '',
          'wiki/_Sidebar.md': 'See [it](How_it_works.md).',
        }),
        [
          'wiki/Home.md is missing.',
          'wiki/_Footer.md is missing.',
          'wiki/How_it_works.md: Name a page with letters, digits, and '
              'hyphens, and start with a capital letter.',
          'wiki/chair.png: The wiki holds pages only. Put pictures in '
              'docs/assets/.',
          'wiki/more/Deep.md: The wiki has no folders.',
          'wiki/_Sidebar.md does not link to wiki/Glossary.md.',
        ],
      );
    });
  });

  group('markdown_link_and_anchor_integrity', () {
    Future<List<String>> check(Map<String, String> files) =>
        problems('markdown_link_and_anchor_integrity', files);

    test('files, folders, headings, and line numbers are found', () async {
      expect(
        await check({
          'README.md': '''
# Top
[Doc](docs/a.md#part-one) [folder](docs) [folder](docs/) [here](#top)
[line](config/x.json#L2) [lines](config/x.json#L1-L2) [web](https://a.example)
[mail](mailto:a@example.com) [space](docs/two%20words.md)
''',
          'docs/a.md': '## Part one\n[up](../README.md#top)',
          'docs/two words.md': '',
          'config/x.json': '{\n}\n',
          '.agents/skills/x/SKILL.md': '[up](../../../README.md)',
          'wiki/Home.md': '[docs](../docs/a.md)',
        }),
        isEmpty,
      );
    });

    test('each broken link is named with its place', () async {
      expect(
        await check({
          'README.md': '''
# Top
[Gone](docs/gone.md)
[No heading](docs/a.md#part-two) [none here](#bottom)
[No line](config/x.json#L9) [no anchor](config/x.json#part)
[Outside](../elsewhere.md) [root](/docs/a.md) [plain](http://a.example)
[long way](https://github.com/radiofreelove/chairside/blob/main/docs/a.md)
<a href="docs/a.md">raw</a>
[later]: docs/a.md
''',
          'docs/a.md': '## Part one\n',
          'config/x.json': '{\n}\n',
          'wiki/Home.md': '[Gone](Gone.md)',
        }),
        [
          'README.md:2: There is no docs/gone.md.',
          'README.md:3: docs/a.md has no heading #part-two.',
          'README.md:3: README.md has no heading #bottom.',
          'README.md:4: config/x.json has no line 9.',
          'README.md:4: config/x.json has no #part. Link to a line, '
              'such as #L5.',
          'README.md:5: ../elsewhere.md is outside the repository.',
          'README.md:5: Write /docs/a.md as a path from this page.',
          'README.md:5: http://a.example is not encrypted. Use https.',
          'README.md:6: Link to docs/a.md by its path, so that this check can '
              'follow it.',
          'README.md:7: Write links and pictures in Markdown, so that this '
              'check can follow them.',
          'README.md:8: Write the address where the link is, so that this '
              'check can follow it.',
          'wiki/Home.md:1: There is no wiki/Gone.md.',
        ],
      );
    });
  });

  group('wiki_examples_live_test', () {
    Future<List<String>> check(String page) =>
        problems('wiki_examples_live_test', {'wiki/Rules-explained.md': page});

    const source = '''
```source
In this randomized trial, 612 adults took zelvorafine or a placebo.
Disease-free survival at 3 years was 81% with zelvorafine and 74% with placebo.
```
''';

    test('examples that behave as the page says pass', () async {
      expect(
        await check('''
# Rules explained

$source

```allowed
After 3 years, 81% of people who took zelvorafine were alive and free of cancer, compared with 74% of people who took a placebo.
```

```refused hypeBreakthrough
Zelvorafine is a breakthrough.
```
'''),
        isEmpty,
      );
    });

    test('an example that behaves otherwise is named', () async {
      final found = await check('''
$source
```allowed
Zelvorafine is a breakthrough.
```
```refused hypeBreakthrough
After 3 years, 81% of people who took zelvorafine were alive and free of cancer, compared with 74% of people who took a placebo.
```
```refused noSuchRule
Zelvorafine is a breakthrough.
```
''');
      expect(found, hasLength(3));
      expect(
        found[0],
        startsWith(
          'wiki/Rules-explained.md:6: The rules refuse this sentence: '
          'hypeBreakthrough',
        ),
      );
      expect(
        found[1],
        'wiki/Rules-explained.md:9: The rule hypeBreakthrough does not refuse '
        'this sentence.',
      );
      expect(
        found[2],
        'wiki/Rules-explained.md:12: There is no rule noSuchRule.',
      );
    });

    test('a page without examples of both kinds proves nothing', () async {
      expect(await check('# Rules\n$source'), [
        'wiki/Rules-explained.md shows no sentence that the rules allow.',
        'wiki/Rules-explained.md shows no sentence that the rules refuse.',
      ]);
    });

    test('an example needs a source before it', () async {
      expect(
        await check('```allowed\nPeople felt better.\n```\n'),
        contains(
          'wiki/Rules-explained.md:1: No source stands above this sentence.',
        ),
      );
    });
  });

  group('house_style_docs', () {
    Future<List<String>> check(Map<String, String> files) =>
        problems('house_style_docs', files);

    test('plain sentences pass, and code may hold anything', () async {
      expect(
        await check({
          'README.md':
              '''
![A chair](chair.png) Calm words, "straight" quotes, and a - hyphen.
`a != b` and `!`
```dart
if (!isCalm) print('Wow!'); // Leftover: ${'TO'
                  'DO'} \u2014
```
''',
          'lib/a.dart': "/// Calm words.\nfinal a = 'Wow!'; // Calm.\n",
          'ios/A.swift': '/// Calm words.\nlet a = !b\n',
        }),
        isEmpty,
      );
    });

    test('dashes, curly quotes, shouting, emoji, and leftovers fail', () async {
      expect(
        await check({
          'docs/a.md':
              'One \u2013 two\n\u201cthree\u201d\n\nFour!\n\u{1F600}\nTBD\n'
              'a todo list is fine\n',
          'lib/a.dart': '/// Wow!\nint a = 1; // Later \u2014 maybe.\n',
          'ios/A.swift': '// FIXME: later\n',
        }),
        [
          'docs/a.md:1: long dash',
          'docs/a.md:2: curly quote',
          'docs/a.md:4: exclamation mark',
          'docs/a.md:5: emoji',
          'docs/a.md:6: TBD',
          'ios/A.swift:1: FIXME',
          'lib/a.dart:1: exclamation mark',
          'lib/a.dart:2: long dash',
        ],
      );
    });

    test(
      'line numbers stay exact across empty and non-comment lines',
      () async {
        expect(
          await check({
            'docs/b.md':
                '\n\nCalm line.\n\nFifth line!\n\n\nEighth \u2014 dash\n',
            'lib/b.dart':
                'import "dart:io";\n'
                '\n'
                'void main() {\n'
                '  final x = 1;\n'
                '  /'
                '/ Fifth line!\n'
                '}\n'
                '\n'
                '// Eighth \u2014 dash\n',
            'ios/B.swift': '\nlet x = 1\n\n// Fourth!\n',
          }),
          [
            'docs/b.md:5: exclamation mark',
            'docs/b.md:8: long dash',
            'ios/B.swift:4: exclamation mark',
            'lib/b.dart:5: exclamation mark',
            'lib/b.dart:8: long dash',
          ],
        );
      },
    );

    test(
      'ignores URLs without preceding whitespace while checking comments',
      () async {
        expect(
          await check({
            'lib/urls.dart':
                "const a = 'https://example.com/path!done';\n"
                "const b = 'http://example.com/a\u2014b';\n"
                "const c = 'https://example.com'; /"
                '/ Shout!\n'
                'final d = 1;\n',
            'ios/Urls.swift':
                'let a = "https://example.com/path!done"\n'
                'let b = "https://example.com" /'
                '/ Dash \u2014 here\n',
          }),
          ['ios/Urls.swift:2: long dash', 'lib/urls.dart:3: exclamation mark'],
        );
      },
    );
  });

  group('design_token_and_swift_codegen_parity', () {
    test('a changed generated file is named', () async {
      final root = copyOfRepository([
        'config/design_tokens.json',
        'config/edition_keys.json',
        'assets/fonts',
      ]);
      addTearDown(() => root.deleteSync(recursive: true));
      Process.runSync('git', ['init', '--quiet'], workingDirectory: root.path);
      await runInProcess(['codegen'], root: root);
      const arguments = ['check', 'design_token_and_swift_codegen_parity'];
      expect((await runInProcess(arguments, root: root)).exitCode, 0);

      final contract = File(
        '${root.path}/ios/Chairside/Generated/ChairsideContract.swift',
      );
      contract.writeAsStringSync(
        contract.readAsStringSync().replaceFirst('Chairside', 'Chair side'),
      );
      final result = await runInProcess(arguments, root: root);
      expect(result.exitCode, 1);
      expect(result.err, contains('ChairsideContract.swift differs at line'));
    });
  });

  group('config_and_doc_parity', () {
    /// The problems after one change to one of our own files.
    Future<List<String>> after(String path, String from, String to) {
      final text = ours(path);
      expect(from.allMatches(text), isNotEmpty, reason: '$path has no "$from"');
      return problems('config_and_doc_parity', {
        for (final path in _checkedForParity) path: ours(path),
        path: text.replaceFirst(from, to),
      });
    }

    test('words of the app stand in the design document', () async {
      expect(
        await after(
          'docs/design-system.md',
          '| `saveOff` | ${AppCopy.saveOff} |',
          '| `saveOff` | Keep |',
        ),
        [
          'docs/design-system.md should hold this row: '
              '| `saveOff` | ${AppCopy.saveOff} |',
        ],
      );
    });

    test('colors stand in the design document', () async {
      expect(
        await after(
          'docs/design-system.md',
          '| `canvas` | `#DCD6DA` |',
          '| `canvas` | `#ECE8EA` |',
        ),
        [
          'docs/design-system.md should hold this row: | `canvas` | `#DCD6DA` '
              '| `#201B21` | `#F0ECEE` | `#110D12` |',
        ],
      );
      expect(
        await after('config/design_tokens.json', '"#F6E9D2"', '"#F6E9D4"'),
        [
          'docs/design-system.md should hold this row: | `light_on_page` '
              '| `#F6E9D4` | `#3B3233` | `#FDF4E2` | `#2B2324` |',
        ],
      );
    });

    test('words that the app no longer has are reported', () async {
      expect(
        await after(
          'docs/design-system.md',
          '| `saveOff` |',
          '| `oldButton` | Old words |\n| `saveOff` |',
        ),
        ['docs/design-system.md lists oldButton, which the app does not have.'],
      );
    });

    test("the listing stays inside Apple's limits", () async {
      const listing = 'config/app_store_listing.json';
      expect(await after(listing, 'Chairside: Cancer News', 'C' * 31), [
        '$listing: name has 31 characters. Apple allows 30.',
      ]);
      expect(await after(listing, 'oncology,', '${'o' * 100},'), [
        startsWith('$listing: keywords has '),
      ]);
      expect(await after(listing, 'Daily research', 'Daily breakthrough'), [
        startsWith('$listing: subtitle has '),
        startsWith('$listing: subtitle: '),
      ]);
      expect(
        await after(listing, 'Data Not Collected', 'Data Not Linked to You'),
        ['$listing: app_privacy_label has to be Data Not Collected.'],
      );
    });

    test('spending limits can go down but not up', () async {
      const models = 'config/ai_models.json';
      expect(
        await after(
          models,
          '"monthly_hard_stop_micro_usd": 15000000',
          '"monthly_hard_stop_micro_usd": 15000001',
        ),
        contains(
          '$models: The monthly stop is 15000001 micro-dollars. '
          'The most that is allowed is 15000000.',
        ),
      );
      expect(await after(models, '"store": false', '"store": ${!false}'), [
        '$models: roles.triage.store: storage must stay off',
      ]);
    });

    test(
      'rules, sources, models, and limits stand in their documents',
      () async {
        expect(
          await after('docs/editorial-rules.md', '`numberNotInSource`', ''),
          contains('docs/editorial-rules.md does not name numberNotInSource.'),
        );
        expect(
          await after(
            'docs/autonomous-pipeline.md',
            '`nci_cancer_currents`',
            '',
          ),
          contains(
            'docs/autonomous-pipeline.md does not name nci_cancer_currents.',
          ),
        );
        const auditor = '@cf/mistralai/mistral-small-3.1-24b-instruct';
        expect(await after('docs/ai-use.md', '`$auditor`', 'an auditor'), [
          'docs/ai-use.md does not name $auditor.',
        ]);
        expect(
          await after('docs/spending-caps.md', '15,000,000', '16,000,000'),
          ['docs/spending-caps.md does not name 15,000,000.'],
        );
      },
    );
  });

  group('zero_banned_vendors_and_secrets', () {
    Future<List<String>> check(Map<String, String> files) =>
        problems('zero_banned_vendors_and_secrets', files);

    /// Joins the parts of something that must not stand in this file whole.
    String joined(List<String> parts) => parts.join();

    test('ordinary files pass', () async {
      expect(
        await check({
          'README.md': joined([
            'No Firebase, no ads. Never use `?',
            'key=` in an address.',
          ]),
          'lib/a.dart': "const header = 'x-goog-api-key';",
          'ios/project.yml':
              'targets:\n  App:\n    dependencies:\n'
              '      - target: Core\n',
          'ios/Chairside/A.swift': 'import SwiftUI\nimport CryptoKit\n',
          'ios/Chairside/Tests/ATests.swift':
              'import XCTest\n@testable import Chairside\n',
          'pubspec.lock': 'packages:\n  args:\n    dependency: direct\n',
          'apps/chairside_site/lib/a.dart': "h1([text('Transcript')])",
        }),
        isEmpty,
      );
    });

    test('keys and tokens are found, and never printed', () async {
      final secrets = {
        'a.txt': joined(['AI', 'za', 'B' * 35]),
        'b.txt': joined(['-----BEGIN ', 'PRIVATE KEY-----\n', 'M' * 40]),
        'c.txt': joined(['-----BEGIN EC ', 'PRIVATE KEY-----\n', 'M' * 40]),
        'd.txt': joined(['gh', 'p_', 'a1' * 18]),
        'e.txt': joined(['github', '_pat_', 'a1' * 41]),
        'f.txt': joined(['sk', '-ant-', 'a1' * 20]),
      };
      final found = await check(secrets);
      expect(found, hasLength(secrets.length));
      for (final (index, name) in secrets.keys.indexed) {
        expect(found[index], startsWith('$name:1: This looks like '));
      }
      expect(found.join(), isNot(contains('BBBB')));
      expect(found.join(), isNot(contains('MMMM')));
      expect(found.join(), isNot(contains('a1a1')));
    });

    test('a file made for secrets does not belong here at all', () async {
      expect(await check({'keys/signing.pem': 'x', '.env': 'A=1'}), [
        '.env: This kind of file holds secrets. Take it out.',
        'keys/signing.pem: This kind of file holds secrets. Take it out.',
      ]);
    });

    test('a key in an address and stored prompts are refused', () async {
      expect(
        await check({
          'lib/a.dart': joined([
            "get('https://a.example/x?",
            'key=',
            "' + k);",
          ]),
          'lib/b.dart': joined(["{'sto", "re': true}"]),
          'docs/a.md': joined(['`https://a.example/x?', 'key=abc`']),
        }),
        [
          'docs/a.md:1: A key belongs in a header, not in an address.',
          'lib/a.dart:1: A key belongs in a header, not in an address.',
          'lib/b.dart:1: Gemini must not store what it is asked. '
              'Send "store": false.',
        ],
      );
    });

    test('tracking, ads, and hosted fonts are refused', () async {
      expect(
        await check({
          'pubspec.lock':
              'packages:\n  firebase_core:\n    dependency: direct\n'
              '  sentry_flutter:\n    dependency: direct\n',
          'apps/chairside_site/web/a.css': joined([
            "@import 'https://fonts.google",
            "apis.com/css2';",
          ]),
          'apps/chairside_site/lib/a.dart': joined(['raw("<scr', 'ipt>")']),
        }),
        [
          'apps/chairside_site/lib/a.dart:1: The website runs no scripts.',
          'apps/chairside_site/web/a.css:1: '
              '${joined(['fonts.google', 'apis.com'])} follows readers '
              'around. Leave it out.',
          'pubspec.lock: firebase_core reports on readers. Leave it out.',
          'pubspec.lock: sentry_flutter reports on readers. Leave it out.',
        ],
      );
    });

    test('the iPhone app uses six Apple frameworks and no package', () async {
      expect(
        await check({
          'ios/project.yml':
              'packages:\n  Lib:\n    url: https://a.example\ntargets:\n'
              '  App:\n    dependencies:\n      - package: Lib\n',
          'ios/Chairside/A.swift': 'import SwiftUI\nimport WebKit\n',
          'ios/Podfile': '',
        }),
        [
          'ios/Chairside/A.swift:2: The app does not use WebKit.',
          'ios/Podfile: The app uses no packages by others.',
          'ios/project.yml: The app uses no packages by others.',
        ],
      );
    });

    test('there is no app for any other platform', () async {
      expect(
        await check({
          'apps/chairside_flutter/android/build.gradle': '',
          'apps/chairside_flutter/windows/runner/main.cpp': '',
        }),
        [
          'apps/chairside_flutter/android/build.gradle: '
              'Chairside is made for iPhone and iPad only.',
          'apps/chairside_flutter/windows/runner/main.cpp: '
              'Chairside is made for iPhone and iPad only.',
        ],
      );
    });

    test('multiple violations on one line keep their exact order', () async {
      final fontHost = joined(['fonts.google', 'apis.com']);
      final errorHost = joined(['sentry', '.io']);
      expect(
        await check({
          'apps/chairside_site/lib/a.dart': joined([
            'https://a.example/x?',
            'key=1 ',
            "{'sto",
            "re': true} ",
            fontHost,
            ' ',
            errorHost,
            ' <scr',
            'ipt>',
          ]),
        }),
        [
          'apps/chairside_site/lib/a.dart:1: '
              'A key belongs in a header, not in an address.',
          'apps/chairside_site/lib/a.dart:1: '
              'Gemini must not store what it is asked. Send "store": false.',
          'apps/chairside_site/lib/a.dart:1: '
              '$fontHost follows readers around. Leave it out.',
          'apps/chairside_site/lib/a.dart:1: '
              '$errorHost follows readers around. Leave it out.',
          'apps/chairside_site/lib/a.dart:1: The website runs no scripts.',
        ],
      );
    });

    test('violations on later lines report their exact line numbers', () async {
      final tracker = joined(['post', 'hog.com']);
      expect(
        await check({
          'apps/chairside_site/lib/page.dart': [
            'final a = 1;',
            'final b = 2;',
            joined(['final url = "https://', tracker, '";']),
            'final c = 3;',
            joined(['final tag = scr', 'ipt("x");']),
          ].join('\n'),
        }),
        [
          'apps/chairside_site/lib/page.dart:3: '
              '$tracker follows readers around. Leave it out.',
          'apps/chairside_site/lib/page.dart:5: The website runs no scripts.',
        ],
      );
    });

    test(
      'markdown allows bare key= examples while code refuses them',
      () async {
        expect(
          await check({
            'docs/guide.md': [
              joined(['Never put `?', 'key=` or `&', 'key=` in a URL.']),
              joined(['Also avoid "?', 'key=" in docs.']),
              joined(['Bad: https://a.example/x&', 'key=secret']),
            ].join('\n'),
            'lib/client.dart': [
              'const ok = true;',
              joined(["const a = '?", 'key=', "';"]),
              joined(["const b = '&", 'key=', "';"]),
            ].join('\n'),
          }),
          [
            'docs/guide.md:3: A key belongs in a header, not in an address.',
            'lib/client.dart:2: A key belongs in a header, not in an address.',
            'lib/client.dart:3: A key belongs in a header, not in an address.',
          ],
        );
      },
    );

    test('Swift app and test targets enforce their own import lists', () async {
      expect(
        await check({
          'ios/Chairside/App.swift': [
            'import SwiftUI',
            'import XCTest',
            'import Chairside',
          ].join('\n'),
          'ios/Chairside/Tests/AppTests.swift': [
            'import XCTest',
            '@testable import Chairside',
            'import WebKit',
          ].join('\n'),
        }),
        [
          'ios/Chairside/App.swift:2: The app does not use XCTest.',
          'ios/Chairside/App.swift:3: The app does not use Chairside.',
          'ios/Chairside/Tests/AppTests.swift:3: The app does not use WebKit.',
        ],
      );
    });

    test(
      'multiline store text across lines does not trigger a false positive',
      () async {
        expect(
          await check({
            'lib/multiline.dart': [
              "const a = 'store'",
              ': true;',
              'const b = "store":',
              '  true;',
            ].join('\n'),
          }),
          isEmpty,
        );
      },
    );

    test('every banned follower domain is detected', () async {
      final domains = [
        joined(['fonts.google', 'apis.com']),
        joined(['fonts.g', 'static.com']),
        joined(['use.type', 'kit.net']),
        joined(['googletag', 'manager.com']),
        joined(['google-', 'analytics.com']),
        joined(['double', 'click.net']),
        joined(['app-', 'measurement.com']),
        joined(['firebase', 'io.com']),
        joined(['supa', 'base.co']),
        joined(['sentry', '.io']),
        joined(['mix', 'panel.com']),
        joined(['ampli', 'tude.com']),
        joined(['post', 'hog.com']),
        joined(['connect.face', 'book.net']),
      ];
      expect(await check({'lib/trackers.txt': domains.join('\n')}), [
        for (final (index, domain) in domains.indexed)
          'lib/trackers.txt:${index + 1}: $domain follows readers around. '
              'Leave it out.',
      ]);
    });

    test(
      'multiple banned domains on one line report in left-to-right order',
      () async {
        final first = joined(['connect.face', 'book.net']);
        final second = joined(['sentry', '.io']);
        final third = joined(['supa', 'base.co']);
        final fourth = joined(['mix', 'panel.com']);
        expect(
          await check({
            'lib/row.txt': '$first and $second$third then $fourth\n',
          }),
          [
            'lib/row.txt:1: $first follows readers around. Leave it out.',
            'lib/row.txt:1: $second follows readers around. Leave it out.',
            'lib/row.txt:1: $third follows readers around. Leave it out.',
            'lib/row.txt:1: $fourth follows readers around. Leave it out.',
          ],
        );
      },
    );

    test(
      'follower matching is case-sensitive and guards short TLD prefixes',
      () async {
        final coWithCom = joined(['supa', 'base.com']);
        final coDomain = joined(['supa', 'base.co']);
        expect(
          await check({
            'lib/clean.txt': [
              '.com',
              '.net',
              '.io',
              '.co',
              'a.com x.net y.io z.co',
              joined(['SENTRY', '.IO']),
              joined(['Sentry', '.io']),
              joined(['sentry', '.IO']),
              joined(['Fonts.google', 'apis.com']),
              joined(['USE.TYPE', 'KIT.NET']),
            ].join('\n'),
            'lib/co_com.txt': 'https://$coWithCom/v1\n',
          }),
          ['lib/co_com.txt:1: $coDomain follows readers around. Leave it out.'],
        );
      },
    );

    test('safety_checks.dart passes its own check cleanly', () async {
      const path = 'packages/chairside_engine/lib/src/docs/safety_checks.dart';
      expect(await check({path: ours(path)}), isEmpty);
    });
  });

  group('workflow_sha_pinning_and_permissions', () {
    Future<List<String>> check(String workflow, {String name = 'ci.yml'}) =>
        problems('workflow_sha_pinning_and_permissions', {
          '.github/workflows/$name': workflow,
        });

    final sha = 'a1' * 20;

    test('a careful workflow passes', () async {
      expect(
        await check('''
on: push
permissions:
  contents: read
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@$sha # v7.0.1
      - uses: ./.github/actions/setup
      - run: dart test
  publish:
    environment: publish
    runs-on: ubuntu-latest
    env:
      KEY: \${{ secrets.GEMINI_API_KEY }}
    steps:
      - run: dart run chairside_engine run
'''),
        isEmpty,
      );
    });

    test('an action needs a full commit and a readable version', () async {
      expect(
        await check('''
on: push
permissions:
  contents: read
jobs:
  test:
    steps:
      - uses: actions/checkout@v7
      - uses: actions/cache@${sha.substring(8)} # v6
      - uses: actions/upload-artifact@$sha
'''),
        [
          '.github/workflows/ci.yml:7: Pin actions/checkout to a commit of 40 '
              'digits, with its version in a comment.',
          '.github/workflows/ci.yml:8: Pin actions/cache to a commit of 40 '
              'digits, with its version in a comment.',
          '.github/workflows/ci.yml:9: Pin actions/upload-artifact to a commit '
              'of 40 digits, with its version in a comment.',
        ],
      );
    });

    test('every workflow starts with read access and nothing else', () async {
      const jobs = 'jobs:\n  test:\n    steps: []\n';
      const problem =
          '.github/workflows/ci.yml: Start with permissions: contents: read.';
      expect(await check('on: push\n$jobs'), [problem]);
      expect(await check('on: push\npermissions: write-all\n$jobs'), [problem]);
      expect(
        await check(
          'on: push\npermissions:\n  contents: read\n  issues: write\n$jobs',
        ),
        [problem],
      );
    });

    test('only the jobs that need it may write', () async {
      const workflow = '''
on: push
permissions:
  contents: read
jobs:
  sync:
    permissions:
      contents: write
    steps: []
''';
      expect(await check(workflow, name: 'wiki-sync.yml'), isEmpty);
      expect(await check(workflow), [
        '.github/workflows/ci.yml: The job sync may not have contents: write.',
      ]);

      const releaseWorkflow = '''
on: workflow_dispatch
permissions:
  contents: read
jobs:
  release:
    permissions:
      contents: read
      id-token: write
      attestations: write
    steps: []
''';
      expect(await check(releaseWorkflow, name: 'ios-ci-release.yml'), isEmpty);
      expect(await check(releaseWorkflow, name: 'site-deploy.yml'), isEmpty);
      expect(
        await check(releaseWorkflow, name: 'publish-corrections.yml'),
        isEmpty,
      );
      expect(await check(releaseWorkflow), [
        '.github/workflows/ci.yml: The job release may not have id-token: write.',
        '.github/workflows/ci.yml: The job release may not have attestations: write.',
      ]);
      expect(await check(workflow, name: 'ios-ci-release.yml'), [
        '.github/workflows/ios-ci-release.yml: The job sync may not have contents: write.',
      ]);
      expect(await check(workflow, name: 'site-deploy.yml'), [
        '.github/workflows/site-deploy.yml: The job sync may not have contents: write.',
      ]);
    });

    test('secrets stay inside an environment', () async {
      expect(
        await check('''
on: push
permissions:
  contents: read
jobs:
  test:
    steps:
      - run: echo
        env:
          KEY: \${{ secrets.GEMINI_API_KEY }}
          TOKEN: \${{ secrets.GITHUB_TOKEN }}
'''),
        [
          '.github/workflows/ci.yml: The job test reads GEMINI_API_KEY without '
              'naming an environment.',
        ],
      );
    });

    test('only a workflow of ours can be handed a secret, by name', () async {
      Future<List<String>> call(String workflow, String secrets) => check('''
on: push
permissions:
  contents: read
jobs:
  corrections:
    uses: $workflow
    secrets:$secrets
''');
      const ours = './.github/workflows/publish-corrections.yml';
      const byName = '\n      TOKEN: \${{ secrets.TOKEN }}';
      expect(await call(ours, byName), isEmpty);
      expect(await call(ours, ' inherit'), [
        '.github/workflows/ci.yml: The job corrections hands over every '
            'secret. Name the ones it needs.',
      ]);
      expect(await call('stranger/work/.github/a.yml@$sha # v1', byName), [
        '.github/workflows/ci.yml: The job corrections reads TOKEN without '
            'naming an environment.',
      ]);
    });

    test('code from a stranger never meets a secret', () async {
      expect(
        await check('''
on:
  pull_request_target:
permissions:
  contents: read
jobs:
  test:
    steps:
      - run: echo "\${{ github.event.pull_request.title }}"
'''),
        [
          '.github/workflows/ci.yml: Do not use pull_request_target.',
          '.github/workflows/ci.yml:8: Pass github.event.pull_request.title '
              'through env. In a script it could run as code.',
        ],
      );
    });

    test('composite action scripts pass untrusted values and inputs through env', () async {
      expect(
        await problems('workflow_sha_pinning_and_permissions', {
          '.github/actions/demo/action.yml': '''
name: Demo
description: Tests script safety in composite actions.
inputs:
  ref:
    description: A ref name.
runs:
  using: composite
  steps:
    - name: Safe via env
      shell: bash
      env:
        REF: \${{ inputs.ref }}
      run: |
        echo "\$REF"
    - run: |
        echo "\$REF"
      shell: bash
      env:
        REF: \${{ inputs.ref }}
    - name: Unsafe inline
      shell: bash
      run: |
        echo "\${{ github.event.pull_request.title }}"
        echo "\${{ github.head_ref }}"
        echo "\${{ inputs.ref }}"
''',
        }),
        [
          '.github/actions/demo/action.yml:23: Pass '
              'github.event.pull_request.title through env. In a script it '
              'could run as code.',
          '.github/actions/demo/action.yml:24: Pass github.head_ref through '
              'env. In a script it could run as code.',
          '.github/actions/demo/action.yml:25: Pass inputs.ref through env. In '
              'a script it could run as code.',
        ],
      );
    });
  });

  group('fonts_and_notices_integrity', () {
    const license = 'SIL OPEN FONT LICENSE Version 1.1';
    const font = 'not really a font';
    final digest = sha256.convert(utf8.encode(font));
    final list = jsonEncode({
      'families': [
        {
          'id': 'body',
          'license_file': 'body/OFL.txt',
          'files': [
            {'path': 'body/A.ttf', 'sha256': '$digest'},
          ],
        },
      ],
    });
    final files = {
      'assets/fonts/fonts.json': list,
      'assets/fonts/body/A.ttf': font,
      'assets/fonts/body/OFL.txt': license,
      'ios/Fonts/A.ttf': font,
      'THIRD_PARTY_NOTICES.md':
          '| `assets/fonts/body/A.ttf` | `$digest` |\n| `args` | BSD |\n',
      'pubspec.lock': 'packages:\n  args:\n    source: hosted\n',
    };
    Future<List<String>> check(Map<String, String> changes) =>
        problems('fonts_and_notices_integrity', {...files, ...changes});

    test('fonts with a digest, a license, and a notice pass', () async {
      expect(await check({}), isEmpty);
    });

    test('a changed or unknown font is found wherever it is', () async {
      expect(await check({'ios/Fonts/A.ttf': 'another font'}), [
        'ios/Fonts/A.ttf is not a font from assets/fonts/fonts.json.',
      ]);
      expect(await check({'assets/fonts/body/A.ttf': 'another font'}), [
        'assets/fonts/body/A.ttf is not a font from assets/fonts/fonts.json.',
        'assets/fonts/body/A.ttf does not match its digest.',
      ]);
    });

    test('the license and the notice have to be there', () async {
      expect(await check({'assets/fonts/body/OFL.txt': 'Mine.'}), [
        'assets/fonts/body/OFL.txt does not hold the SIL Open Font License.',
      ]);
      expect(await check({'THIRD_PARTY_NOTICES.md': '| `args` | BSD |'}), [
        'THIRD_PARTY_NOTICES.md does not list assets/fonts/body/A.ttf with its '
            'digest.',
      ]);
    });

    test('every package has a notice, and no notice is left over', () async {
      expect(
        await check({
          'pubspec.lock':
              'packages:\n  http:\n    source: hosted\n'
              '  chairside_core:\n    source: path\n'
              '  flutter:\n    source: sdk\n',
        }),
        [
          'THIRD_PARTY_NOTICES.md does not list the package http.',
          'THIRD_PARTY_NOTICES.md lists the package args, which is not used.',
        ],
      );
    });
  });

  group('RepositoryFiles', () {
    test('returns consistent content across repeated bytes and text calls', () {
      final root = newRepository({'README.md': 'Calm words.\n'});
      final files = RepositoryFiles.of(root);

      final firstBytes = files.bytes('README.md');
      final secondBytes = files.bytes('README.md');
      expect(secondBytes, orderedEquals(firstBytes));
      expect(identical(firstBytes, secondBytes), isTrue);

      final firstText = files.text('README.md');
      final secondText = files.text('README.md');
      expect(firstText, 'Calm words.\n');
      expect(identical(firstText, secondText), isTrue);

      expect(
        () => files.bytes('missing.md'),
        throwsA(
          isA<RepositoryException>().having(
            (e) => e.message,
            'message',
            'missing.md is missing.',
          ),
        ),
      );
      expect(
        () => files.text('missing.md'),
        throwsA(isA<RepositoryException>()),
      );

      // A new instance reads fresh content from disk.
      File('${root.path}/README.md').writeAsStringSync('Updated words.\n');
      final fresh = RepositoryFiles.of(root);
      expect(fresh.text('README.md'), 'Updated words.\n');
    });
  });
}
