import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';
import '../support/repository.dart';

const _key = 'gemini-test-key-0123456789';

Map<String, Object?> _answer(
  String text, {
  String status = 'completed',
  Map<String, Object?>? usage = const {
    'total_input_tokens': 1000,
    'total_output_tokens': 100,
    'total_thought_tokens': 100,
    'total_tokens': 1200,
  },
}) => {
  'status': status,
  'steps': [
    {
      'type': 'thought',
      'content': [
        {'type': 'text', 'text': 'Thinking.'},
      ],
    },
    {
      'type': 'model_output',
      'content': [
        {'type': 'text', 'text': text.substring(0, text.length ~/ 2)},
        {'type': 'text', 'text': text.substring(text.length ~/ 2)},
      ],
    },
  ],
  'usage': ?usage,
};

void main() {
  final models = AiModels.parse(
    File('${repositoryRoot()}/config/ai_models.json').readAsStringSync(),
  );
  const prompt = PromptContract(
    name: 'draft.v1',
    text: 'Write a card.',
    schema: {'type': 'object'},
  );

  late FakeD1 database;
  late List<http.Request> sent;
  late List<Duration> waits;
  late Duration clock;
  setUp(() {
    database = FakeD1();
    sent = [];
    waits = [];
    clock = Duration.zero;
  });
  tearDown(() => database.close());

  GeminiHelium gemini(FutureOr<http.Response> Function(http.Request) answer) =>
      GeminiHelium(
        apiKey: _key,
        client: MockClient((request) async {
          sent.add(request);
          return answer(request);
        }),
        guard: SpendBudgetGuard(
          ledger: SpendLedger(database.client()),
          caps: models.caps,
          runId: 'run-1',
          now: () => DateTime.utc(2027, 1, 15, 8, 20),
        ),
        elapsed: () => clock,
        wait: (duration) async {
          waits.add(duration);
          clock += duration;
        },
      );

  http.Response json(Object? body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  Future<JsonObject> ask(GeminiHelium gemini) => gemini.ask(
    role: models.draft,
    stage: 'draft',
    prompt: prompt,
    input: '<untrusted_candidate_data>\n</untrusted_candidate_data>',
    read: (json) => json,
  );

  Map<String, Object?> ledgerRow() =>
      database.rows('SELECT * FROM ai_spend_ledger').single;

  test('sends exactly the request in the contract', () async {
    await ask(gemini((_) => json(_answer('{"a": 1}'))));
    final request = sent.single;
    expect(request.method, 'POST');
    expect('${request.url}', geminiInteractionsUrl);
    expect(request.headers['x-goog-api-key'], _key);
    expect(request.headers['content-type'], startsWith('application/json'));
    expect(jsonDecode(request.body), {
      'model': 'gemini-helium',
      'store': false,
      'system_instruction': 'Write a card.',
      'input': '<untrusted_candidate_data>\n</untrusted_candidate_data>',
      'generation_config': {
        'thinking_level': 'medium',
        'max_output_tokens': 2400,
      },
      'response_format': {
        'type': 'text',
        'mime_type': 'application/json',
        'schema': {'type': 'object'},
      },
    });
  });

  test('reads the last output step and records the real cost', () async {
    final answer = await ask(gemini((_) => json(_answer('{"a": "one two"}'))));
    expect(answer.text('a'), 'one two');
    expect(ledgerRow(), containsPair('cost_micro_usd', 3000));
    expect(ledgerRow(), containsPair('status', 'completed'));
    expect(ledgerRow(), containsPair('store_flag', 0));
  });

  test('starts at most one request every 4.2 seconds', () async {
    final it = gemini((_) => json(_answer('{}')));
    await ask(it);
    clock += const Duration(seconds: 1);
    await ask(it);
    clock += const Duration(seconds: 9);
    await ask(it);
    expect(waits, [const Duration(milliseconds: 3200)]);
  });

  test('sends nothing when the budget is used up', () async {
    database.execute(
      'INSERT INTO ai_spend_ledger (utc_month, utc_day, run_id, provider, '
      'stage, model_id, thinking_level, store_flag, input_tokens, '
      'output_tokens, thought_tokens, billable_output_tokens, cost_micro_usd, '
      "status, created_at) VALUES ('2027-01', '2027-01-15', 'x', 'x', 'x', "
      "'x', 'x', 0, 0, 0, 0, 0, 750000, 'completed', 'x')",
    );
    await expectLater(
      ask(gemini((_) => json(_answer('{}')))),
      throwsA(isA<BudgetStopException>()),
    );
    expect(sent, isEmpty);
  });

  test('sends nothing when the database is down', () async {
    database.isDown = true;
    await expectLater(
      ask(gemini((_) => json(_answer('{}')))),
      throwsA(isA<CloudflareException>()),
    );
    expect(sent, isEmpty);
  });

  test('never sends a request that breaks the contract', () async {
    final it = gemini((_) => json(_answer('{}')));
    await expectLater(
      it.ask(
        role: GeminiRole(
          modelId: 'gemini-helium',
          thinkingLevel: 'high',
          maxOutputTokens: 2400,
          dailyCallCap: 13,
          pricing: models.draft.pricing,
        ),
        stage: 'draft',
        prompt: prompt,
        input: '',
        read: (json) => json,
      ),
      throwsA(isA<StateError>()),
    );
    expect(sent, isEmpty);
    expect(ledgerRow()['cost_micro_usd'], 0);
  });

  group('refuses', () {
    Future<void> refuses(
      FutureOr<http.Response> Function(http.Request) answer, {
      required String message,
      required Matcher cost,
      required String status,
    }) async {
      await expectLater(
        ask(gemini(answer)),
        throwsA(
          isA<AiAnswerException>().having(
            (error) => '$error',
            'message',
            message,
          ),
        ),
      );
      expect(sent, hasLength(1), reason: 'a paid call is never repeated');
      expect(ledgerRow()['cost_micro_usd'], cost);
      expect(ledgerRow()['status'], status);
    }

    final worstCase = greaterThan(18000);

    test(
      'an answer that was cut off, and still counts it',
      () => refuses(
        (_) => json(_answer('{"a": 1}', status: 'incomplete')),
        message: 'Gemini stopped early (incomplete).',
        cost: equals(3000),
        status: 'incomplete',
      ),
    );

    test(
      'an answer that is not JSON',
      () => refuses(
        (_) => json(_answer('Sorry, no.')),
        message: 'Gemini gave an answer in an unknown shape.',
        cost: equals(3000),
        status: 'completed',
      ),
    );

    test(
      'an answer that is not an object',
      () => refuses(
        (_) => json(_answer('[1, 2]')),
        message: 'Gemini gave an answer in an unknown shape.',
        cost: equals(3000),
        status: 'completed',
      ),
    );

    test(
      'a reply without a usage report, at its worst case',
      () => refuses(
        (_) => json({'status': 'completed', 'steps': <Object?>[]}),
        message: 'Gemini gave an answer in an unknown shape.',
        cost: worstCase,
        status: 'completed',
      ),
    );

    // Google may quote the request in its message, so only the code is kept.
    test(
      'a refused request, which costs nothing',
      () => refuses(
        (_) => json([
          {
            'error': {
              'code': 429,
              'status': 'RESOURCE_EXHAUSTED',
              'message': 'Too much: <text>Words of an abstract</text> $_key',
            },
          },
        ], 429),
        message: 'Gemini refused the request (HTTP 429, RESOURCE_EXHAUSTED).',
        cost: equals(0),
        status: 'api_error',
      ),
    );

    test(
      'a refused request with a code that is not a plain word',
      () => refuses(
        (_) => json({
          'error': {'code': 'Words of an abstract', 'message': 'x'},
        }, 400),
        message: 'Gemini refused the request (HTTP 400).',
        cost: equals(0),
        status: 'api_error',
      ),
    );

    test('an answer that the caller cannot use', () async {
      await expectLater(
        gemini((_) => json(_answer('{"a": 1}'))).ask(
          role: models.draft,
          stage: 'draft',
          prompt: prompt,
          input: '',
          read: (json) => json.text('b'),
        ),
        throwsA(
          isA<AiAnswerException>()
              .having((error) => error.isOutage, 'isOutage', isFalse)
              .having(
                (error) => '$error',
                'message',
                'Gemini gave an answer in an unknown shape.',
              ),
        ),
      );
    });

    test(
      'a server error, which may have been billed',
      () => refuses(
        (_) => http.Response('oops', 503),
        message: 'Gemini refused the request (HTTP 503).',
        cost: worstCase,
        status: 'api_error',
      ),
    );

    test(
      'a broken connection, which may have been billed',
      () => refuses(
        (_) => throw http.ClientException('reset by $_key'),
        message: 'The connection to generativelanguage.googleapis.com failed.',
        cost: worstCase,
        status: 'api_error',
      ),
    );
  });
}
