import 'dart:convert';

import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

final _fakeKey =
    'test'
    '-key-'
    'not-real';

http.Response _json(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, Object?> _reply(String text, {String? key, int prompt = 10}) => {
  if (key != null) 'metadata': {'key': key},
  'response': {
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': 'thinking', 'thought': true},
            {'text': text},
          ],
        },
        'finishReason': 'STOP',
      },
    ],
    'usageMetadata': {
      'promptTokenCount': prompt,
      'candidatesTokenCount': 5,
      'thoughtsTokenCount': 2,
    },
    'modelVersion': 'gemini-test-001',
  },
};

void main() {
  group('GenerateRequest', () {
    test('asks for JSON with a schema and a thinking level', () {
      final request = GenerateRequest(
        prompt: 'Read this.',
        systemInstruction: 'Be careful.',
        maxOutputTokens: 900,
        responseJsonSchema: const {'type': 'object'},
        thinkingLevel: ThinkingLevel.low,
      );
      expect(request.toJson(), {
        'systemInstruction': {
          'parts': [
            {'text': 'Be careful.'},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': 'Read this.'},
            ],
          },
        ],
        'generationConfig': {
          'maxOutputTokens': 900,
          'responseMimeType': 'application/json',
          'responseSchema': {'type': 'OBJECT'},
          'thinkingConfig': {'thinkingLevel': 'LOW'},
        },
      });
    });

    test(
      'toResponseSchema converts nested objects, arrays, enums and nullables',
      () {
        final converted = toResponseSchema({
          r'$schema': 'https://json-schema.org/draft/2020-12/schema',
          'type': 'object',
          'properties': {
            'stage': {
              'type': 'string',
              'enum': ['phase3_trial', 'phase2_trial'],
            },
            'note': {
              'type': ['string', 'null'],
            },
            'glossary': {
              'type': 'array',
              'items': {
                'type': 'object',
                'properties': {
                  'term': {'type': 'string'},
                  'definition': {'type': 'string'},
                },
                'required': ['term', 'definition'],
                'additionalProperties': false,
              },
            },
            'self_scores': {
              'type': 'object',
              'properties': {
                'evidence_stage': {
                  'type': 'integer',
                  'minimum': 0,
                  'maximum': 25,
                },
                'clarity': {'type': 'integer', 'minimum': 0, 'maximum': 25},
              },
              'required': ['evidence_stage', 'clarity'],
              'additionalProperties': false,
            },
          },
          'required': ['stage', 'glossary', 'self_scores'],
          'additionalProperties': false,
        });
        expect(converted.containsKey(r'$schema'), isFalse);
        expect(converted.containsKey('additionalProperties'), isFalse);
        expect(converted['type'], 'OBJECT');
        expect(converted['propertyOrdering'], [
          'stage',
          'note',
          'glossary',
          'self_scores',
        ]);
        final props = converted['properties']! as Map<String, Object?>;
        expect(props['note'], {'type': 'STRING', 'nullable': true});
        final scores = props['self_scores']! as Map<String, Object?>;
        expect(scores.containsKey('additionalProperties'), isFalse);
        expect(scores['type'], 'OBJECT');
        expect(scores['propertyOrdering'], ['evidence_stage', 'clarity']);
        final scoreProps = scores['properties']! as Map<String, Object?>;
        expect(scoreProps['evidence_stage'], {
          'type': 'INTEGER',
          'minimum': 0,
          'maximum': 25,
        });
      },
    );

    test('leaves temperature out unless set', () {
      final plain = GenerateRequest(prompt: 'x').toJson();
      expect(plain['generationConfig'], {'maxOutputTokens': 256});
      final warm = GenerateRequest(prompt: 'x', temperature: 0).toJson();
      expect(
        (warm['generationConfig']! as Map<String, Object?>)['temperature'],
        0,
      );
    });

    test('estimates input tokens on the high side', () {
      final request = GenerateRequest(prompt: 'a' * 3000);
      expect(request.estimatedInputTokens, greaterThanOrEqualTo(1000));
    });

    test('refuses an empty prompt or no output', () {
      expect(() => GenerateRequest(prompt: ''), throwsArgumentError);
      expect(
        () => GenerateRequest(prompt: 'x', maxOutputTokens: 0),
        throwsArgumentError,
      );
    });
  });

  group('parseGenerateResponse', () {
    test('notes a blocked prompt', () {
      final result = parseGenerateResponse({
        'promptFeedback': {'blockReason': 'SAFETY'},
      });
      expect(result.blockReason, 'SAFETY');
      expect(result.completed, isFalse);
    });

    test('is complete only on STOP with text', () {
      final ok = parseGenerateResponse(
        _reply('{}')['response']! as Map<String, Object?>,
      );
      expect(ok.completed, isTrue);
      expect(ok.text, '{}');
      expect(ok.usage.billedOutputTokens, 7);
    });
  });

  group('BatchState', () {
    test('reads both naming styles', () {
      expect(BatchState.parse('BATCH_STATE_SUCCEEDED'), BatchState.succeeded);
      expect(BatchState.parse('JOB_STATE_SUCCEEDED'), BatchState.succeeded);
      expect(BatchState.parse('JOB_STATE_RUNNING'), BatchState.running);
      expect(BatchState.parse('BATCH_STATE_EXPIRED').finished, isTrue);
      expect(BatchState.parse('BATCH_STATE_PENDING').finished, isFalse);
      expect(BatchState.parse(null), BatchState.unknown);
    });
  });

  group('BatchJob.fromOperation', () {
    test('reads nested inlined responses by key', () {
      final job = BatchJob.fromOperation({
        'name': 'batches/abc123',
        'metadata': {'state': 'BATCH_STATE_SUCCEEDED'},
        'done': true,
        'response': {
          'inlinedResponses': {
            'inlinedResponses': [
              _reply('two', key: 'b'),
              _reply('one', key: 'a'),
              {
                'metadata': {'key': 'c'},
                'error': {'code': 3, 'message': 'Invalid schema'},
              },
            ],
          },
        },
      });
      expect(job.state, BatchState.succeeded);
      final byKey = {for (final item in job.items) item.key: item};
      expect(byKey['a']!.result!.text, 'one');
      expect(byKey['b']!.result!.text, 'two');
      expect(byKey['b']!.result!.modelVersion, 'gemini-test-001');
      expect(byKey['c']!.error, 'Invalid schema');
    });

    test('falls back to request order when keys are missing', () {
      final job = BatchJob.fromOperation(
        {
          'name': 'batches/abc123',
          'metadata': {
            'state': 'JOB_STATE_SUCCEEDED',
            'output': {
              'inlinedResponses': [_reply('first'), _reply('second')],
            },
          },
        },
        keysInOrder: ['x', 'y'],
      );
      expect(job.items.map((i) => (i.key, i.result!.text)), [
        ('x', 'first'),
        ('y', 'second'),
      ]);
    });

    test('reports a failed job', () {
      final job = BatchJob.fromOperation({
        'name': 'batches/abc123',
        'metadata': {'state': 'BATCH_STATE_FAILED'},
        'error': {'message': 'Quota'},
      });
      expect(job.state, BatchState.failed);
      expect(job.error, 'Quota');
      expect(job.items, isEmpty);
    });

    test('refuses an operation without a batch name', () {
      expect(
        () => BatchJob.fromOperation({'name': 'operations/x'}),
        throwsFormatException,
      );
    });
  });

  group('GeminiClient batches', () {
    test('creates a batch with keyed requests', () async {
      late http.Request seen;
      final client = GeminiClient(
        apiKey: _fakeKey,
        httpClient: MockClient((request) async {
          seen = request;
          return _json({
            'name': 'batches/job1',
            'metadata': {'state': 'BATCH_STATE_PENDING'},
          });
        }),
      );
      final job = await client.createBatch(
        model: 'gemini-test',
        displayName: 'chairside-triage',
        requests: {
          'cand-1': GenerateRequest(prompt: 'one'),
          'cand-2': GenerateRequest(prompt: 'two'),
        },
      );
      expect(job.name, 'batches/job1');
      expect(job.state, BatchState.pending);
      expect(
        seen.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/'
        'gemini-test:batchGenerateContent',
      );
      expect(seen.url.queryParameters, isEmpty);
      expect(seen.headers['x-goog-api-key'], _fakeKey);
      final body = jsonDecode(seen.body) as Map<String, Object?>;
      final batch = body['batch']! as Map<String, Object?>;
      expect(batch['displayName'], 'chairside-triage');
      final requests =
          ((batch['inputConfig']! as Map<String, Object?>)['requests']!
                  as Map<String, Object?>)['requests']!
              as List<Object?>;
      expect(requests, hasLength(2));
      expect((requests.first! as Map<String, Object?>)['metadata'], {
        'key': 'cand-1',
      });
    });

    test('refuses empty, oversized or badly keyed batches', () async {
      final client = GeminiClient(
        apiKey: _fakeKey,
        httpClient: MockClient((_) async => _json({})),
      );
      await expectLater(
        client.createBatch(model: 'm', displayName: 'x', requests: {}),
        throwsArgumentError,
      );
      await expectLater(
        client.createBatch(
          model: 'm',
          displayName: 'x',
          requests: {'': GenerateRequest(prompt: 'x')},
        ),
        throwsArgumentError,
      );
      await expectLater(
        client.createBatch(
          model: 'm',
          displayName: 'x',
          requests: {
            'big': GenerateRequest(
              prompt: 'x' * (GeminiClient.maxInlineBatchBytes + 1),
            ),
          },
        ),
        throwsArgumentError,
      );
    });

    test('reads and cancels a batch by name only', () async {
      final seen = <String>[];
      final client = GeminiClient(
        apiKey: _fakeKey,
        httpClient: MockClient((request) async {
          seen.add('${request.method} ${request.url}');
          return _json({
            'name': 'batches/job1',
            'metadata': {'state': 'BATCH_STATE_RUNNING'},
          });
        }),
      );
      final job = await client.getBatch('batches/job1');
      expect(job.state, BatchState.running);
      await client.cancelBatch('batches/job1');
      expect(seen, [
        'GET https://generativelanguage.googleapis.com/v1beta/batches/job1',
        'POST https://generativelanguage.googleapis.com/v1beta/batches/job1:cancel',
      ]);
      expect(() => client.getBatch('../models'), throwsArgumentError);
      expect(() => client.cancelBatch('batches/a/b'), throwsArgumentError);
    });
  });
}
