import 'dart:io';

import 'package:chairside_site/chairside_site.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/build.dart';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('chairside-site-'));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<ProcessResult> run(List<String> arguments) => Process.run(
    Platform.resolvedExecutable,
    ['run', 'chairside_site', ...arguments],
    workingDirectory: repositoryRoot().path,
  );

  test(
    'writes the site, replaces an old one, and gives no other advice',
    () async {
      final output = Directory(p.join(folder.path, 'site'));
      // An old build with a page that no longer exists.
      File(p.join(output.path, '_headers')).createSync(recursive: true);
      File(p.join(output.path, 'old.html')).createSync();

      final result = await run([output.path]);

      expect(result.stderr, isEmpty);
      expect(result.stdout, 'Wrote 19 files to ${output.path}.\n');
      expect(result.exitCode, 0);
      expect(File(p.join(output.path, 'index.html')).existsSync(), isTrue);
      expect(
        File(p.join(output.path, '.well-known', 'security.txt')).existsSync(),
        isTrue,
      );
      expect(File(p.join(output.path, 'old.html')).existsSync(), isFalse);
    },
  );

  test('never empties a folder that holds something else', () async {
    final keep = File(p.join(folder.path, 'keep.txt'))..createSync();
    final result = await run([folder.path]);
    expect(result.stderr, contains('holds other files'));
    expect(result.exitCode, 1);
    expect(keep.existsSync(), isTrue);
  });

  group('findRepositoryRoot', () {
    test('finds the repository root from a nested folder', () {
      final nested = Directory(
        p.join(repositoryRoot().path, 'apps', 'chairside_site', 'lib'),
      );
      expect(findRepositoryRoot(nested).path, repositoryRoot().path);
    });

    test('defaults to the current working directory', () {
      expect(findRepositoryRoot().path, repositoryRoot().path);
    });

    test('throws a StateError outside the repository', () {
      expect(() => findRepositoryRoot(folder), throwsA(isA<StateError>()));
    });
  });
}
