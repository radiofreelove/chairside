import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/repository.dart';

/// The scripts that explain a failed run of the iOS workflow. They need only
/// tools that every machine has, so they can be tried without a Mac.
void main() {
  late Directory home;
  setUp(() => home = Directory.systemTemp.createTempSync('chairside_ios_'));
  tearDown(() => home.deleteSync(recursive: true));

  Future<ProcessResult> run(
    String script, [
    List<String> arguments = const [],
  ]) => Process.run(
    'bash',
    [p.join(repositoryRoot(), 'ios', script), ...arguments],
    environment: {'HOME': home.path},
    workingDirectory: home.path,
  );

  String logWith(String text) {
    final file = File(p.join(home.path, 'build.log'))..writeAsStringSync(text);
    return file.path;
  }

  test('a machine without a crash is no failure', () async {
    final result = await run('report_crashes.sh');
    expect(result.stderr, isEmpty);
    expect(result.exitCode, 0);
    expect(result.stdout, 'No crash.\n');
  });

  test('a crash is told by its reason and its calls', () async {
    final folder = p.join(home.path, 'Library', 'Logs', 'DiagnosticReports');
    Directory(folder).createSync(recursive: true);
    File(p.join(folder, 'Chairside-2027.ips')).writeAsStringSync(
      '{"app_name": "Chairside"}\n'
      '{"procName": "Chairside", "captureTime": "now", "faultingThread": 1, '
      '"exception": {"type": "EXC_BREAKPOINT"}, "asi": {"a": ["Index"]}, '
      '"usedImages": [{"name": "SwiftUI"}], "threads": [{"frames": []}, '
      '{"frames": [{"imageIndex": 0, "symbol": "body"}]}]}\n',
    );
    final result = await run('report_crashes.sh');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
      result.stdout,
      allOf(contains('EXC_BREAKPOINT'), contains('SwiftUI  body')),
    );
  });

  test('no line of a log is carried out as a command', () async {
    final log = logWith(
      'main.swift:1: error: too bad\n'
      '::add-mask::error: iPhone\n'
      'x ##[add-mask]error: iPad\n',
    );
    final result = await run('report_problems.sh', [log]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final lines = '${result.stdout}'.split('\n');
    final stop = lines.indexWhere((it) => it.startsWith('::stop-commands::'));
    final token = lines[stop].split('::').last;
    expect(token, matches(RegExp(r'^[0-9a-f]{32}$')));
    final start = lines.indexOf('::$token::');
    for (final line in [
      'main.swift:1: error',
      '::add-mask::',
      '##[add-mask]',
    ]) {
      final at = lines.indexWhere((it) => it.contains(line));
      expect(at, allOf(greaterThan(stop), lessThan(start)), reason: line);
    }
    final note = lines.singleWhere((it) => it.startsWith('::error '));
    expect(note, contains('too bad%0A::add-mask::'));
  });
}
