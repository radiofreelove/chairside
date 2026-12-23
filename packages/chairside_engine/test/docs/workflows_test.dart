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
        expect(job['secrets'], isNull, reason: name);
      }
      for (final step in stepsOf(workflow)) {
        if (step['uses'] != null) {
          expect(holdsSecret(step), isFalse, reason: name);
        }
        expect(holdsSecret(step['run']), isFalse, reason: name);
      }
    }
  });

  test('two runs never change the live edition at the same time', () {
    final locks = {
      for (final name in [
        'daily-edition.yml',
        'retraction-sweep.yml',
        'editorial-override.yml',
      ])
        jsonEncode(workflows[name]!['concurrency']),
    };
    expect(locks, hasLength(1));
    expect(locks.single, contains('"cancel-in-progress":false'));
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
