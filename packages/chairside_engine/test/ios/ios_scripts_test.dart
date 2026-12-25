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
    environment: {
      'HOME': home.path,
      'PATH': '${home.path}/tools:${Platform.environment['PATH']}',
    },
    workingDirectory: home.path,
  );

  String logWith(String text) {
    final file = File(p.join(home.path, 'build.log'))..writeAsStringSync(text);
    return file.path;
  }

  // Stands in for a tool that only a Mac has.
  Future<void> tool(String name, String command) async {
    final file = File(p.join(home.path, 'tools', name))
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/bash\n$command\n');
    await Process.run('chmod', ['+x', file.path]);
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

  test(
    'a list that is too long for its note is cut, and nothing fails',
    () async {
      final log = logWith(
        [
          for (var i = 100; i < 1000; i++)
            'COMPLAINT $i. Filter: "Größe" may be clipped at larger sizes.',
        ].join('\n'),
      );
      final result = await run('report_problems.sh', [log]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final lines = '${result.stdout}'.split('\n');
      expect(lines.where((it) => it.startsWith('COMPLAINT ')), hasLength(900));
      final note = lines.singleWhere((it) => it.startsWith('::error '));
      expect(note, contains('::COMPLAINT 100. Filter: "Größe" may be'));
      final words = note.split('::').last.replaceAll('%0A', '\n');
      expect(words.length, inInclusiveRange(3800, 4000));
    },
  );

  test('half a letter is left out, and nothing fails', () async {
    // The line is cut after 600 bytes here, and each of its letters has two.
    final log = logWith('COMPLAINT 1. ${'ö' * 400}');
    final result = await run('report_problems.sh', [log]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final note = '${result.stdout}'.trim().split('\n').last;
    expect(note, matches(RegExp(r'::COMPLAINT 1\. ö{293,}$')));
  });

  test('Xcode explains why it found no device', () async {
    final log = logWith(
      'Command line invocation:\n'
      'xcodebuild: error: Unable to find a device matching the provided '
      'destination specifier:\n'
      '\t\t{ platform:iOS Simulator, OS:latest, name:iPhone 17 }\n'
      '\n'
      '\tThe requested device could not be found because no available devices '
      'matched the request.\n',
    );
    final result = await run('report_problems.sh', [log]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
      result.stdout,
      allOf(contains('name:iPhone 17 }'), contains('no available devices')),
    );
    expect(result.stdout, isNot(contains('Command line invocation')));
  });

  test(
    'every complaint that does not count is named with its reason',
    () async {
      final log = logWith(
        'LET PASS testSmall: Filter: Contrast failed | measured 7.1 to 1\n'
        '    t =     1.00s Tap "Filter" Button\n'
        'LET PASS testLarge: About: Contrast failed | measured 6.4 to 1\n'
        'LET PASS testSmall: Filter: Contrast failed | measured 7.1 to 1\n',
      );
      final result = await run('report_excuses.sh', [log, 'missing.log']);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(
        [for (final line in '${result.stdout}'.trim().split('\n')) line.trim()],
        [
          '::group::Complaints in $log that do not count',
          '1 LET PASS testLarge: About: Contrast failed | measured 6.4 to 1',
          '2 LET PASS testSmall: Filter: Contrast failed | measured 7.1 to 1',
          '::endgroup::',
        ],
      );
    },
  );

  test('a run without such a complaint is no failure', () async {
    final result = await run('report_excuses.sh', [logWith('All is well.\n')]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  });

  group('a new simulator', () {
    late File handedOn;

    /// Answers like `xcrun simctl` of a machine that knows iOS only from its
    /// `from`th answer on. If that is a later one, the first is an error.
    Future<void> machine({required int from}) async {
      await tool('sleep', r'echo "$*" >>"$HOME/slept"');
      await tool('xcrun', '''
echo "\$*" >>"\$HOME/calls"
case "\$2" in
  list)
    echo >>"\$HOME/asked"
    asked=\$(wc -l <"\$HOME/asked")
    if [ "\$asked" -lt $from ]; then
      [ "\$asked" -gt 1 ] || exit 1
      echo '{"runtimes": []}'
    else
      echo '{"runtimes": [
        {"platform": "iOS", "isAvailable": true, "version": "26.10", "identifier": "iOS-26-10"},
        {"platform": "iOS", "isAvailable": true, "version": "26.5", "identifier": "iOS-26-5"},
        {"platform": "iOS", "isAvailable": false, "version": "27.0", "identifier": "iOS-27-0"},
        {"platform": "watchOS", "isAvailable": true, "version": "28.0", "identifier": "watchOS-28-0"}]}'
    fi ;;
  create) echo "THE-ID" ;;
esac''');
    }

    Future<ProcessResult> start() => Process.run(
      'bash',
      [p.join(repositoryRoot(), 'ios', 'start_simulator.sh'), 'iPhone 17'],
      environment: {
        'HOME': home.path,
        'GITHUB_ENV': handedOn.path,
        'PATH': '${home.path}/tools:${Platform.environment['PATH']}',
      },
    );

    List<String> linesOf(String name) {
      final file = File(p.join(home.path, name));
      return file.existsSync() ? file.readAsLinesSync() : const [];
    }

    setUp(() => handedOn = File(p.join(home.path, 'env'))..createSync());

    test('has the newest iOS, and later steps learn its id', () async {
      await machine(from: 1);
      final result = await start();
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(linesOf('calls'), [
        'simctl list runtimes -j',
        'simctl create Chairside iPhone 17 iPhone 17 iOS-26-10',
        'simctl boot THE-ID',
      ]);
      expect(handedOn.readAsStringSync(), 'SIMULATOR=THE-ID\n');
      expect(linesOf('slept'), isEmpty);
    });

    test('waits for a machine that is still getting ready', () async {
      await machine(from: 3);
      final result = await start();
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(linesOf('slept'), hasLength(2));
      expect(handedOn.readAsStringSync(), 'SIMULATOR=THE-ID\n');
    });

    test('says so when the machine has no iOS at all', () async {
      await machine(from: 1000000);
      final result = await start();
      expect(result.exitCode, 1);
      expect(result.stdout, contains('::error::'));
      expect(linesOf('calls'), everyElement('simctl list runtimes -j'));
      expect(handedOn.readAsStringSync(), isEmpty);
    });
  });

  test('the tests that took longest are named first', () async {
    final log = logWith(
      [
        for (var i = 100; i < 180; i++)
          "Test Case '-[Core.WordTests test$i]' passed (0.$i seconds).",
        "Test Case '-[Screens.AuditTests testSmall]' passed (9.500 seconds).",
        "Test Case '-[Screens.AuditTests testLarge]' failed (102.300 seconds).",
      ].join('\n'),
    );
    final result = await run('report_times.sh', [log]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final times = [
      for (final line in '${result.stdout}'.split('\n'))
        if (line.startsWith('TIME')) line.replaceAll(RegExp(' +'), ' '),
    ];
    expect(times.take(2), [
      'TIME 102.3 s: Screens.AuditTests testLarge failed',
      'TIME 9.5 s: Screens.AuditTests testSmall passed',
    ]);
    expect(times, hasLength(40));
  });

  test('the steps of all tests are added up by kind', () async {
    final log = logWith(
      '    t =     1.00s Tap "Filter" Button\n'
      '    t =     3.50s Tap "Done" Button\n'
      '    t =     4.00s Checking existence of `StaticText`\n'
      '    t =     4.25s Tear Down\n'
      "Test Case '-[Screens.AuditTests testSmall]' passed (4.500 seconds).",
    );
    final result = await run('report_times.sh', [log]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
      result.stdout,
      matches(RegExp(r'STEP +3\.0 s in +2 times: Tap "\.\.\." Button')),
    );
  });

  test('a step ends only after its last line was taken', () async {
    // GitHub drops whatever it has not read a few seconds after a step ended.
    final script = p.join(repositoryRoot(), 'ios', 'finish_log.sh');
    final result = await Process.run('bash', [
      '-c',
      '{ echo "the last line"; "$script"; touch ended; } '
          '| { sleep 1; [ -e ended ] && echo "too early"; head -n 1; cat >rest; }',
    ], workingDirectory: home.path);
    expect(result.stderr, isEmpty);
    expect(result.stdout, 'the last line\n');
    final rest = File(p.join(home.path, 'rest')).readAsStringSync();
    expect(rest.trim(), isEmpty, reason: 'nobody should see how it waits');
  });

  group('a finished app', () {
    late String app;

    void write(String name, String text) =>
        File(p.join(home.path, name)).writeAsStringSync(text);

    setUp(() async {
      app = p.join(home.path, 'Chairside.app');
      Directory(app).createSync();
      write('Chairside.app/Chairside', 'the program');
      write(
        'Chairside.app/PrivacyInfo.xcprivacy',
        '{"NSPrivacyTracking": false, "NSPrivacyTrackingDomains": [], '
            '"NSPrivacyCollectedDataTypes": [], "NSPrivacyAccessedAPITypes": '
            '[{"NSPrivacyAccessedAPIType": '
            '"NSPrivacyAccessedAPICategoryUserDefaults", '
            '"NSPrivacyAccessedAPITypeReasons": ["CA92.1"]}]}',
      );
      write(
        'Chairside.app/Info.plist',
        '{"ITSAppUsesNonExemptEncryption": false, '
            '"CFBundleIdentifier": "com.readchairside.app"}',
      );
      write('calls.txt', '_swift_retain\n_objc_msgSend\n');
      write('names.txt', 'standardUserDefaults\nlight_arrives\n');
      await tool('plutil', r'cat "${@: -1}"');
      await tool('otool', r'printf "%s:\n\t/usr/lib/libSystem.B.dylib\n" "$2"');
      await tool('nm', r'cat "$HOME/calls.txt"');
      await tool('strings', r'cat "$HOME/names.txt"');
    });

    test('passes when it only keeps settings', () async {
      final result = await run('check_release.sh', [app]);
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(result.stdout, contains('0 problems'));
    });

    // https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
    for (final call in [
      '_stat',
      r'_fstat$INODE64',
      '_statvfs',
      '_getattrlistbulk',
      '_mach_absolute_time',
      '_NSFileModificationDate',
      '_NSURLCreationDateKey',
      '_NSURLVolumeAvailableCapacityForImportantUsageKey',
      '_NSFileSystemFreeSize',
      r'_$s10Foundation17URLResourceValuesV23contentModificationDateAA0F0VSgvg',
    ]) {
      test('is refused when it calls $call', () async {
        write('calls.txt', '_swift_retain\n$call\n');
        final result = await run('check_release.sh', [app]);
        expect(result.exitCode, 1);
        expect(result.stdout, contains('without a reason in its privacy file'));
        expect(result.stdout, contains(call));
      });
    }

    for (final name in [
      'systemUptime',
      'activeInputModes',
      'fileModificationDate',
    ]) {
      test('is refused when it asks for $name', () async {
        write('names.txt', 'standardUserDefaults\n$name\n');
        final result = await run('check_release.sh', [app]);
        expect(result.exitCode, 1);
        expect(result.stdout, contains(name));
      });
    }

    test('fails when otool fails', () async {
      await tool('otool', 'exit 1');
      final result = await run('check_release.sh', [app]);
      expect(result.exitCode, isNot(0));
    });

    test('fails when otool lists no libraries', () async {
      await tool('otool', r'printf "%s:\n" "$2"');
      final result = await run('check_release.sh', [app]);
      expect(result.exitCode, isNot(0));
      expect(result.stderr, isNotEmpty);
    });

    test('fails when nm fails', () async {
      await tool('nm', 'exit 1');
      final result = await run('check_release.sh', [app]);
      expect(result.exitCode, isNot(0));
    });

    test('fails when strings fails', () async {
      await tool('strings', 'exit 1');
      final result = await run('check_release.sh', [app]);
      expect(result.exitCode, isNot(0));
    });

    test('fails when jq fails while reading samples', () async {
      await tool('jq', r'''case "$*" in
  *edition_retracted.json*) exit 1 ;;
  *) PATH="${PATH#"$HOME/tools:"}" exec jq "$@" ;;
esac''');
      final result = await run('check_release.sh', [app]);
      expect(result.exitCode, isNot(0));
    });

    test('fails when jq returns no samples', () async {
      await tool('jq', r'''case "$*" in
  *edition_retracted.json*) exit 0 ;;
  *) PATH="${PATH#"$HOME/tools:"}" exec jq "$@" ;;
esac''');
      final result = await run('check_release.sh', [app]);
      expect(result.exitCode, isNot(0));
      expect(result.stderr, isNotEmpty);
    });
  });
}
