// The wiki's Rules explained page and `dart run bin/check.dart` show these
// results. If a rule change alters one, update wiki/Rules-explained.md and
// the README's table in the same change.

import 'package:chairside_rules/chairside_rules.dart';
import 'package:chairside_rules/src/check_command.dart';
import 'package:test/test.dart';

const _expected = <String, Set<String>>{
  'Osimertinib cut the risk of progression by 30 percent.': {
    'number_not_in_source',
    'absolute_measure_missing',
    'layer_one_self_contained',
  },
  'Osimertinib lowered the relative risk of progression by 28 percent '
      '(hazard ratio 0.72).': {
    'absolute_measure_missing',
    'layer_one_self_contained',
  },
  'Progression-free survival was 11.2 months with osimertinib and 7.9 '
          'months with placebo, a 28 percent lower relative risk of progression '
          '(hazard ratio 0.72).':
      {},
  'Overall survival was 11.2 months with osimertinib.': {'endpoint_mismatch'},
  'People on osimertinib lived longer.': {'survival_claim_unsupported'},
  'It is not yet known whether people live longer.': {},
  'Osimertinib versus gefitinib slowed growth by 3.3 months.': {
    'number_not_in_source',
    'comparator_not_in_source',
  },
  'Osimertinib was better than placebo on quality of life.': {
    'superiority_direction',
  },
  'A breakthrough in the fight against lung cancer.': {
    'breakthrough',
    'fighting',
  },
  'The medicine eased breakthrough pain.': {},
  'Infection-fighting white blood cells recovered sooner.': {},
};

Set<String> _rules(List<Finding> findings) => {
  for (final f in findings) f.rule.id,
};

/// Runs the command with fake files and input.
({int code, String out, String err}) _run(
  List<String> args, {
  Map<String, String> files = const {},
  String input = '',
}) {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = runCheck(
    args,
    readFile: (path) => files[path],
    readInput: () => input,
    out: out,
    err: err,
  );
  return (code: code, out: '$out', err: '$err');
}

void main() {
  group('the wiki examples', () {
    test('cover every example sentence, in page order', () {
      expect(exampleSentences, _expected.keys.toList());
    });

    for (final MapEntry(key: sentence, value: rules) in _expected.entries) {
      test(rules.isEmpty ? 'pass: $sentence' : 'refuse: $sentence', () {
        expect(_rules(checkPassage(sentence, exampleSource)), rules);
      });
    }
  });

  group('checkPassage', () {
    const source = 'Median overall survival was 14.1 months with drug A.';

    test('applies the field limits', () {
      expect(
        _rules(
          checkPassage(
            'Drug A helped. It was tested. People took it.',
            source,
            field: DraftField.headline,
          ),
        ),
        contains('sentence_limit'),
      );
    });

    test('applies the headline rule only to headlines', () {
      const omnibus = 'Three new treatments slowed lung cancer growth.';
      expect(
        _rules(checkPassage(omnibus, source, field: DraftField.headline)),
        contains('omnibus_headline'),
      );
      expect(
        _rules(checkPassage(omnibus, source)),
        isNot(contains('omnibus_headline')),
      );
    });

    test('applies the language rules', () {
      expect(
        _rules(checkPassage('Drug A is a miracle!', source)),
        containsAll(['miracle', 'exclamation_mark']),
      );
    });

    test('passes a grounded passage', () {
      expect(
        checkPassage(
          'Median overall survival was 14.1 months with drug A.',
          source,
        ),
        isEmpty,
      );
    });
  });

  group('the check command', () {
    const files = {'source.txt': exampleSource};

    test('passes a grounded passage given as arguments', () {
      final run = _run([
        '--source',
        'source.txt',
        'Median',
        'progression-free survival was 11.2 months with osimertinib.',
      ], files: files);
      expect(run.code, checkPasses);
      expect(run.out, contains('Checked as why_it_matters'));
      expect(run.out, contains('Passes every rule.'));
    });

    test('reports findings and exits 1', () {
      final run = _run([
        '--source',
        'source.txt',
        '--field',
        'headline',
        'Overall survival was 11.2 months with osimertinib.',
      ], files: files);
      expect(run.code, checkFound);
      expect(run.out, contains('Checked as headline'));
      expect(run.out, contains('endpoint_mismatch:'));
    });

    test('reads the passage from standard input', () {
      final run = _run(
        ['--source', 'source.txt'],
        files: files,
        input: 'People on osimertinib lived longer.\n',
      );
      expect(run.code, checkFound);
      expect(run.out, contains('survival_claim_unsupported'));
    });

    test('keeps words after -- as the passage', () {
      final run = _run([
        '--source',
        'source.txt',
        '--',
        '--example',
      ], files: files);
      expect(run.code, checkPasses);
    });

    test('runs the worked examples', () {
      final run = _run(['--example']);
      expect(run.code, checkPasses);
      expect(run.out, contains(exampleSource));
      for (final sentence in exampleSentences) {
        expect(run.out, contains('"$sentence"'));
      }
      expect(run.out, contains('superiority_direction'));
    });

    test('prints help', () {
      final run = _run(['--help']);
      expect(run.code, checkPasses);
      expect(run.out, contains('Usage:'));
    });

    for (final (args, message) in [
      (<String>[], 'Give a source'),
      (['--source'], '--source needs a value'),
      (['--source', 'missing.txt', 'x'], 'Cannot read'),
      (['--source', 'source.txt', '--field', 'title', 'x'], 'Unknown field'),
      (['--source', 'source.txt', '--loud', 'x'], 'Unknown option'),
      (['--source', 'source.txt'], 'Give a passage'),
      (['--example', 'extra'], 'takes no source or passage'),
    ]) {
      test('refuses ${args.isEmpty ? 'no arguments' : args.join(' ')}', () {
        final run = _run(args, files: files);
        expect(run.code, checkUsageError);
        expect(run.err, contains(message));
      });
    }

    test('refuses an empty source file', () {
      final run = _run(
        ['--source', 'empty.txt', 'x'],
        files: {'empty.txt': '  '},
      );
      expect(run.code, checkUsageError);
      expect(run.err, contains('is empty'));
    });
  });
}
