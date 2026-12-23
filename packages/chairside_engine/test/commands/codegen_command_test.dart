import 'dart:io';

import 'package:chairside_core/codegen.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';
import '../support/run_engine.dart';

void main() {
  late Directory root;

  setUp(() {
    root = copyOfRepository([
      designTokensPath,
      editionKeysPath,
      'assets/fonts',
    ]);
    addTearDown(() => root.deleteSync(recursive: true));
  });

  File file(String path) => File(p.join(root.path, path));

  test('writes every file, and then the check passes', () async {
    final written = await runInProcess(['codegen'], root: root);
    expect(written.err, isEmpty);
    expect(written.exitCode, 0);
    expect(file('test_vectors/ed25519_rfc8032.json').existsSync(), isTrue);
    expect(
      file('ios/Chairside/Generated/ChairsideContract.swift').existsSync(),
      isTrue,
    );

    final checked = await runInProcess(['codegen', '--check'], root: root);
    expect(checked.err, isEmpty);
    expect(checked.exitCode, 0);
    expect(checked.out, contains('up to date'));
  });

  test('the check fails on a file that is missing', () async {
    final result = await runInProcess(['codegen', '--check'], root: root);
    expect(result.exitCode, 1);
    expect(result.err, contains('tokens.g.css is missing'));
    expect(file('test_vectors').existsSync(), isFalse);
  });

  test('the check fails on one changed byte and names the place', () async {
    await runInProcess(['codegen'], root: root);
    final css = file('apps/chairside_site/web/styles/tokens.g.css');
    css.writeAsStringSync(
      css.readAsStringSync().replaceFirst('#DCD6DA', '#DCD6DB'),
    );
    final result = await runInProcess(['codegen', '--check'], root: root);
    expect(result.exitCode, 1);
    expect(result.err, contains('tokens.g.css differs at line '));
    expect(result.err, contains('dart run chairside_engine codegen'));
    expect(css.readAsStringSync(), contains('#DCD6DB'));
  });

  test('a file that is no longer generated is reported, not deleted', () async {
    await runInProcess(['codegen'], root: root);
    final old = file('test_vectors/old_cases.json')..writeAsStringSync('{}');
    for (final arguments in [
      ['codegen', '--check'],
      ['codegen'],
    ]) {
      final result = await runInProcess(arguments, root: root);
      expect(result.exitCode, 1);
      expect(result.err, contains('old_cases.json'));
      expect(old.existsSync(), isTrue);
    }
  });

  test('leaves files alone that are already right', () async {
    await runInProcess(['codegen'], root: root);
    final css = file('apps/chairside_site/web/styles/tokens.g.css');
    final past = DateTime.utc(2020);
    css.setLastModifiedSync(past);
    final result = await runInProcess(['codegen'], root: root);
    expect(result.exitCode, 0);
    expect(css.lastModifiedSync().toUtc(), past);
  });

  test(
    'refuses tokens that break a rule, with no half-written files',
    () async {
      final tokens = file(designTokensPath);
      tokens.writeAsStringSync(
        tokens.readAsStringSync().replaceFirst('"#2F2131"', '"#8F8191"'),
      );
      final result = await runInProcess(['codegen'], root: root);
      expect(result.exitCode, 1);
      expect(result.err, contains('primaryTextContrast'));
      expect(file('test_vectors').existsSync(), isFalse);
    },
  );

  test('explains an unknown command', () async {
    final result = await runInProcess(['publish-everything'], root: root);
    expect(result.exitCode, 64);
    expect(result.err, contains('publish-everything'));
  });

  test('lists its commands', () async {
    final result = await runInProcess(['--help'], root: root);
    expect(result.exitCode, 0);
    expect(result.out, contains('codegen'));
  });
}
