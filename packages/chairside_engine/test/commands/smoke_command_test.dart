import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import '../support/control_room.dart';
import '../support/fake_services.dart';

void main() {
  late ControlRoom room;
  late FakeServices services;
  setUp(() async {
    room = await ControlRoom.open();
    services = room.services;
    await room.run(['run', '--intake-only']);
    services.requests.clear();
  });
  tearDown(() => room.close());

  test('tries every live service with the smallest possible call', () async {
    final result = await room.run(['smoke']);
    expect(result.err, isEmpty);
    expect(result.exitCode, 0);
    expect(result.out.trim().split('\n'), [
      'The database answers.',
      'Gemini answers (gemini-helium).',
      'The auditor answers (@cf/meta/llama-4-scout-17b-16e-instruct).',
      'The auditor answers (@cf/meta/llama-3.3-70b-instruct-fp8-fast).',
      'The auditor answers (@cf/mistralai/mistral-small-3.1-24b-instruct).',
      'The auditor answers (@cf/openai/gpt-oss-20b).',
      'The signing key is one that apps trust.',
      startsWith('Used '),
    ]);

    final gemini = services.requests.singleWhere(
      (it) => it.url.host == 'generativelanguage.googleapis.com',
    );
    final body = jsonDecode(gemini.body) as Map<String, Object?>;
    expect(body['store'], false);
    expect(room.database.rows('SELECT DISTINCT stage FROM ai_spend_ledger'), [
      {'stage': 'smoke'},
    ]);
    expect(room.database.rows('SELECT stage FROM neuron_ledger'), [
      for (var i = 0; i < 4; i++) {'stage': 'smoke'},
    ]);
  });

  test('can never cost more than half a cent', () async {
    services.onSmoke = (_) => http.Response('', 503);
    final result = await room.run(['smoke']);
    expect(result.exitCode, 1);
    final [row] = room.database.rows(
      'SELECT sum(cost_micro_usd) AS cost FROM ai_spend_ledger',
    );
    expect(row['cost'], inExclusiveRange(0, 5000));
  });

  test('goes on after a failure and says what failed', () async {
    services.onSmoke = (model) => model.contains('mistral')
        ? http.Response(
            '{"success":false,"errors":[{"code":5028,"message":'
            '"This model was deprecated"}]}',
            410,
          )
        : {'ok': true};
    final result = await room.run(['smoke']);
    expect(result.exitCode, 1);
    expect(
      result.err,
      '@cf/mistralai/mistral-small-3.1-24b-instruct failed. An auditor could '
      'not be reached (HTTP 410, code 5028).\n',
    );
    expect(result.out, contains('The signing key is one that apps trust.'));
  });

  test('says when an answer is not in the shape that was asked for', () async {
    services.onSmoke = (_) => {'okay': 'yes'};
    final result = await room.run(['smoke']);
    expect(result.exitCode, 1);
    expect(result.err, contains('gemini-helium failed.'));
    expect(result.err, contains('gpt-oss-20b failed.'));
  });

  test('does not need a signing key', () async {
    room.environment.remove('EDITION_SIGNING_KEY');
    final result = await room.run(['smoke']);
    expect(result.exitCode, 0);
    expect(result.out, isNot(contains('signing key')));
  });

  test('says when the signing key is not a trusted one', () async {
    room.environment['EDITION_SIGNING_KEY'] = ControlRoom.signingKeyPem(
      utf8.encode('another key for this test only.!'),
    );
    final result = await room.run(['smoke']);
    expect(result.exitCode, 1);
    expect(result.err, contains('config/edition_keys.json'));
  });

  test('spends nothing when the database is down', () async {
    room.database.isDown = true;
    final result = await room.run(['smoke']);
    expect(result.exitCode, 1);
    expect(
      services.requests.where(
        (it) => it.url.host == 'generativelanguage.googleapis.com',
      ),
      isEmpty,
    );
  });
}
