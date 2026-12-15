import 'dart:convert';
import 'dart:io';

import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../bin/gemini_smoke.dart' as smoke;

final _fakeKey =
    'test'
    '-key-'
    'not-real';

void main() {
  late Directory temp;
  late String configPath;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('gemini_smoke_test');
    configPath = '${temp.path}/gemini_models.json';
    File(configPath).writeAsStringSync(
      jsonEncode({
        'roles': {'smoke': 'cheap-model'},
        'pricing': {
          'checked_on': '2026-12-15',
          'verified': false,
          'batch_discount': 0.5,
          'models': {
            'cheap-model': {
              'input_usd_per_million': 0.25,
              'output_usd_per_million': 1.5,
            },
          },
          'fallback': {
            'input_usd_per_million': 4,
            'output_usd_per_million': 18,
          },
        },
        'limits': {
          'pause_scheduled_usd': 25,
          'stop_all_usd': 30,
          'google_project_cap_usd': 40,
        },
      }),
    );
  });

  tearDown(() => temp.deleteSync(recursive: true));

  GeminiClient fakeClient(String key, List<String> calls) => GeminiClient(
    apiKey: key,
    httpClient: MockClient((request) async {
      calls.add(request.url.path.split('/').last);
      if (request.url.path.endsWith(':countTokens')) {
        return http.Response(jsonEncode({'totalTokens': 12}), 200);
      }
      return http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'Chairside smoke test passed'},
                ],
              },
              'finishReason': 'STOP',
            },
          ],
          'usageMetadata': {'promptTokenCount': 12, 'candidatesTokenCount': 5},
          'modelVersion': 'cheap-model-001',
        }),
        200,
      );
    }),
  );

  Future<(int, String, String)> runSmoke(
    List<String> args,
    Map<String, String> env,
    List<String> calls,
  ) async {
    final outFile = File('${temp.path}/out.txt');
    final errFile = File('${temp.path}/err.txt');
    final out = outFile.openWrite();
    final err = errFile.openWrite();
    final code = await smoke.run(
      args,
      env,
      clientFactory: (key) => fakeClient(key, calls),
      out: out,
      err: err,
    );
    await out.close();
    await err.close();
    return (code, outFile.readAsStringSync(), errFile.readAsStringSync());
  }

  test('runs one call and writes the step summary', () async {
    final calls = <String>[];
    final summary = '${temp.path}/summary.md';
    final (code, out, err) = await runSmoke(
      ['--config', configPath],
      {'GEMINI_API_KEY': _fakeKey, 'GITHUB_STEP_SUMMARY': summary},
      calls,
    );
    expect(err, isEmpty);
    expect(code, 0);
    expect(calls, ['cheap-model:countTokens', 'cheap-model:generateContent']);
    expect(out, contains('Reply: Chairside smoke test passed'));
    expect(out, contains(r'Estimated cost: $0.000011'));
    expect(out, isNot(contains(_fakeKey)));
    expect(File(summary).readAsStringSync(), contains('## Gemini smoke test'));
  });

  test('exits 2 without a key and makes no call', () async {
    final calls = <String>[];
    final (code, _, err) = await runSmoke(['--config', configPath], {}, calls);
    expect(code, 2);
    expect(err, contains('GEMINI_API_KEY'));
    expect(calls, isEmpty);
  });

  test('exits 2 on a missing config', () async {
    final calls = <String>[];
    final (code, _, err) = await runSmoke(
      ['--config', '${temp.path}/missing.json'],
      {'GEMINI_API_KEY': _fakeKey},
      calls,
    );
    expect(code, 2);
    expect(err, contains('Config error'));
    expect(calls, isEmpty);
  });

  test('exits 3 when the guard refuses, before any paid call', () async {
    final calls = <String>[];
    final (code, _, err) = await runSmoke(
      ['--config', configPath, '--month-to-date-usd', '30'],
      {'GEMINI_API_KEY': _fakeKey},
      calls,
    );
    expect(code, 3);
    expect(err, contains('Hard stop'));
    expect(calls, ['cheap-model:countTokens']);
  });
}
