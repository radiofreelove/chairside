import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';
import '../support/run_engine.dart';

const _files = {
  'wiki/Home.md': '''
![Banner](../docs/assets/banner.png)

Read [the rules](Rules-explained.md#hype-words), [the rules](Rules-explained.md),
[this page](#start), the [models](../config/ai_models.json#L2),
the [prompts](../prompts), the [docs](../docs/README.md#index), and
[the site](https://readchairside.com). Write to <mailto:a@example.com>.

## Start

`[left alone](Rules-explained.md)`

```md
[left alone](../prompts)
```
''',
  'wiki/Rules-explained.md': '# Rules explained\n\n## Hype words\n',
  'wiki/_Sidebar.md': '[Home](Home.md)\n',
  'wiki/_Footer.md': 'Edit [the source](../wiki).\n',
  'docs/README.md': '# Index\n',
  'docs/assets/banner.png': 'a picture',
  'config/ai_models.json': '{\n}\n',
  'prompts/draft.v1.md': 'Draft.\n',
};

void main() {
  late Directory out;

  setUp(() {
    out = Directory.systemTemp.createTempSync('chairside_wiki_');
    addTearDown(() => out.deleteSync(recursive: true));
  });

  Future<EngineResult> export(
    Map<String, String> files, {
    Map<String, String> environment = const {},
  }) => runInProcess(
    ['wiki-export', '--out', out.path],
    root: newRepository(files),
    environment: environment,
  );

  String page(String name) => File(p.join(out.path, name)).readAsStringSync();

  test('every kind of link gets its address on GitHub', () async {
    final result = await export(_files);
    expect(result.err, isEmpty);
    expect(result.exitCode, 0);
    expect(result.out, contains('4 pages'));
    const site = 'https://github.com/radiofreelove/chairside';
    const raw = 'https://raw.githubusercontent.com/radiofreelove/chairside';
    expect(page('Home.md'), '''
![Banner]($raw/main/docs/assets/banner.png)

Read [the rules]($site/wiki/Rules-explained#hype-words), [the rules]($site/wiki/Rules-explained),
[this page](#start), the [models]($site/blob/main/config/ai_models.json#L2),
the [prompts]($site/tree/main/prompts), the [docs]($site/blob/main/docs/README.md#index), and
[the site](https://readchairside.com). Write to <mailto:a@example.com>.

## Start

`[left alone](Rules-explained.md)`

```md
[left alone](../prompts)
```
''');
    expect(page('_Sidebar.md'), '[Home]($site/wiki/Home)\n');
    expect(page('_Footer.md'), 'Edit [the source]($site/tree/main/wiki).\n');
  });

  test('a copy of the repository links to itself', () async {
    await export(_files, environment: {'GITHUB_REPOSITORY': 'someone/copy'});
    expect(
      page('_Sidebar.md'),
      '[Home](https://github.com/someone/copy/wiki/Home)\n',
    );
  });

  test('a second export gives the same files', () async {
    await export(_files);
    final first = page('Home.md');
    final result = await export(_files);
    expect(result.exitCode, 0);
    expect(page('Home.md'), first);
  });

  test('a page that is gone from the source is named and left alone', () async {
    File(p.join(out.path, 'Old-page.md')).writeAsStringSync('old');
    final result = await export(_files);
    expect(result.exitCode, 1);
    expect(result.err, contains('Old-page.md is not a page any more.'));
    expect(page('Old-page.md'), 'old');
  });

  test('nothing is written when a link leads nowhere', () async {
    final result = await export({
      ..._files,
      'wiki/Home.md': 'See [this](Missing.md).\n',
    });
    expect(result.exitCode, 1);
    expect(
      result.err,
      contains('wiki/Home.md:1: There is no wiki/Missing.md.'),
    );
    expect(out.listSync(), isEmpty);
  });

  test('it needs to know where to write', () async {
    final result = await runInProcess([
      'wiki-export',
    ], root: newRepository(_files));
    expect(result.exitCode, 64);
    expect(result.err, contains('--out'));
  });
}
