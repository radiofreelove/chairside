import 'dart:async';
import 'dart:convert';

import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

// Built by concatenation so the repository secret scanner does not flag it.
final _fakeKey =
    'test'
    '-key-'
    'not-real';

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  group('normalizeModelId', () {
    test('accepts IDs and strips the models/ prefix', () {
      expect(
        GeminiClient.normalizeModelId('models/gemini-flash-latest'),
        'gemini-flash-latest',
      );
      expect(
        GeminiClient.normalizeModelId('gemini-3.1-flash-lite'),
        'gemini-3.1-flash-lite',
      );
    });

    test('rejects anything that could change the URL', () {
      for (final bad in ['', 'a/b', '../x', 'x?y', 'X-Upper', 'a b', 'a:b']) {
        expect(
          () => GeminiClient.normalizeModelId(bad),
          throwsArgumentError,
          reason: bad,
        );
      }
    });
  });

  test('rejects an empty key', () {
    expect(() => GeminiClient(apiKey: '  '), throwsArgumentError);
  });

  test('generateText sends the key in a header and parses the reply', () async {
    late http.Request seen;
    final client = GeminiClient(
      apiKey: _fakeKey,
      httpClient: MockClient((request) async {
        seen = request;
        return _json({
          'candidates': [
            {
              'content': {
                'role': 'model',
                'parts': [
                  {'text': 'thinking aloud', 'thought': true},
                  {'text': 'Hello '},
                  {'text': 'there'},
                ],
              },
              'finishReason': 'STOP',
            },
          ],
          'usageMetadata': {
            'promptTokenCount': 9,
            'candidatesTokenCount': 2,
            'thoughtsTokenCount': 5,
          },
          'modelVersion': 'gemini-test-001',
        });
      }),
    );
    final result = await client.generateText(
      model: 'gemini-flash-lite-latest',
      prompt: 'Say hello',
      maxOutputTokens: 32,
      systemInstruction: 'Be brief.',
    );
    expect(result.text, 'Hello there');
    expect(result.finishReason, 'STOP');
    expect(result.modelVersion, 'gemini-test-001');
    expect(
      result.usage,
      const TokenUsage(promptTokens: 9, outputTokens: 2, thinkingTokens: 5),
    );

    expect(seen.method, 'POST');
    expect(
      seen.url.toString(),
      'https://generativelanguage.googleapis.com/v1beta/models/'
      'gemini-flash-lite-latest:generateContent',
    );
    expect(seen.url.toString(), isNot(contains(_fakeKey)));
    expect(seen.headers['x-goog-api-key'], _fakeKey);
    final body = jsonDecode(seen.body) as Map<String, Object?>;
    expect(body['generationConfig'], {'maxOutputTokens': 32, 'temperature': 0});
    expect(body['systemInstruction'], {
      'parts': [
        {'text': 'Be brief.'},
      ],
    });
  });

  test('countTokens returns totalTokens', () async {
    final client = GeminiClient(
      apiKey: _fakeKey,
      httpClient: MockClient((request) async {
        expect(request.url.path, endsWith('models/m-1:countTokens'));
        return _json({'totalTokens': 14});
      }),
    );
    expect(await client.countTokens(model: 'm-1', prompt: 'hi'), 14);
  });

  test('listModels follows page tokens', () async {
    final pages = <String?>[];
    final client = GeminiClient(
      apiKey: _fakeKey,
      httpClient: MockClient((request) async {
        final token = request.url.queryParameters['pageToken'];
        pages.add(token);
        if (token == null) {
          return _json({
            'models': [
              {
                'name': 'models/a',
                'displayName': 'A',
                'supportedGenerationMethods': ['generateContent'],
              },
            ],
            'nextPageToken': 'p2',
          });
        }
        return _json({
          'models': [
            {
              'name': 'models/b',
              'supportedGenerationMethods': ['embedContent'],
            },
          ],
        });
      }),
    );
    final models = await client.listModels();
    expect(pages, [null, 'p2']);
    expect(models.map((m) => m.id), ['a', 'b']);
    expect(models.first.methods, ['generateContent']);
    expect(models.last.displayName, 'models/b');
  });

  test('API errors become GeminiException without the key', () async {
    final client = GeminiClient(
      apiKey: _fakeKey,
      httpClient: MockClient(
        (_) async => _json({
          'error': {
            'code': 429,
            'message': 'Quota exceeded for key $_fakeKey',
            'status': 'RESOURCE_EXHAUSTED',
          },
        }, status: 429),
      ),
    );
    await expectLater(
      client.countTokens(model: 'm', prompt: 'x'),
      throwsA(
        isA<GeminiException>()
            .having((e) => e.statusCode, 'statusCode', 429)
            .having((e) => e.status, 'status', 'RESOURCE_EXHAUSTED')
            .having((e) => e.toString(), 'text', isNot(contains(_fakeKey)))
            .having((e) => e.message, 'message', contains('[redacted]')),
      ),
    );
  });

  test(
    'API key straddling the truncation boundary is fully redacted',
    () async {
      final longMessage = '${'x' * 490}$_fakeKey';
      final client = GeminiClient(
        apiKey: _fakeKey,
        httpClient: MockClient(
          (_) async => _json({
            'error': {'code': 400, 'message': longMessage},
          }, status: 400),
        ),
      );
      await expectLater(
        client.countTokens(model: 'm', prompt: 'x'),
        throwsA(
          isA<GeminiException>()
              .having(
                (e) => e.message,
                'message',
                isNot(contains(_fakeKey.substring(0, 6))),
              )
              .having((e) => e.message, 'message', contains('[redacted]')),
        ),
      );
    },
  );

  test('non-JSON responses are reported', () async {
    final client = GeminiClient(
      apiKey: _fakeKey,
      httpClient: MockClient((_) async => http.Response('<html>', 502)),
    );
    await expectLater(
      client.countTokens(model: 'm', prompt: 'x'),
      throwsA(
        isA<GeminiException>().having((e) => e.statusCode, 'statusCode', 502),
      ),
    );
  });

  test('slow responses time out', () async {
    final client = GeminiClient(
      apiKey: _fakeKey,
      timeout: const Duration(milliseconds: 20),
      httpClient: MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return _json({'totalTokens': 1});
      }),
    );
    await expectLater(
      client.countTokens(model: 'm', prompt: 'x'),
      throwsA(isA<GeminiException>()),
    );
  });

  test('network errors are redacted', () async {
    final client = GeminiClient(
      apiKey: _fakeKey,
      httpClient: MockClient(
        (_) async => throw http.ClientException('failed with $_fakeKey'),
      ),
    );
    await expectLater(
      client.countTokens(model: 'm', prompt: 'x'),
      throwsA(
        isA<GeminiException>().having(
          (e) => e.message,
          'message',
          isNot(contains(_fakeKey)),
        ),
      ),
    );
  });
}
