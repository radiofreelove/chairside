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

  test('applies multiple schemas in order in one request', () async {
    await applySchemas(database.client(), const [
      '-- first file\n'
          'CREATE TABLE first_t (id INTEGER PRIMARY KEY);\n'
          'INSERT INTO first_t (id) VALUES (1);',
      '-- second file\n'
          'CREATE INDEX idx_first_t ON first_t (id);\n'
          'INSERT INTO first_t (id) VALUES (2);',
    ]);
    expect(database.requests, 1);
    expect(database.statements, [
      'CREATE TABLE first_t (id INTEGER PRIMARY KEY)',
      'INSERT INTO first_t (id) VALUES (1)',
      'CREATE INDEX idx_first_t ON first_t (id)',
      'INSERT INTO first_t (id) VALUES (2)',
    ]);
    expect(database.rows('SELECT id FROM first_t ORDER BY id'), [
      {'id': 1},
      {'id': 2},
    ]);
  });

  test('says what failed without the values', () async {
    await expectLater(
      database.client().run('SELEKT ?', ['a private abstract']),
      throwsA(
        isA<CloudflareException>().having(
          (error) => '$error',
          'message',
          // The database's own words can repeat what it was sent.
          'Cloudflare could not use the database (HTTP 400). Code 7500.',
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
