import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:chairside_engine/chairside_engine.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import 'repository.dart';

const testAccount = 'account-1';
const testDatabase = 'database-1';
const testToken = 'cf-test-token-0123456789';

/// Cloudflare D1, played by SQLite on this machine.
///
/// It answers the REST query endpoint with D1's own shape and limits, so a
/// test runs the same SQL that the real database gets.
final class FakeD1 {
  /// Opens an empty database, or one that already has the committed [schema].
  FakeD1({bool schema = true}) : _database = _open() {
    _database.execute('PRAGMA foreign_keys = ON');
    if (schema) _database.execute(committedSchema());
  }

  static Database _open() {
    if (Platform.isLinux) {
      open.overrideFor(
        OperatingSystem.linux,
        () => DynamicLibrary.open('libsqlite3.so.0'),
      );
    }
    return sqlite3.openInMemory();
  }

  final Database _database;

  /// The address that queries are sent to.
  static const path =
      '/client/v4/accounts/$testAccount/d1/database/$testDatabase/query';

  /// Set this to make the next queries fail the way an outage would.
  bool isDown = false;

  /// Every statement that arrived, in order.
  final List<String> statements = [];

  /// Every statement and its bound parameters that arrived, in order.
  final List<({String sql, List<Object?> values})> calls = [];

  /// How many requests arrived.
  int requests = 0;

  /// The rows that [sql] finds, for a test to look at.
  List<Map<String, Object?>> rows(
    String sql, [
    List<Object?> values = const [],
  ]) => [
    for (final row in _database.select(sql, values)) {...row},
  ];

  /// The SQLite `EXPLAIN QUERY PLAN` detail lines for [sql].
  List<String> queryPlan(String sql, [List<Object?> values = const []]) => [
    for (final row in _database.select('EXPLAIN QUERY PLAN $sql', values))
      row['detail']! as String,
  ];

  /// Runs [sql], for a test to set something up.
  void execute(String sql, [List<Object?> values = const []]) =>
      _database.execute(sql, values);

  /// Closes the database.
  void close() => _database.dispose();

  /// A client for this database.
  D1Client client() => D1Client(
    CloudflareApi(
      accountId: testAccount,
      apiToken: testToken,
      client: MockClient(answer),
      wait: (_) async {},
    ),
    databaseId: testDatabase,
  );

  /// Answers one request.
  Future<http.Response> answer(http.Request request) async {
    requests++;
    if (isDown) return _reply(503, {'success': false, 'errors': <Object?>[]});
    if (request.method != 'POST' || request.url.path != path) {
      throw StateError('Not a database query: ${request.url}');
    }
    if (request.headers['Authorization'] != 'Bearer $testToken') {
      return _error(401, 10000, 'Authentication error');
    }
    final body = jsonDecode(request.body) as Map<String, Object?>;
    final batch = body['batch']! as List<Object?>;
    final results = <Object?>[];
    _database.execute('BEGIN');
    try {
      for (final item in batch.cast<Map<String, Object?>>()) {
        results.add(_run(item['sql']! as String, item['params']!));
      }
      _database.execute('COMMIT');
    } on SqliteException catch (error) {
      _database.execute('ROLLBACK');
      return _error(400, 7500, '${error.message}: SQLITE_ERROR');
    }
    return _reply(200, {
      'success': true,
      'errors': <Object?>[],
      'result': results,
    });
  }

  Map<String, Object?> _run(String sql, Object params) {
    final values = params as List<Object?>;
    if (utf8.encode(sql).length > 100000) {
      throw StateError('D1 takes at most 100,000 bytes of SQL.');
    }
    if (values.length > 100) {
      throw StateError('D1 takes at most 100 values for one statement.');
    }
    if (values.any((value) => value is bool)) {
      throw StateError('SQLite has no true and false.');
    }
    statements.add(sql);
    // Cloudflare D1 parses JSON parameters in JavaScript and binds numbers as
    // SQLite REAL values.
    final bound = [
      for (final value in values)
        if (value is num) value.toDouble() else value,
    ];
    calls.add((sql: sql, values: bound));
    final rows = _database.select(sql, bound);
    return {
      'success': true,
      'results': [
        for (final row in rows) {...row},
      ],
      'meta': {
        'changes': _database.updatedRows,
        'last_row_id': _database.lastInsertRowId,
      },
    };
  }

  static http.Response _error(int status, int code, String message) =>
      _reply(status, {
        'success': false,
        'errors': [
          {'code': code, 'message': message},
        ],
      });

  static http.Response _reply(int status, Object json) =>
      http.Response.bytes(utf8.encode(jsonEncode(json)), status);
}

/// The committed database schema.
String committedSchema() {
  final files = [
    for (final file in Directory('${repositoryRoot()}/migrations').listSync())
      if (file is File && file.path.endsWith('.sql')) file,
  ]..sort((a, b) => a.path.compareTo(b.path));
  return [for (final file in files) file.readAsStringSync()].join('\n');
}
