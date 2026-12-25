import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/repository.dart';

void main() {
  final models = AiModels.parse(
    File('${repositoryRoot()}/config/ai_models.json').readAsStringSync(),
  );
  const prompt = PromptContract(
    name: 'audit.v1',
    text: 'Check the card.',
    schema: {
      'type': 'object',
      'properties': {
        'pass': {'type': 'boolean'},
      },
    },
  );
  const usage = {'prompt_tokens': 1000, 'completion_tokens': 100};

  late FakeD1 database;
  late List<http.Request> sent;
  setUp(() {
    database = FakeD1();
    sent = [];
  });
  tearDown(() => database.close());

  http.Response result(Object? result, {int status = 200}) =>
      http.Response.bytes(
        utf8.encode(jsonEncode({'success': true, 'result': result})),
        status,
      );

  http.Response refusal(int status) => http.Response(
    jsonEncode({
      'success': false,
      'errors': [
        {'code': 5028, 'message': 'Bad input: Words of an abstract'},
      ],
    }),
    status,
  );

  WorkersAi workers(FutureOr<http.Response> Function(int call) answer) =>
      WorkersAi(
        api: CloudflareApi(
          accountId: testAccount,
          apiToken: testToken,
          client: MockClient((request) async {
            sent.add(request);
            return answer(sent.length);
          }),
          wait: (_) async {},
        ),
        guard: NeuronBudgetGuard(
          ledger: SpendLedger(database.client()),
          caps: models.neurons,
          runId: 'run-1',
          now: () => DateTime.utc(2027, 1, 15, 8, 20),
        ),
      );

  Future<({String modelId, bool value})> ask(
    WorkersAi workers, {
    AuditorRole? role,
  }) => workers.ask(
    role: role ?? models.quoteAuditor,
    prompt: prompt,
    input: 'The card.',
    read: (json) => json.flag('pass'),
  );

  Map<String, Object?> body(int call) =>
      jsonDecode(sent[call].body) as Map<String, Object?>;

  const messages = [
    {'role': 'system', 'content': 'Check the card.'},
    {'role': 'user', 'content': 'The card.'},
  ];

  test('asks Llama for JSON with a response format', () async {
    final answer = await ask(
      workers((_) => result({'response': '{"pass": true}', 'usage': usage})),
    );
    expect(answer, (
      modelId: models.quoteAuditor.models.first.modelId,
      value: true,
    ));
    expect(
      sent.single.url.path,
      '/client/v4/accounts/$testAccount/ai/run/'
      '@cf/meta/llama-4-scout-17b-16e-instruct',
    );
    expect(body(0), {
      'messages': messages,
      'temperature': 0,
      'max_tokens': 2400,
      'response_format': {'type': 'json_schema', 'json_schema': prompt.schema},
    });
  });

  test('asks Mistral for JSON with a guide', () async {
    await ask(
      workers((_) => result({'response': '{"pass": true}', 'usage': usage})),
      role: models.editorialAuditor,
    );
    expect(body(0), {
      'messages': messages,
      'temperature': 0,
      'max_tokens': 1200,
      'guided_json': prompt.schema,
    });
  });

  test('asks the OpenAI model the way chat completions are asked', () async {
    final answer = await ask(
      workers(
        (call) => call == 1
            ? refusal(410)
            : result({
                'choices': [
                  {
                    'message': {'content': '{"pass": true}'},
                  },
                ],
                'usage': usage,
              }),
      ),
      role: models.editorialAuditor,
    );
    expect(answer.modelId, '@cf/openai/gpt-oss-20b');
    expect(body(1), {
      'messages': messages,
      'temperature': 0,
      'max_tokens': 1200,
      'reasoning_effort': 'low',
      'response_format': {
        'type': 'json_schema',
        'json_schema': {
          'name': 'audit',
          'schema': prompt.schema,
          'strict': true,
        },
      },
    });
  });

  group('reads an answer', () {
    for (final (name, answer) in <(String, Object?)>[
      ('as text', {'response': '{"pass": true}', 'usage': usage}),
      (
        'as an object',
        {
          'response': {'pass': true},
          'usage': usage,
        },
      ),
      (
        'inside a code block',
        {'response': '```json\n{"pass": true}\n```\n', 'usage': usage},
      ),
      (
        'from a list of outputs',
        {
          'output': [
            {'type': 'reasoning', 'content': <Object?>[]},
            {
              'type': 'message',
              'content': [
                {'type': 'output_text', 'text': '{"pass": true}'},
              ],
            },
          ],
          'usage': {'input_tokens': 1000, 'output_tokens': 100},
        },
      ),
    ]) {
      test(name, () async {
        expect((await ask(workers((_) => result(answer)))).value, isTrue);
        expect(sent, hasLength(1));
        expect(database.rows('SELECT neurons_used FROM neuron_ledger').single, {
          'neurons_used': ((1000 * 24545 + 100 * 77273) / 1e6).ceil(),
        });
      });
    }
  });

  group('asks the second model once', () {
    for (final (name, first) in <(String, http.Response)>[
      ('after an unreadable answer', result({'response': 'Looks fine.'})),
      ('after an empty answer', result({'response': ''})),
      ('after the wrong fields', result({'response': '{"ok": true}'})),
      ('after a refusal', refusal(400)),
      ('after an outage', http.Response('oops', 500)),
    ]) {
      test(name, () async {
        final answer = await ask(
          workers(
            (call) => call == 1
                ? first
                : result({'response': '{"pass": false}', 'usage': usage}),
          ),
        );
        expect(answer, (
          modelId: '@cf/meta/llama-3.3-70b-instruct-fp8-fast',
          value: false,
        ));
        expect(sent, hasLength(2));
      });
    }
  });

  test('two unreadable answers are a failed audit', () async {
    await expectLater(
      ask(workers((_) => result({'response': 'Looks fine.'}))),
      throwsA(
        isA<AiAnswerException>()
            .having((error) => error.isOutage, 'isOutage', isFalse)
            .having(
              (error) => '$error',
              'message',
              'The auditor gave no readable answer.',
            ),
      ),
    );
    expect(sent, hasLength(2));
  });

  test('an outage of either model leaves the question open', () async {
    for (final outageAt in [1, 2]) {
      sent.clear();
      await expectLater(
        ask(
          workers(
            (call) => call == outageAt
                ? http.Response('oops', 503)
                : result({'response': 'Looks fine.'}),
          ),
        ),
        throwsA(
          isA<AiAnswerException>().having(
            (error) => error.isOutage,
            'isOutage',
            isTrue,
          ),
        ),
      );
      expect(sent, hasLength(2));
    }
  });

  test('an error message never repeats what Cloudflare said', () async {
    for (final (answer, message) in [
      (
        (int _) => refusal(410),
        'An auditor could not be reached (HTTP 410, code 5028).',
      ),
      (
        (int _) => throw http.ClientException('reset'),
        'An auditor could not be reached (no answer).',
      ),
    ]) {
      await expectLater(
        ask(workers(answer)),
        throwsA(
          isA<AiAnswerException>().having(
            (error) => '$error',
            'message',
            message,
          ),
        ),
      );
    }
  });

  test('a refused call uses no Neurons, an outage counts in full', () async {
    await ask(
      workers(
        (call) => call == 1
            ? refusal(400)
            : result({'response': '{"pass": true}', 'usage': usage}),
      ),
    );
    final rows = database.rows('SELECT neurons_used FROM neuron_ledger');
    expect(rows.first, {'neurons_used': 0});
    expect(rows, hasLength(2));
  });

  test('sends nothing over the budget', () async {
    database.execute(
      'INSERT INTO neuron_ledger (utc_day, run_id, stage, model_id, '
      'input_tokens, output_tokens, neurons_used, created_at) '
      "VALUES ('2027-01-15', 'x', 'x', 'x', 0, 0, 8000, 'x')",
    );
    await expectLater(
      ask(workers((_) => result({'response': '{"pass": true}'}))),
      throwsA(isA<NeuronStopException>()),
    );
    expect(sent, isEmpty);
  });
}
