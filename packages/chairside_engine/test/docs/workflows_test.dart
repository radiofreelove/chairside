import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/repository.dart';

const _cloudflare = {
  'CLOUDFLARE_ACCOUNT_ID': r'${{ vars.CLOUDFLARE_ACCOUNT_ID }}',
  'CLOUDFLARE_API_TOKEN': r'${{ secrets.CLOUDFLARE_API_TOKEN }}',
};
const _database = {
  ..._cloudflare,
  'CLOUDFLARE_D1_DATABASE_ID': r'${{ vars.CLOUDFLARE_D1_DATABASE_ID }}',
};
const _signingKey = {
  'EDITION_SIGNING_KEY': r'${{ secrets.EDITION_SIGNING_KEY }}',
};
const _alerts = {'GITHUB_TOKEN': r'${{ github.token }}'};
const _caps = {
  'GEMINI_DAILY_HARD_CAP_MICRO_USD':
      r'${{ vars.GEMINI_DAILY_HARD_CAP_MICRO_USD }}',
  'GEMINI_MONTHLY_HARD_CAP_MICRO_USD':
      r'${{ vars.GEMINI_MONTHLY_HARD_CAP_MICRO_USD }}',
  'GEMINI_MONTHLY_WARN_MICRO_USD': r'${{ vars.GEMINI_MONTHLY_WARN_MICRO_USD }}',
};

/// The workflows that can change the live edition or the public corrections.
const _publishing = [
  'daily-edition.yml',
  'retraction-sweep.yml',
  'editorial-override.yml',
];

/// What each workflow has to hand to the engine, and where it takes it from.
const _needed = {
  'daily-edition.yml': {
    ..._database,
    ..._signingKey,
    ..._alerts,
    ..._caps,
    'AUTOPUBLISH_ENABLED': r'${{ vars.AUTOPUBLISH_ENABLED }}',
    'GEMINI_API_KEY': r'${{ secrets.GEMINI_API_KEY }}',
  },
  'retraction-sweep.yml': {..._database, ..._signingKey, ..._alerts},
  'editorial-override.yml': {..._database, ..._signingKey},
  'spend-watchdog.yml': {..._database, ..._alerts, ..._caps},
  'site-deploy.yml': _cloudflare,
  'publish-corrections.yml': _cloudflare,
};

void main() {
  final folder = p.join(repositoryRoot(), '.github', 'workflows');
  final workflows = {
    for (final file in Directory(folder).listSync().whereType<File>())
      p.basename(file.path): loadYaml(file.readAsStringSync()) as YamlMap,
  };
  Iterable<YamlMap> jobsOf(YamlMap workflow) =>
      (workflow['jobs'] as YamlMap).values.cast<YamlMap>();
  Iterable<YamlMap> stepsOf(YamlMap workflow) => [
    for (final job in jobsOf(workflow))
      ...(job['steps'] as YamlList? ?? const <Object?>[]).cast<YamlMap>(),
  ];

  for (final MapEntry(key: name, value: needed) in _needed.entries) {
    test('$name gives the engine every value it needs', () {
      final environments = [
        for (final step in stepsOf(workflows[name]!))
          if ('${step['run']}'.contains('dart run chairside_engine'))
            {...?step['env'] as YamlMap?},
      ];
      expect(environments, anyElement(allOf(_holding(needed))));
    });
  }

  test('a secret goes to one step of ours, never to a job or an action', () {
    bool holdsSecret(Object? part) => jsonEncode(part).contains('secrets.');
    for (final MapEntry(key: name, value: workflow) in workflows.entries) {
      expect(holdsSecret(workflow['env']), isFalse, reason: name);
      for (final job in jobsOf(workflow)) {
        expect(holdsSecret(job['env']), isFalse, reason: name);
        if (job['uses'] == null) expect(job['secrets'], isNull, reason: name);
      }
      for (final step in stepsOf(workflow)) {
        if (step['uses'] != null) {
          expect(holdsSecret(step), isFalse, reason: name);
        }
        expect(holdsSecret(step['run']), isFalse, reason: name);
      }
    }
  });

  // Without a value GitHub hands over an empty string and says nothing.
  test('a workflow that calls another one hands over what it needs', () {
    for (final MapEntry(key: name, value: workflow) in workflows.entries) {
      for (final job in jobsOf(workflow)) {
        final called = '${job['uses'] ?? ''}'.split('/').last;
        if (called.isEmpty) continue;
        final offer =
            (workflows[called]!['on'] as YamlMap)['workflow_call'] as YamlMap;
        final wanted = {
          for (final step in stepsOf(workflows[called]!))
            for (final match in RegExp(
              r'secrets\.(\w+)',
            ).allMatches(jsonEncode(step)))
              match[1]!,
        };
        expect(offer['secrets'], {
          for (final secret in wanted)
            secret: allOf(containsPair('required', true)),
        }, reason: called);
        expect(job['secrets'], {
          for (final secret in wanted) secret: '\${{ secrets.$secret }}',
        }, reason: name);
      }
    }
  });

  test('two runs never change the live edition at the same time', () {
    final locks = {
      for (final name in _publishing)
        jsonEncode(workflows[name]!['concurrency']),
    };
    expect(locks, hasLength(1));
    expect(locks.single, contains('"cancel-in-progress":false'));
  });

  // By default GitHub cancels a run that waits as soon as a newer one comes.
  test('a retraction that waits for another run is not cancelled', () {
    for (final name in [..._publishing, 'site-deploy.yml']) {
      expect(
        workflows[name]!['concurrency'],
        containsPair('queue', 'max'),
        reason: name,
      );
    }
  });

  test('two runs never replace the website at the same time', () {
    final jobs = workflows['publish-corrections.yml']!['jobs'] as YamlMap;
    expect(
      (jobs['website'] as YamlMap)['concurrency'],
      workflows['site-deploy.yml']!['concurrency'],
    );
  });

  // A retraction is on record before the edition goes out. When the edition
  // gets stuck, the next run delivers it.
  test('the site learns of every correction, even from a failed run', () {
    for (final name in _publishing) {
      final workflow = workflows[name]!;
      final jobs = workflow['jobs'] as YamlMap;
      final job = jobs['corrections'] as YamlMap;
      expect(job['uses'], endsWith('/publish-corrections.yml'), reason: name);
      expect(job['if'], startsWith('!cancelled() && '), reason: name);
      final steps = stepsOf(workflow).toList();
      final run = steps.indexWhere(
        (step) => '${step['run']}'.contains('dart run chairside_engine'),
      );
      for (final step in steps.skip(run + 1)) {
        expect(step['if'], startsWith('!cancelled()'), reason: name);
      }
      expect(steps.skip(run + 1), hasLength(2), reason: name);
    }
  });

  test('the documents name the times at which the schedules run', () {
    final pipeline = File(
      p.join(repositoryRoot(), 'docs', 'autonomous-pipeline.md'),
    ).readAsStringSync();
    final spending = File(p.join(repositoryRoot(), 'docs', 'spending-caps.md'))
        .readAsStringSync();
    for (final (name, page, day) in [
      ('daily-edition.yml', pipeline, '*'),
      ('retraction-sweep.yml', pipeline, '1'),
      ('spend-watchdog.yml', spending, '*'),
    ]) {
      final schedule = (workflows[name]!['on'] as YamlMap)['schedule'];
      final cron = '${((schedule as YamlList).single as YamlMap)['cron']}';
      final [minute, hour, _, _, weekday] = cron.split(' ');
      expect(weekday, day, reason: name);
      expect(
        page,
        contains('${hour.padLeft(2, '0')}:${minute.padLeft(2, '0')} UTC'),
        reason: name,
      );
    }
  });

  // GitHub drops runs when too many start at once, above all at the full hour:
  // https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule
  test('no schedule starts at the full hour', () {
    for (final MapEntry(key: name, value: workflow) in workflows.entries) {
      final events = workflow['on'];
      final schedules = events is YamlMap ? events['schedule'] : null;
      for (final entry in (schedules as YamlList?) ?? const <Object?>[]) {
        final minute = '${(entry as YamlMap)['cron']}'.split(' ').first;
        expect(int.parse(minute), greaterThan(0), reason: name);
      }
    }
  });

  test('a test on a Mac runs on a simulator that was made for it', () {
    // A machine that has just started may not know its own simulators yet.
    for (final job in jobsOf(workflows['ios-ci-release.yml']!)) {
      final scripts = [
        for (final step in (job['steps'] as YamlList).cast<YamlMap>())
          '${step['run'] ?? ''}',
      ];
      final tests = scripts.where((it) => it.contains('xcodebuild test'));
      for (final script in tests) {
        expect(script, contains(r'-destination "id=$SIMULATOR"'));
      }
      expect(
        scripts.where((it) => it.contains('ios/start_simulator.sh')),
        hasLength(tests.isEmpty ? 0 : 1),
        reason: '${job['name']}',
      );
      expect(scripts.join(), isNot(contains('platform=iOS Simulator')));
    }
  });

  // Pull requests take two Macs and main takes five, while GitHub gives out
  // only a few at the same time.
  test('a newer commit stops the tests on a branch, but never on main', () {
    final rule = workflows['ios-ci-release.yml']!['concurrency'] as YamlMap;
    const onBranch =
        "github.event_name != 'workflow_dispatch' && "
        "github.ref != 'refs/heads/main'";
    expect(rule['cancel-in-progress'], '\${{ $onBranch }}');
    // A run with a group of its own has nothing to stop and nothing to wait for.
    expect(
      rule['group'],
      'ios-\${{ $onBranch && github.ref || github.run_id }}',
    );
  });

  // GitHub drops a job that has waited for a Mac for a quarter of an hour, and
  // then somebody has to start it again.
  test('the devices take turns on two Macs', () {
    final jobs = workflows['ios-ci-release.yml']!['jobs'] as YamlMap;
    final strategy = (jobs['screens'] as YamlMap)['strategy'] as YamlMap;
    expect(strategy['max-parallel'], 2);
    expect(strategy['fail-fast'], isFalse);
    expect(strategy['matrix'], r'${{ fromJSON(needs.parity.outputs.matrix) }}');
  });

  test('the app and tests are built once in parity and handed to screens', () {
    final jobs = workflows['ios-ci-release.yml']!['jobs'] as YamlMap;
    final paritySteps = ((jobs['parity'] as YamlMap)['steps'] as YamlList)
        .cast<YamlMap>();
    final screenSteps = ((jobs['screens'] as YamlMap)['steps'] as YamlList)
        .cast<YamlMap>();

    final parityRuns = [for (final step in paritySteps) '${step['run'] ?? ''}'];
    final screenRuns = [for (final step in screenSteps) '${step['run'] ?? ''}'];

    expect(
      parityRuns.where((it) => it.contains('xcodebuild build-for-testing')),
      hasLength(1),
    );
    expect(
      parityRuns.where(
        (it) =>
            it.contains('xcodebuild test-without-building') &&
            it.contains('-xctestrun'),
      ),
      hasLength(1),
    );
    expect(parityRuns, anyElement(contains('tar -cf ios-test-products.tar')));
    final upload = paritySteps.singleWhere(
      (it) => '${it['uses'] ?? ''}'.startsWith('actions/upload-artifact@'),
    );
    expect((upload['with'] as YamlMap)['name'], 'ios-test-products');
    expect((upload['with'] as YamlMap)['retention-days'], 1);

    expect(
      screenRuns.where((it) => it.contains('xcodebuild build-for-testing')),
      isEmpty,
    );
    expect(screenRuns.where((it) => it.contains('xcodegen')), isEmpty);
    final download = screenSteps.singleWhere(
      (it) => '${it['uses'] ?? ''}'.startsWith('actions/download-artifact@'),
    );
    expect((download['with'] as YamlMap)['name'], 'ios-test-products');
    expect(
      screenRuns.where(
        (it) =>
            it.contains('xcodebuild test-without-building') &&
            it.contains('-xctestrun'),
      ),
      hasLength(2),
    );

    final parityProblems = paritySteps.singleWhere(
      (it) => '${it['run'] ?? ''}'.contains('ios/report_problems.sh'),
    );
    expect(
      '${parityProblems['run']}',
      contains('ios/report_problems.sh build.log test.log archive.log'),
    );

    final screenProblems = screenSteps.singleWhere(
      (it) => '${it['run'] ?? ''}'.contains('ios/report_problems.sh'),
    );
    expect(
      '${screenProblems['run']}',
      contains('ios/report_problems.sh standard.log careful.log'),
    );
    expect('${screenProblems['run']}', isNot(contains('build.log')));

    final release = jobs['release'] as YamlMap;
    expect(release['needs'], ['generated', 'parity', 'screens']);
  });

  test(
    'pull requests audit one phone while main and releases test all four',
    () {
      final jobs = workflows['ios-ci-release.yml']!['jobs'] as YamlMap;
      final parity = jobs['parity'] as YamlMap;
      expect(
        (parity['outputs'] as YamlMap)['matrix'],
        r'${{ steps.matrix.outputs.matrix }}',
      );
      final steps = (parity['steps'] as YamlList).cast<YamlMap>();
      final step = steps.singleWhere((it) => it['id'] == 'matrix');
      final script = '${step['run']}';
      final payloads = [
        for (final match in RegExp(r"matrix=(\{[^\n']+\})").allMatches(script))
          jsonDecode(match[1]!) as Map<String, Object?>,
      ];
      expect(payloads, hasLength(2));

      final full = (payloads[0]['include']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(full.map((it) => it['device']), [
        'iPhone SE (3rd generation)',
        'iPad Pro 13-inch (M5)',
        'iPhone 17',
        'iPhone 17 Pro Max',
      ]);
      expect(full.where((it) => it['store'] == 'yes'), hasLength(3));

      final branch = (payloads[1]['include']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(branch, [
        {
          'device': 'iPhone SE (3rd generation)',
          'window': '320x568',
          'audit': 'yes',
        },
      ]);
    },
  );

  test('every run on a Mac names the complaints that do not count', () {
    final jobs = workflows['ios-ci-release.yml']!['jobs'] as YamlMap;
    final steps = ((jobs['screens'] as YamlMap)['steps'] as YamlList)
        .cast<YamlMap>();
    final step = steps.singleWhere(
      (it) => '${it['run']}'.contains('ios/report_excuses.sh'),
    );
    expect('${step['run']}', contains('standard.log careful.log'));
    expect(step['if'], startsWith('(success() || failure())'));
    expect(step['if'], contains("steps.products.outcome == 'success'"));
  });

  test('a step that explains a run on a Mac hands over its whole log', () {
    final steps = [
      for (final step in stepsOf(workflows['ios-ci-release.yml']!))
        if (RegExp('ios/(report|collect)_').hasMatch('${step['run']}')) step,
    ];
    expect(steps, isNotEmpty);
    for (final step in steps) {
      final last = '${step['run']}'.trim().split('\n').last.trim();
      expect(last, 'ios/finish_log.sh', reason: '${step['name']}');
    }
  });

  test('the last check waits for every other one', () {
    final jobs = workflows['ci.yml']!['jobs'] as YamlMap;
    final last = jobs['passed'] as YamlMap;
    expect(
      last['needs'],
      unorderedEquals(jobs.keys.where((it) => it != 'passed')),
    );
    expect(last['if'], 'always()');
  });

  test('a merge does not replace the website before the owner says so', () {
    final job = jobsOf(workflows['site-deploy.yml']!).single;
    expect(
      job['if'],
      allOf(
        contains("github.event_name == 'workflow_dispatch'"),
        contains("vars.SITE_AUTODEPLOY_ENABLED == 'true'"),
      ),
    );
  });
}

Matcher _holding(Map<String, String> entries) => allOf([
  for (final MapEntry(key: name, value: source) in entries.entries)
    containsPair(name, source),
]);
