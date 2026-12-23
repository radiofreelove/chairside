import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';

void main() {
  test('a reader that stops early, such as head, is no error', () {
    final result = Process.runSync('sh', [
      '-c',
      r'"$0" "$1" check-sentence --example | true',
      Platform.resolvedExecutable,
      p.join('packages', 'chairside_engine', 'bin', 'chairside_engine.dart'),
    ], workingDirectory: repositoryRoot());
    expect(result.stderr, isEmpty);
  }, testOn: 'posix');
}
