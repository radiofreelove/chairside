import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../http/cloudflare_api.dart';

/// One row, by column name.
typedef Row = Map<String, Object?>;

/// One SQL statement and the values for its question marks.
@immutable
final class Sql {
  /// Creates a statement.
  const Sql(this.text, [this.values = const []]);

  /// The statement.
  final String text;

  /// Texts, whole numbers, and nulls. Yes and no are stored as 1 and 0.
  final List<Object?> values;
}

/// Talks to the Cloudflare D1 database over its REST API.
final class D1Client {
  /// Creates a client for the database [databaseId].
  D1Client(this._api, {required this.databaseId});

  final CloudflareApi _api;

  /// The database that every statement goes to.
  final String databaseId;

  /// Runs one statement and returns its rows.
  Future<List<Row>> run(String sql, [List<Object?> values = const []]) async =>
      (await batch([Sql(sql, values)])).single;

  /// Runs [statements] in order as one transaction.
  ///
  /// When one of them fails, none of them counts. After an outage the whole
  /// batch is sent again, so a write must be safe to repeat.
  Future<List<List<Row>>> batch(List<Sql> statements) async {
    if (statements.isEmpty) return const [];
    final result = await _api.call(
      'use the database',
      () => http.Request('POST', _api.url('d1/database/$databaseId/query'))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'batch': [
            for (final Sql(:text, :values) in statements)
              {'sql': text, 'params': values},
          ],
        }),
      hasPrivateText: true,
    );
    if (result is! List<Object?> || result.length != statements.length) {
      throw unknownDatabaseAnswer;
    }
    return [for (final one in result) _rowsOf(one)];
  }

  static List<Row> _rowsOf(Object? result) => switch (result) {
    {'success': true, 'results': final List<Object?> rows}
        when rows.every((row) => row is Row) =>
      rows.cast<Row>(),
    _ => throw unknownDatabaseAnswer,
  };
}

/// The database answered, but not with anything that can be used.
const unknownDatabaseAnswer = CloudflareException(
  'The database gave an answer in an unknown shape.',
);

/// Creates every table and index in [schema] that does not exist yet.
Future<void> applySchema(D1Client database, String schema) =>
    applySchemas(database, [schema]);

/// Creates every table and index across [schemas] in order, in one batch.
Future<void> applySchemas(D1Client database, Iterable<String> schemas) =>
    database.batch([
      for (final schema in schemas)
        for (final statement
            in schema.replaceAll(RegExp('--.*'), '').split(';'))
          if (statement.trim() case final text when text.isNotEmpty) Sql(text),
    ]);
