import 'dart:io';

import 'package:chairside_engine/src/docs/markdown_page.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';

void main() {
  test('the commands in the document prove an edition and catch a change', () {
    final page = MarkdownPage(
      File(p.join(repositoryRoot(), 'docs', 'verify-an-edition.md'))
          .readAsStringSync(),
    );
    final commands = [
      for (final block in page.codeBlocks)
        if (block.label == 'sh') block.code,
    ];
    final folder = Directory.systemTemp.createTempSync('chairside');
    addTearDown(() => folder.deleteSync(recursive: true));
    Link(p.join(folder.path, 'test_vectors'))
        .createSync(p.join(repositoryRoot(), 'test_vectors'));
    ProcessResult run(String script) => Process.runSync('sh', [
      '-eu',
      '-c',
      script,
    ], workingDirectory: folder.path);

    final [practice, check, change, ...] = commands;
    expect(run(practice).stderr, isEmpty);
    final good = run(check);
    expect(good.stdout, contains('Signature Verified Successfully'));
    expect(good.exitCode, 0);
    final changed = run(change);
    expect(changed.stdout, contains('Signature Verification Failure'));
    expect(changed.exitCode, isNot(0));
  });
}
