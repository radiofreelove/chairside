import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/run_engine.dart';

const _source =
    'In this randomized trial, 612 adults with colon cancer took zelvorafine '
    'or a placebo after surgery. Disease-free survival at 3 years was 81% with '
    'zelvorafine and 74% with placebo (hazard ratio, 0.70; P=0.01).';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('chairside_test_'));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<EngineResult> check(List<String> arguments) =>
      runInProcess(['check-sentence', ...arguments], root: folder);

  test('the example needs no network, no key, and no file', () async {
    final result = await check(['--example']);
    expect(result.err, isEmpty);
    expect(result.exitCode, 0);
    expect(result.out, contains('Allowed: '));
    expect(result.out, contains('Refused: '));
    expect(result.out, contains('invented'));
    for (final rule in [
      RuleId.numberNotInSource,
      RuleId.survivalClaimUnsupported,
      RuleId.absoluteMeasureMissing,
      RuleId.hrComplementFraming,
      RuleId.endpointMismatch,
      RuleId.hypeBreakthrough,
    ]) {
      expect(result.out, contains(rule.name));
    }
  });

  test('allows a sentence that fits the source', () async {
    final result = await check([
      '--sentence',
      'After 3 years, 81% of people were alive and free of cancer with '
          'zelvorafine, compared with 74% with a placebo.',
      '--source-text',
      _source,
    ]);
    expect(result.exitCode, 0);
    expect(result.out, startsWith('Allowed: '));
  });

  test('refuses a sentence and says why', () async {
    final result = await check([
      '--sentence',
      'People lived longer with zelvorafine.',
      '--source-text',
      _source,
    ]);
    expect(result.exitCode, 1);
    expect(result.out, startsWith('Refused: People lived longer'));
    expect(result.out, contains('survivalClaimUnsupported: '));
  });

  test('reads a long source from a file', () async {
    final file = File('${folder.path}/source.txt')..writeAsStringSync(_source);
    final result = await check([
      '--sentence',
      'It was tested in 612 adults.',
      '--source-file',
      file.path,
    ]);
    expect(result.exitCode, 0);
  });

  test('needs a sentence and one source', () async {
    for (final arguments in [
      <String>[],
      ['--sentence', 'A sentence.'],
      ['--source-text', _source],
      ['--sentence', ' ', '--source-text', _source],
      ['--sentence', 'A sentence.', '--source-file', '${folder.path}/none'],
      ['--sentence', 'A.', '--source-text', _source, '--source-file', 'x'],
      ['--example', '--sentence', 'A sentence.'],
    ]) {
      expect((await check(arguments)).exitCode, 64, reason: '$arguments');
    }
  });
}
