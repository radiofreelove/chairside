import 'dart:convert';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/fake_d1.dart';

void main() {
  late FakeD1 database;
  setUp(() {
    database = FakeD1(schema: false)
      ..execute('CREATE TABLE t (id INTEGER PRIMARY KEY, word TEXT NOT NULL)');
  });
  tearDown(() => database.close());

  test('runs a statement and gives its rows', () async {
    final client = database.client();
    await client.run('INSERT INTO t (id, word) VALUES (?, ?)', [7, 'seven']);
    final rows = await client.run('SELECT id, word FROM t WHERE id = ?', [7]);
    expect(rows, [
      {'id': 7, 'word': 'seven'},
    ]);
  });

  test('runs several statements in one request', () async {
    final results = await database.client().batch([
      const Sql('INSERT INTO t (word) VALUES (?) RETURNING id', ['a']),
      const Sql('SELECT word FROM t'),
    ]);
    expect(database.requests, 1);
    expect(results, [
      [
        {'id': 1},
      ],
      [
        {'word': 'a'},
      ],
    ]);
  });

  test('does nothing at all when one statement fails', () async {
    await expectLater(
      database.client().batch([
        const Sql('INSERT INTO t (word) VALUES (?)', ['a']),
        const Sql('INSERT INTO t (word) VALUES (NULL)'),
      ]),
      throwsA(isA<CloudflareException>()),
    );
    expect(database.rows('SELECT * FROM t'), isEmpty);
  });

  test('sends nothing for an empty batch', () async {
    expect(await database.client().batch([]), isEmpty);
    expect(database.requests, 0);
  });

  test('says what failed without the values', () async {
    await expectLater(
      database.client().run('SELEKT ?', ['a private abstract']),
      throwsA(
        isA<CloudflareException>().having(
          (error) => '$error',
          'message',
          allOf(
            startsWith('Cloudflare could not use the database (HTTP 400).'),
            isNot(contains('a private abstract')),
          ),
        ),
      ),
    );
  });

  group('an answer in another shape is an error', () {
    for (final (name, result) in [
      ('no list', {'results': <Object?>[]}),
      ('too few results', <Object?>[]),
      (
        'a failed statement',
        [
          {'success': false, 'results': <Object?>[]},
        ],
      ),
      (
        'no rows',
        [
          {'success': true},
        ],
      ),
      (
        'rows that are not objects',
        [
          {
            'success': true,
            'results': [1],
          },
        ],
      ),
    ]) {
      test(name, () async {
        final client = D1Client(
          CloudflareApi(
            accountId: testAccount,
            apiToken: testToken,
            client: MockClient(
              (_) async => http.Response(
                jsonEncode({'success': true, 'result': result}),
                200,
              ),
            ),
          ),
          databaseId: testDatabase,
        );
        await expectLater(
          client.run('SELECT 1'),
          throwsA(
            isA<CloudflareException>().having(
              (error) => '$error',
              'message',
              'The database gave an answer in an unknown shape.',
            ),
          ),
        );
      });
    }
  });
}
