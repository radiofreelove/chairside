// The requests the Editor sends to the desk's REST interface.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:chairside_editor/src/desk/desk.dart';
import 'package:chairside_editor/src/desk/models.dart';
import 'package:chairside_editor/src/desk/supabase_desk.dart';
import 'package:chairside_model/chairside_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase/supabase.dart';

import 'support/fixtures.dart';

void main() {
  late List<http.Request> requests;
  late http.Response Function(http.Request) answer;
  late SupabaseClient client;
  late SupabaseDesk desk;

  setUp(() {
    requests = [];
    answer = (_) => http.Response('[]', 200);
    client = SupabaseClient(
      'https://desk.example.supabase.co',
      'sb_publishable_test',
      httpClient: MockClient((request) async {
        requests.add(request);
        final response = answer(request);
        // PostgREST reads the request back from the response.
        return http.Response.bytes(
          response.bodyBytes,
          response.statusCode,
          headers: response.headers,
          request: request,
        );
      }),
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    desk = SupabaseDesk(client);
  });

  tearDown(() => client.dispose());

  http.Response json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  test('the queue asks for drafts waiting or held, newest first', () async {
    answer = (_) => json([draftRow()]);
    final drafts = await desk.queue();
    expect(drafts.single.headline, lungHeadline);
    final url = requests.single.url;
    expect(requests.single.method, 'GET');
    expect(url.path, '/rest/v1/drafts');
    expect(url.queryParameters['status'], 'in.("needs_review","held")');
    expect(url.queryParameters['order'], 'created_at.desc.nullslast');
    expect(url.queryParameters['limit'], '200');
    expect(url.queryParameters['select'], contains('candidate:candidates('));
    expect(requests.single.headers['apikey'], 'sb_publishable_test');
  });

  test('a restored session sends the editor\'s own token', () async {
    final token = fakeAccessToken();
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': token,
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        'refresh_token': 'refresh',
        'user': {
          'id': uuid(9),
          'aud': 'authenticated',
          'email': 'editor@example.org',
          'app_metadata': <String, Object?>{},
          'user_metadata': <String, Object?>{},
          'created_at': '2026-12-01T00:00:00Z',
        },
      }),
    );
    answer = (_) => json(<Object?>[]);
    await desk.approved();
    expect(requests.last.headers['Authorization'], 'Bearer $token');
    expect(requests.last.headers['apikey'], 'sb_publishable_test');
  });

  test('a transition sends updated_at back exactly as read', () async {
    answer = (_) => json(draftRow(status: 'approved'));
    await desk.transition(
      uuid(1),
      const RowVersion(lungUpdatedAt),
      DraftAction.approve,
    );
    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/rest/v1/rpc/transition_draft');
    expect(jsonDecode(request.body), {
      'p_draft_id': uuid(1),
      'p_action': 'approve',
      'p_expected_updated_at': lungUpdatedAt,
      'p_reason': null,
    });
  });

  test('an edit sends the text and its check results', () async {
    answer = (_) => json(draftRow());
    final edit = draftDetail().stored.copyWith(headline: 'New headline.');
    await desk.edit(uuid(1), const RowVersion(lungUpdatedAt), edit, {
      'gate_passes': false,
    });
    final body = jsonDecode(requests.single.body) as Map<String, Object?>;
    expect(requests.single.url.path, '/rest/v1/rpc/edit_draft');
    expect((body['p_text']! as Map)['headline'], 'New headline.');
    expect(body['p_check'], {'gate_passes': false});
  });

  test('queuing an edition sends the date and the ordered ids', () async {
    answer = (_) => json({});
    await desk.queueEdition(CalendarDate(2026, 12, 16), [uuid(2), uuid(1)]);
    expect(requests.single.url.path, '/rest/v1/rpc/queue_edition');
    expect(jsonDecode(requests.single.body), {
      'p_edition_date': '2026-12-16',
      'p_story_ids': [uuid(2), uuid(1)],
    });
  });

  test(
    'a corrected story sends the note alone when the text is unchanged',
    () async {
      answer = (_) => json(draftRow(status: 'published'));
      await desk.correct(uuid(1), const RowVersion(lungUpdatedAt), 'A note.');
      expect(jsonDecode(requests.single.body), {
        'p_draft_id': uuid(1),
        'p_expected_updated_at': lungUpdatedAt,
        'p_correction_note': 'A note.',
        'p_text': null,
        'p_check': null,
      });
    },
  );

  test('the desk\'s refusals become messages for the editor', () async {
    answer = (_) => json({
      'code': 'CH409',
      'message': 'The draft changed since it was opened; reload it',
      'details': null,
      'hint': null,
    }, 400);
    await expectLater(
      desk.transition(uuid(1), const RowVersion('x'), DraftAction.hold),
      throwsA(
        isA<DeskException>()
            .having((e) => e.failure, 'failure', DeskFailure.stale)
            .having((e) => e.message, 'message', contains('reload')),
      ),
    );
    answer = (_) => json({
      'code': 'CH422',
      'message': 'This draft has not passed the gate',
    }, 400);
    await expectLater(
      desk.transition(uuid(1), const RowVersion('x'), DraftAction.approve),
      throwsA(
        isA<DeskException>().having(
          (e) => e.failure,
          'failure',
          DeskFailure.refused,
        ),
      ),
    );
  });

  test('health reads runs, sources and the month\'s spend', () async {
    answer = (request) => switch (request.url.path) {
      '/rest/v1/pipeline_runs' => json([
        {
          'id': 1,
          'job': 'nightly',
          'status': 'succeeded',
          'started_at': '2026-12-15T06:00:00+00:00',
          'finished_at': null,
          'stop_reason': null,
          'counts': <String, Object?>{},
          'spend_micros': 0,
          'github_run_id': null,
        },
      ]),
      '/rest/v1/sources' => json(<Object?>[]),
      '/rest/v1/rpc/ai_spend_month_to_date_micros' => json(1234567),
      _ => http.Response('not found', 404),
    };
    final report = await desk.health();
    expect(report.runs.single.job, 'nightly');
    expect(report.spendMicros, 1234567);
  });

  test(
    'published returns all flagged stories even beyond the 200-story limit',
    () async {
      answer = (request) {
        final retraction = request.url.queryParameters['retraction_status'];
        if (retraction == 'eq.flagged') {
          return json([
            draftRow(n: 99, status: 'published', retraction: 'flagged'),
          ]);
        }
        return json([
          draftRow(n: 1, status: 'published'),
          draftRow(n: 2, status: 'archived'),
        ]);
      };
      final list = await desk.published();
      expect([for (final s in list) s.id], [uuid(99), uuid(1), uuid(2)]);
      expect(
        requests.any(
          (r) => r.url.queryParameters['retraction_status'] == 'eq.flagged',
        ),
        isTrue,
      );
    },
  );

  test('review scopes draft_ratings to the signed-in editor', () async {
    final token = fakeAccessToken();
    await client.auth.recoverSession(
      jsonEncode({
        'access_token': token,
        'token_type': 'bearer',
        'expires_in': 3600,
        'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
        'refresh_token': 'refresh',
        'user': {
          'id': uuid(9),
          'aud': 'authenticated',
          'email': 'editor@example.org',
          'app_metadata': <String, Object?>{},
          'user_metadata': <String, Object?>{},
          'created_at': '2026-12-01T00:00:00Z',
        },
      }),
    );
    answer = (request) => switch (request.url.path) {
      '/rest/v1/drafts' =>
        request.url.queryParameters['id'] != null
            ? json(draftRow())
            : json([draftRow()]),
      '/rest/v1/decisions' => json(<Object?>[]),
      '/rest/v1/draft_ratings' => json([
        {'rating': 4, 'notes': 'Good'},
      ]),
      _ => json(<Object?>[]),
    };
    final bundle = await desk.review(uuid(1));
    expect(bundle.rating?.rating, 4);
    final ratingReq = requests.firstWhere(
      (r) => r.url.path == '/rest/v1/draft_ratings',
    );
    expect(ratingReq.url.queryParameters['rated_by'], 'eq.${uuid(9)}');
  });

  test('network failures wrap into an unavailable DeskException', () async {
    answer = (_) => throw http.ClientException('Failed to fetch');
    await expectLater(
      desk.queue(),
      throwsA(
        isA<DeskException>()
            .having((e) => e.failure, 'failure', DeskFailure.unavailable)
            .having((e) => e.message, 'message', contains('Failed to fetch')),
      ),
    );
    await expectLater(
      desk.transition(uuid(1), const RowVersion('x'), DraftAction.approve),
      throwsA(
        isA<DeskException>().having(
          (e) => e.failure,
          'failure',
          DeskFailure.unavailable,
        ),
      ),
    );
  });
}
