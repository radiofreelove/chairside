// The desk against real PostgreSQL with the real migrations, signed in as
// the pipeline role. supabase/tool/test.sh sets DESK_TEST_DATABASE_URL when
// run with a command after `--`; CI does that in the database job.
import 'dart:convert';
import 'dart:io';

import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'support/fake_gemini.dart';
import 'support/nightly_fixtures.dart';

final _url = Platform.environment['DESK_TEST_DATABASE_URL'];

/// Answers by the PubMed ID in the request: 43000102 is not news.
String? _answers(String display, String key, GenerateRequest request) =>
    goodAnswers(
      display,
      key,
      request,
      triageFor: (_) =>
          triageAnswer(news: !request.prompt.contains('43000102')),
    );

void main() {
  group('checkedDeskUrl', () {
    const host = 'aws-0-us-east-1.pooler.supabase.com';

    test('adds TLS and timeouts to a remote connection', () {
      final url = Uri.parse(
        checkedDeskUrl('postgresql://role.ref:pw@$host:5432/postgres'),
      );
      expect(url.queryParameters['sslmode'], 'require');
      expect(url.queryParameters['connect_timeout'], '30');
      expect(url.queryParameters['query_timeout'], '120');
      expect(url.host, host);
      expect(url.port, 5432);
    });

    test('keeps a stricter TLS mode', () {
      final url = Uri.parse(
        checkedDeskUrl(
          'postgresql://role.ref:pw@$host:5432/postgres?sslmode=verify-full',
        ),
      );
      expect(url.queryParameters['sslmode'], 'verify-full');
    });

    test('refuses a remote connection without TLS, without echoing it', () {
      expect(
        () => checkedDeskUrl(
          'postgresql://role.ref:secret-pw@$host:5432/postgres?sslmode=disable',
        ),
        throwsA(
          isA<DeskUrlException>().having(
            (e) => e.message,
            'message',
            allOf(contains('sslmode=require'), isNot(contains('secret-pw'))),
          ),
        ),
      );
      expect(
        () => checkedDeskUrl('https://example.org/db'),
        throwsA(isA<DeskUrlException>()),
      );
    });

    test('lets a local socket go without TLS', () {
      final url = Uri.parse(
        checkedDeskUrl(
          'postgresql://chairside_pipeline@/desk?host=/tmp/x/.s.PGSQL.54329',
        ),
      );
      expect(url.queryParameters['sslmode'], 'disable');
      expect(url.queryParameters['host'], '/tmp/x/.s.PGSQL.54329');
    });
  });

  group(
    'PostgresDesk',
    skip: _url == null
        ? 'Set DESK_TEST_DATABASE_URL (supabase/tool/test.sh -- <command>)'
        : false,
    () {
      final sources = realSources();
      final config = realModelConfig();
      final prompts = PromptSet.load('prompts');
      late PostgresDesk desk;
      late Connection db;
      var clock = DateTime.utc(2026, 12, 16, 8, 17);

      setUpAll(() async {
        desk = await PostgresDesk.open(_url!);
        db = await Connection.openFromUrl(checkedDeskUrl(_url!));
      });
      tearDownAll(() async {
        await desk.close();
        await db.close();
      });

      Future<List<Map<String, dynamic>>> rows(
        String sql, [
        Map<String, Object?> values = const {},
      ]) async => [
        for (final row in await db.execute(Sql.named(sql), parameters: values))
          row.toColumnMap(),
      ];

      Future<String> statusOf(int n) async =>
          (await rows(
                'select status::text as s from public.candidates where pmid = @p',
                {'p': '${43000000 + n}'},
              )).single['s']
              as String;

      NightlyRun nightly(
        BatchApi api, {
        List<ScreenedCandidate> items = const [],
        Duration maxWait = const Duration(minutes: 100),
      }) => NightlyRun(
        desk: desk,
        sources: sources,
        intake: fakeIntake(items),
        api: api,
        config: config,
        prompts: prompts,
        maxWait: maxWait,
        resumeWait: maxWait,
        sleep: (d) async => clock = clock.add(d),
        now: () => clock,
      );

      test('counts failures and marks the third', () async {
        await desk.syncSources(sources.sources);
        await desk.storeCandidates([
          screened(sources, sourceId: 'pubmed_major_journals', n: 103),
        ]);
        final id =
            (await rows(
                  "select id::text as id from public.candidates where pmid = '43000103'",
                )).single['id']
                as String;
        for (var i = 0; i < 4; i++) {
          await desk.recordFailure(id, 'Invalid JSON, attempt ${i + 1}');
        }
        final row = (await rows(
          'select attempts, status::text as status, last_error, '
          'text_purge_after is not null as purge '
          'from public.candidates where id = @id::uuid',
          {'id': id},
        )).single;
        expect(row['attempts'], 3);
        expect(row['status'], 'failed');
        expect(row['last_error'], 'Invalid JSON, attempt 3');
        expect(row['purge'], isTrue);
      });

      test('a full run writes every table it may, and nothing else', () async {
        final api = FakeBatchApi(_answers);
        final report = await nightly(
          api,
          items: [
            screened(sources, sourceId: 'pubmed_major_journals', n: 101),
            screened(sources, sourceId: 'pubmed_major_journals', n: 102),
            screened(
              sources,
              sourceId: 'pubmed_major_journals',
              n: 104,
              status: CandidateStatus.filteredOut,
            ),
            screened(
              sources,
              sourceId: 'pubmed_major_journals',
              n: 105,
              status: CandidateStatus.quarantined,
            ),
          ],
        ).run();
        expect(report.status, RunStatus.succeeded, reason: report.stopReason);
        expect(report.counts['stored'], 4);
        expect(report.counts['drafted'], 1);
        expect(report.counts['fact_checked'], 1);
        expect(await statusOf(101), 'drafted');
        expect(await statusOf(102), 'not_news');
        expect(await statusOf(104), 'filtered_out');
        expect(await statusOf(105), 'quarantined');

        final filtered = (await rows(
          "select public_text from public.candidates where pmid = '43000104'",
        )).single;
        expect(filtered['public_text'], isNull);

        final draft = (await rows('''
          select d.cancer_tag::text as tag, d.status::text as status,
            d.gate_passes, d.composite, d.findings::text as findings,
            d.primary_source::text as source, d.fact_check_flags,
            jsonb_array_length(d.fact_check) as claims, d.prompt_version,
            d.model, d.glossary::text as glossary
          from public.drafts d
          join public.candidates c on c.id = d.candidate_id
          where c.pmid = '43000101'
        ''')).single;
        expect(draft['tag'], 'Supportive Care');
        expect(draft['status'], 'needs_review');
        expect(draft['gate_passes'], isTrue);
        expect(draft['composite'], greaterThanOrEqualTo(76));
        expect(jsonDecode(draft['findings'] as String), isEmpty);
        expect(jsonDecode(draft['source'] as String), {
          'title':
              'Added medicine for chemotherapy nausea: a randomized phase 3 '
              'trial',
          'publisher': 'Example J Oncol',
          'url': 'https://pubmed.ncbi.nlm.nih.gov/43000101/',
          'published_on': '2026-12-10',
          'identifiers': {'pmid': '43000101'},
        });
        expect(draft['fact_check_flags'], 1);
        expect(draft['claims'], 2);
        expect(draft['model'], config.modelFor('draft'));
        expect(jsonDecode(draft['glossary'] as String), [
          {
            'term': 'Placebo',
            'definition': 'A dummy treatment with no active medicine in it.',
          },
        ]);

        final run = (await rows(
          'select status, spend_micros, counts::text as counts '
          'from public.pipeline_runs where id = @id',
          {'id': report.runId},
        )).single;
        final ledger = (await rows(
          'select count(*)::int as n, sum(cost_micros)::bigint as cost '
          'from public.ai_ledger where run_id = @id',
          {'id': report.runId},
        )).single;
        expect(run['status'], 'succeeded');
        expect(ledger['n'], 4);
        expect(run['spend_micros'], ledger['cost']);
        final counts = jsonDecode(run['counts'] as String) as Map;
        expect(counts['drafted'], 1);
        expect(counts.containsKey('pending_batches'), isFalse);
        expect(await desk.pendingBatches(), isEmpty);

        final esmo = (await rows(
          "select enabled from public.sources where id = 'esmo_news'",
        )).single;
        expect(esmo['enabled'], isFalse);
        final pubmed = (await rows(
          'select last_item_count, consecutive_failures, '
          'last_success_at is not null as ok '
          "from public.sources where id = 'pubmed_major_journals'",
        )).single;
        expect(pubmed, {
          'last_item_count': 4,
          'consecutive_failures': 0,
          'ok': true,
        });

        // The same items again are already known.
        final again = await nightly(
          api,
          items: [screened(sources, sourceId: 'pubmed_major_journals', n: 101)],
        ).run();
        expect(again.counts['new_items'], 0);
        expect(again.counts['stored'], 0);
      });

      test('a redraft request yields the next version with the note', () async {
        // What the editor's public.request_redraft leaves behind.
        await db.execute(
          "update public.candidates set status = 'awaiting_draft', "
          "editor_note = 'Lead with <the> side effects.' "
          "where pmid = '43000101'",
        );
        final prompts = <String>[];
        final api = FakeBatchApi((display, key, request) {
          prompts.add(request.prompt);
          return _answers(display, key, request);
        });
        final report = await nightly(api).run();
        expect(report.counts['drafted'], 1, reason: report.stopReason);
        final draftPrompt = prompts.firstWhere(
          (p) => p.startsWith('Write a draft story'),
        );
        expect(
          draftPrompt,
          contains('<editor_note>\nLead with &lt;the&gt; side effects.\n'),
        );
        final versions = await rows('''
          select d.version, d.status::text as status
          from public.drafts d join public.candidates c on c.id = d.candidate_id
          where c.pmid = '43000101' order by d.version
        ''');
        expect(versions.map((r) => r['version']), [1, 2]);
        final candidate = (await rows(
          'select status::text as s, editor_note from public.candidates '
          "where pmid = '43000101'",
        )).single;
        expect(candidate, {'s': 'drafted', 'editor_note': null});
      });

      test('passing triage resets prior failed triage attempts', () async {
        final stored = await desk.storeCandidates([
          screened(sources, sourceId: 'pubmed_major_journals', n: 150),
        ]);
        expect(stored, 1);
        final row = (await rows(
          "select id::text as id from public.candidates where pmid = '43000150'",
        )).single;
        final id = row['id']! as String;
        await desk.recordFailure(id, 'transient triage failure 1');
        await desk.recordFailure(id, 'transient triage failure 2');
        await desk.recordTriage(
          id,
          TriageDecision.parse(jsonEncode(triageAnswer())),
        );
        final after = (await rows(
          'select status::text as s, attempts from public.candidates '
          'where id = @id::uuid',
          {'id': id},
        )).single;
        expect(after, {'s': 'awaiting_draft', 'attempts': 0});
        await db.execute(
          "update public.candidates set status = 'not_news', "
          "public_text = null where pmid = '43000150'",
        );
      });

      test('purges text once its keeping period ends', () async {
        await db.execute(
          'update public.candidates set text_purge_after = now() - '
          "interval '1 minute' where pmid in ('43000102', '43000101')",
        );
        expect(await desk.purgeExpiredText(), greaterThanOrEqualTo(2));
        final left = await rows(
          'select public_text from public.candidates '
          "where pmid in ('43000101', '43000102')",
        );
        expect(left.map((r) => r['public_text']), everyElement(isNull));
      });

      test('a running batch is kept on the run and collected later', () async {
        final api = FakeBatchApi(_answers, runningPolls: 1000);
        final first = await nightly(
          api,
          items: [screened(sources, sourceId: 'pubmed_major_journals', n: 201)],
          maxWait: const Duration(minutes: 10),
        ).run();
        final pending = await desk.pendingBatches();
        expect(pending, hasLength(1));
        expect(pending.single.$1, first.runId);
        expect(pending.single.$2.job, AiJob.triage);
        expect(pending.single.$2.requests.single.candidateId, isNotNull);
        final today = DateTime.now().toUtc();
        final used = await desk.requestsSince(
          DateTime.utc(today.year, today.month, today.day),
        );
        expect(used[AiJob.triage], greaterThanOrEqualTo(3));
        expect(await statusOf(201), 'awaiting_triage');

        api.runningPolls = 0;
        final second = await nightly(api).run();
        expect(second.counts['batches_collected'], 1);
        expect(await desk.pendingBatches(), isEmpty);
        expect(await statusOf(201), 'drafted');
      });

      test('unreadableJobsSince finds steps that failed unreadable', () async {
        final before = DateTime.now().toUtc().subtract(
          const Duration(minutes: 5),
        );
        expect(await desk.unreadableJobsSince(before), isEmpty);

        final runId = await desk.startRun();
        await desk.finishRun(
          runId,
          status: RunStatus.failed,
          counts: const {
            'draft_unreadable': 3,
            'triage_unreadable': 0,
            'fact_check_unreadable': 2,
          },
          stopReason: 'Unreadable batches',
        );
        expect(await desk.unreadableJobsSince(before), {
          AiJob.draft,
          AiJob.factCheck,
        });
        expect(
          await desk.unreadableJobsSince(
            DateTime.now().toUtc().add(const Duration(minutes: 5)),
          ),
          isEmpty,
        );
      });

      test('cannot publish or approve what it drafts', () async {
        await expectLater(
          db.execute(
            "update public.drafts set status = 'approved', "
            'approved_at = now()',
          ),
          throwsA(isA<ServerException>()),
        );
        await expectLater(
          db.execute('delete from public.candidates'),
          throwsA(isA<ServerException>()),
        );
      });
    },
  );
}
