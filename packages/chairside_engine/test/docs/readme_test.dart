import 'dart:convert';
import 'dart:io';

import 'package:chairside_engine/src/docs/markdown_page.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';
import '../support/run_engine.dart';

void main() {
  test('the README quotes what its example really prints', () async {
    final root = repositoryRoot();
    final readme = MarkdownPage(
      File(p.join(root, 'README.md')).readAsStringSync(),
    );
    final commands = readme.codeBlocks.firstWhere((b) => b.label == 'sh').code;
    final quoted = readme.codeBlocks.firstWhere((b) => b.label == 'text').code;

    const engine = 'dart run chairside_engine ';
    final example = const LineSplitter()
        .convert(commands)
        .singleWhere((line) => line.startsWith(engine));
    final result = await runInProcess(
      example.substring(engine.length).split(' '),
      root: Directory(root),
    );

    expect(result.exitCode, 0);
    expect(
      const LineSplitter().convert(result.out),
      containsAllInOrder(const LineSplitter().convert(quoted)),
    );
  });
}
