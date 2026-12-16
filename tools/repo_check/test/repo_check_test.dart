import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:repo_check/repo_check.dart';
import 'package:test/test.dart';

import '../bin/repo_check.dart' as cli;
import '../bin/wiki_export.dart' as wiki_export;

// Characters and secrets are built at runtime so this file passes the
// checks it tests.
final _emDash = String.fromCharCode(0x2014);
final _curlyQuote = String.fromCharCode(0x201C);
final _googleKey =
    'AI'
    'za'
    '${'A' * 35}';
final _pemHeader =
    '-----BEGIN '
    'PRIVATE KEY-----';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('repo_check_test'));
  tearDown(() => temp.deleteSync(recursive: true));

  void write(String relative, Object contents) {
    final file = File(p.join(temp.path, relative))
      ..parent.createSync(recursive: true);
    if (contents is List<int>) {
      file.writeAsBytesSync(contents);
    } else {
      file.writeAsStringSync(contents as String);
    }
  }

  List<Finding> check(Check check) => check.run(Repo.scan(temp.path));

  group('Repo.scan', () {
    test('skips generated folders and Apple bundles and sorts paths', () {
      write('b.md', 'b');
      write('a/c.md', 'c');
      write('.dart_tool/x.md', 'x');
      write('.swiftpm/y.md', 'y');
      write('.wrangler/z.md', 'z');
      write('build/y.md', 'y');
      write('apps/reader/ios/Flutter/App.framework/Font.ttf', 'font');
      write('build/Runner.xcarchive/embedded.mobileprovision', 'prov');
      final repo = Repo.scan(temp.path);
      expect(repo.files, ['a/c.md', 'b.md']);
      expect(repo.directories, [
        'a',
        'apps',
        'apps/reader',
        'apps/reader/ios',
        'apps/reader/ios/Flutter',
      ]);
    });

    test('treats NUL bytes and font files as binary', () {
      write('data.bin', [65, 0, 66]);
      write('font.ttf', 'not really a font');
      write('note.txt', 'hello');
      final repo = Repo.scan(temp.path);
      expect(repo.textFiles, ['note.txt']);
    });
  });

  test('required_files reports what is missing', () {
    write('README.md', '# Hi');
    final findings = check(
      RequiredFilesCheck(required: ['README.md', 'AGENTS.md']),
    );
    expect(findings.map((f) => f.path), ['AGENTS.md']);
  });

  group('fonts', () {
    String hash(String text) => sha256.convert(utf8.encode(text)).toString();

    void manifest({required String fontHash, String license = 'OFL-1.1'}) {
      write(
        'assets/fonts/fonts.json',
        jsonEncode({
          'fonts': [
            {
              'family': 'Test Sans',
              'file': 'assets/fonts/test/Test.ttf',
              'sha256': fontHash,
              'license': license,
              'license_file': 'assets/fonts/test/OFL.txt',
              'license_sha256': hash('license'),
              'source_url': 'https://example.org/Test.ttf',
              'upstream': 'https://example.org',
              'retrieved': '2026-12-15',
            },
          ],
        }),
      );
    }

    setUp(() {
      write('assets/fonts/test/Test.ttf', 'font bytes');
      write('assets/fonts/test/OFL.txt', 'license');
    });

    test('passes when checksums match', () {
      manifest(fontHash: hash('font bytes'));
      expect(check(FontsCheck()), isEmpty);
    });

    test('catches a changed file, a bad license and an unlisted font', () {
      manifest(fontHash: hash('other bytes'), license: 'Proprietary');
      write('apps/reader/fonts/Extra.otf', 'extra');
      final messages = check(FontsCheck()).map((f) => f.message).join('\n');
      expect(messages, contains('sha256 is'));
      expect(messages, contains('has license Proprietary'));
      expect(messages, contains('not listed'));
    });

    test('catches a missing manifest', () {
      final findings = check(FontsCheck());
      expect(findings.single.message, contains('fonts.json is missing'));
    });
  });

  group('markdown_links', () {
    test('accepts good links and ignores code and external links', () {
      write('docs/a.md', '# A');
      write('docs/img/x.png', [0]);
      write(
        'README.md',
        [
          '[a](docs/a.md) [anchor](docs/a.md#top) ![x](docs/img/x.png)',
          '[site](https://readchairside.com) [mail](mailto:x@example.org) [top](#top)',
          '`[code](missing.md)`',
          '```',
          '[fenced](missing.md)',
          '```',
          '[ref]: docs/a.md',
        ].join('\n'),
      );
      expect(check(MarkdownLinksCheck()), isEmpty);
    });

    test('reports broken and escaping links with line numbers', () {
      write('docs/b.md', 'Intro\n\n[gone](missing.md)\n[out](../../x.md)');
      final findings = check(MarkdownLinksCheck());
      expect(findings.map((f) => (f.line, f.message.split(':').first)), [
        (3, 'Broken link'),
        (4, 'Link leaves the repository'),
      ]);
    });

    test('resolves root-relative and encoded paths', () {
      expect(
        MarkdownLinksCheck.resolve('docs/a.md', '/README.md'),
        'README.md',
      );
      expect(
        MarkdownLinksCheck.resolve('docs/a.md', 'my%20file.md'),
        'docs/my file.md',
      );
      expect(MarkdownLinksCheck.resolve('docs/a.md', '#x'), isNull);
    });
  });

  test('docs_index finds unlisted pages', () {
    write('docs/README.md', '[One](one.md)\n[Decision](decisions/0001-x.md)');
    write('docs/one.md', '# One');
    write('docs/decisions/0001-x.md', '# X');
    write('docs/two.md', '# Two');
    expect(check(DocsIndexCheck()).map((f) => f.path), ['docs/two.md']);
  });

  group('house_style', () {
    test('flags dashes, curly quotes and emoji while allowing rebuild', () {
      write(
        'docs/a.md',
        [
          'Fine line',
          'A dash $_emDash here',
          'A figure dash ${String.fromCharCode(0x2012)} here',
          'A ${_curlyQuote}quote',
          'A low double quote ${String.fromCharCode(0x201E)}quote',
          'An emoji ${String.fromCharCode(0x2705)}',
          'We will rebuild cleanly when needed.',
        ].join('\n'),
      );
      final lines = check(HouseStyleCheck()).map((f) => f.line).toList();
      expect(lines, [2, 3, 4, 5, 6]);
    });

    test('leaves font licenses alone', () {
      write('assets/fonts/x/OFL.txt', 'Copyright $_emDash someone');
      expect(check(HouseStyleCheck()), isEmpty);
    });
  });

  group('secrets', () {
    test('flags keys in text and signing files by name', () {
      write('config/a.json', '{"key": "$_googleKey"}');
      write('notes.md', 'x\n$_pemHeader\n');
      write('AuthKey_ABC.p8', 'x');
      write('Cert.cer', 'x');
      write('.env', 'X=1');
      write('.env.example', 'X=');
      final findings = check(SecretsCheck());
      expect(findings.map((f) => '${f.path}:${f.line}'), {
        'config/a.json:1',
        'notes.md:2',
        'AuthKey_ABC.p8:null',
        'Cert.cer:null',
        '.env:null',
      });
    });

    test('passes clean files', () {
      write('README.md', 'Set GEMINI_API_KEY as a repository secret.');
      expect(check(SecretsCheck()), isEmpty);
    });
  });

  test(
    'platform_scope flags Android, desktop, reader web and Firebase files',
    () {
      write('apps/reader/android/app/build.gradle', '');
      write('apps/reader/web/index.html', '');
      write('apps/editor/web/index.html', '');
      write('apps/reader/ios/Runner/GoogleService-Info.plist', '');
      write('apps/reader/ios/Runner/Info.plist', '');
      final paths = check(PlatformScopeCheck()).map((f) => f.path).toSet();
      expect(paths, {
        'apps/reader/android',
        'apps/reader/web',
        'apps/reader/android/app/build.gradle',
        'apps/reader/ios/Runner/GoogleService-Info.plist',
      });
    },
  );

  group('tracking_sdks', () {
    test('flags analytics anywhere and AI clients in the reader', () {
      write(
        'apps/reader/pubspec.yaml',
        'dependencies:\n  http: ^1.0.0\n  firebase_analytics: ^1.0.0\n  chairside_gemini: any\n',
      );
      write('apps/reader/ios/Podfile', "pod 'FirebaseAnalytics'\n");
      write(
        'tools/pipeline/pubspec.yaml',
        'dependencies:\n  chairside_gemini: any\n',
      );
      final findings = check(TrackingSdksCheck());
      expect(findings.map((f) => '${f.path}:${f.line}'), [
        'apps/reader/ios/Podfile:1',
        'apps/reader/pubspec.yaml:3',
        'apps/reader/pubspec.yaml:4',
      ]);
    });

    test('ignores ordinary Podfile and lowercase adjust words', () {
      write(
        'apps/reader/ios/Podfile',
        "platform :ios, '15.0'\n# adjust target deployment below\n",
      );
      expect(check(TrackingSdksCheck()), isEmpty);
    });
  });

  group('dependency_rules', () {
    void packages({String model = '', String rules = ''}) {
      write(
        'packages/chairside_model/pubspec.yaml',
        'name: chairside_model\n$model\ndev_dependencies:\n  test: any\n',
      );
      write(
        'packages/chairside_rules/pubspec.yaml',
        'name: chairside_rules\n'
            'dependencies:\n  chairside_model: any\n$rules\n'
            'dev_dependencies:\n  test: any\n',
      );
    }

    test('passes the allowed shape', () {
      packages();
      write(
        'apps/reader/pubspec.yaml',
        'dependencies:\n'
            '  flutter:\n'
            '    sdk: flutter\n'
            '  cupertino_ui: any\n'
            '  http: any\n'
            '  chairside_fonts: any\n'
            '  chairside_model: any\n'
            '  chairside_rules: any\n',
      );
      expect(check(DependencyRulesCheck()), isEmpty);
    });

    test('flags unallowed runtime and override dependencies in reader app', () {
      packages();
      write(
        'apps/reader/pubspec.yaml',
        'dependencies:\n'
            '  flutter:\n'
            '    sdk: flutter\n'
            '  url_launcher: any\n'
            'dependency_overrides:\n'
            '  dio: any\n'
            '  chairside_gemini: any\n',
      );
      final findings = check(DependencyRulesCheck());
      expect(findings.map((f) => '${f.path}:${f.line}'), [
        'apps/reader/pubspec.yaml:4',
        'apps/reader/pubspec.yaml:6',
        'apps/reader/pubspec.yaml:7',
      ]);
    });

    test('flags any dependency of chairside_model', () {
      packages(model: 'dependencies:\n  collection: any');
      final findings = check(DependencyRulesCheck());
      expect(findings.map((f) => '${f.path}:${f.line}'), [
        'packages/chairside_model/pubspec.yaml:3',
      ]);
      expect(findings.single.message, contains('nothing outside the Dart SDK'));
    });

    test('flags chairside_rules depending on more than the model', () {
      packages(rules: '  chairside_gemini: any');
      final findings = check(DependencyRulesCheck());
      expect(findings.single.message, contains('remove chairside_gemini'));
    });

    test(
      'flags the Gemini client in the reader app, even as a dev dependency',
      () {
        packages();
        write(
          'apps/reader/pubspec.yaml',
          'dependencies:\n  http: any\ndev_dependencies:\n  chairside_gemini: any\n',
        );
        final findings = check(DependencyRulesCheck());
        expect(findings.map((f) => '${f.path}:${f.line}'), [
          'apps/reader/pubspec.yaml:4',
        ]);
      },
    );

    test('flags the Gemini client in the Editor', () {
      packages();
      write(
        'apps/editor/pubspec.yaml',
        'dependencies:\n  flutter:\n    sdk: flutter\n  chairside_gemini: any\n',
      );
      final findings = check(DependencyRulesCheck());
      expect(findings.map((f) => '${f.path}:${f.line}'), [
        'apps/editor/pubspec.yaml:4',
      ]);
    });

    test('flags anything but Flutter in the fonts package', () {
      packages();
      write(
        'assets/fonts/pubspec.yaml',
        'dependencies:\n  flutter:\n    sdk: flutter\n  http: any\n',
      );
      final findings = check(DependencyRulesCheck());
      expect(findings.single.message, contains('remove http'));
    });

    test('flags a missing shared package', () {
      final findings = check(DependencyRulesCheck());
      expect(findings.map((f) => f.path), [
        'packages/chairside_model/pubspec.yaml',
        'packages/chairside_rules/pubspec.yaml',
      ]);
    });

    test('reads only names directly under the section', () {
      expect(
        DependencyRulesCheck.dependencyLines(
          'name: x\n# note\ndependencies:\n  a: any\n  b:\n    path: ../b\n'
              'dev_dependencies:\n  c: any\n',
          'dependencies',
        ),
        [('a', 4), ('b', 5)],
      );
    });
  });

  group('wiki', () {
    void writeWiki() {
      write('wiki/Home.md', '# Home');
      write('wiki/_Footer.md', 'Footer');
      write('wiki/_Sidebar.md', '[Home](Home.md)\n[Costs](Costs.md)');
      write('wiki/Costs.md', '# Costs');
    }

    test('passes a complete wiki and an absent one', () {
      expect(check(WikiCheck()), isEmpty);
      writeWiki();
      expect(check(WikiCheck()), isEmpty);
    });

    test('finds missing, unlinked, badly named and nested pages', () {
      writeWiki();
      File(p.join(temp.path, 'wiki/_Footer.md')).deleteSync();
      write('wiki/Orphan.md', '# Orphan');
      write('wiki/Bad name.md', '# Bad');
      write('wiki/sub/Page.md', '# Nested');
      final findings = check(WikiCheck());
      expect(
        findings.map((f) => '${f.path}: ${f.message}'),
        unorderedEquals([
          'wiki/_Footer.md: Required wiki page is missing',
          'wiki/Bad name.md: Wiki page names are Markdown files named with '
              'letters, digits and hyphens',
          'wiki/sub/Page.md: Wiki pages cannot be in subfolders',
          'wiki/Bad name.md: Not linked from wiki/_Sidebar.md',
          'wiki/Orphan.md: Not linked from wiki/_Sidebar.md',
        ]),
      );
    });

    test('export makes links absolute and leaves code alone', () {
      const url = 'https://github.com/o/r';
      String export(String text) => exportWikiPage(
        'wiki/Page.md',
        text,
        repositoryUrl: '$url/',
        isDirectory: (path) => path == 'docs',
      );
      expect(export('[Home](Home.md)'), '[Home]($url/wiki)');
      expect(
        export('See [costs](Costs.md#gemini-in-detail).'),
        'See [costs]($url/wiki/Costs#gemini-in-detail).',
      );
      expect(
        export('[FAQ](../docs/faq.md#privacy "FAQ")'),
        '[FAQ]($url/blob/main/docs/faq.md#privacy "FAQ")',
      );
      expect(export('[Docs](../docs)'), '[Docs]($url/tree/main/docs)');
      expect(
        export('![Card](../docs/assets/card.png)'),
        '![Card]($url/raw/main/docs/assets/card.png)',
      );
      expect(
        export('[`config/sources.json`](../config/sources.json)'),
        '[`config/sources.json`]($url/blob/main/config/sources.json)',
      );
      expect(
        export('`[x](../a.md)` [y](https://e.com) [z](#top)'),
        '`[x](../a.md)` [y](https://e.com) [z](#top)',
      );
      expect(
        export('```\n[x](../a.md)\n```\n[a]: ../a.md'),
        '```\n[x](../a.md)\n```\n[a]: $url/blob/main/a.md',
      );
    });

    test('export command writes the pages and refuses a broken wiki', () {
      writeWiki();
      write('wiki/Costs.md', '[Home](Home.md)');
      final out = p.join(temp.path, 'out');
      final ok = wiki_export.run(
        [
          '--root',
          temp.path,
          '--out',
          out,
          '--repository-url',
          'https://github.com/o/r',
        ],
        out: StringBuffer(),
        err: StringBuffer(),
      );
      expect(ok, 0);
      expect(
        File(p.join(out, 'Costs.md')).readAsStringSync(),
        '[Home](https://github.com/o/r/wiki)',
      );
      expect(File(p.join(out, '_Sidebar.md')).existsSync(), isTrue);

      write('wiki/Costs.md', '[Gone](Gone.md)');
      final err = StringBuffer();
      expect(
        wiki_export.run(
          ['--root', temp.path, '--out', out],
          out: StringBuffer(),
          err: err,
        ),
        1,
      );
      expect(err.toString(), contains('Broken link: Gone.md'));
      expect(wiki_export.run([], out: StringBuffer(), err: StringBuffer()), 2);
    });
  });

  group('cli', () {
    test('exits 1 with annotations in GitHub Actions', () {
      write('README.md', 'x $_emDash y');
      final out = StringBuffer();
      final code = cli.run(
        ['--root', temp.path, '--only', 'house_style'],
        {'GITHUB_ACTIONS': 'true'},
        out: out,
        err: StringBuffer(),
      );
      expect(code, 1);
      expect(
        out.toString(),
        contains(
          '::error file=README.md,line=1,title=repo_check house_style::',
        ),
      );
    });

    test('exits 0 when clean and 2 on a bad option', () {
      write('README.md', 'clean');
      final out = StringBuffer();
      expect(
        cli.run(
          ['--root', temp.path, '--only', 'house_style'],
          {},
          out: out,
          err: StringBuffer(),
        ),
        0,
      );
      expect(out.toString(), contains('1 checks passed'));
      expect(
        cli.run(
          ['--only', 'nope'],
          {},
          out: StringBuffer(),
          err: StringBuffer(),
        ),
        2,
      );
      expect(
        cli.run(
          ['--root', p.join(temp.path, 'missing')],
          {},
          out: StringBuffer(),
          err: StringBuffer(),
        ),
        2,
      );
    });
  });
}
