// The publish job against real PostgreSQL with the real migrations, signed
// in as chairside_publisher. supabase/tool/test.sh sets the URLs when run
// with a command after `--`; CI runs this file on a fresh database.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

import 'support/nightly_fixtures.dart';
import 'support/publish_fixtures.dart';

final _publisherUrl = Platform.environment['DESK_TEST_PUBLISHER_URL'];
final _adminUrl = Platform.environment['DESK_TEST_ADMIN_URL'];

const _requester = '00000000-0000-4000-8000-0000000000aa';

void main() {
  group(
    'PostgresPublishDesk',
    skip:
        _publisherUrl == null ||
            _adminUrl == null ||
            Platform.environment['DESK_TEST_DATABASE_URL'] == null
        ? 'Set the desk test URLs (supabase/tool/test.sh -- <command>)'
        : false,
    () {
      final sources = realSources();
      final today = CalendarDate.ofUtc(DateTime.now());
      late Connection admin;
      late PostgresPublishDesk desk;
      late TestKey key;

      Future<List<Map<String, dynamic>>> rows(
        String sql, [
        Map<String, Object?> values = const {},
      ]) async => [
        for (final row in await admin.execute(
          Sql.named(sql),
          parameters: values,
        ))
          row.toColumnMap(),
      ];

      /// Stores [story] as the nightly run and the editor would have.
      Future<void> seed(StoryForPublish story, {String? retractedAt}) async {
        final c = story.candidate;
        await rows(
          '''
          insert into public.candidates (id, source_id, url, url_key, title,
            publisher, published_on, pmid, license_tier, public_text, status,
            fetched_at)
          values (@id::uuid, @source, @url, @key, @title, @publisher,
            @published::date, @pmid, 'abstract_only', @text, 'drafted',
            @fetched)
          ''',
          {
            'id': c.id,
            'source': c.sourceId,
            'url': c.url,
            'key': 'url:${c.id.replaceAll('-', '').padRight(64, '0')}',
            'title': c.title,
            'publisher': c.publisher,
            'published': c.publishedOn.toString(),
            'pmid': c.pmid,
            'text': c.publicText,
            'fetched': story.fetchedAt,
          },
        );
        final scores = story.modelScores!.toJson();
        await rows(
          '''
          insert into public.drafts (id, candidate_id, cancer_tag,
            evidence_stage, jurisdiction, approval_pathway,
            is_supportive_care, badge, headline, why_it_matters,
            layer_two_body, study_context, glossary, primary_source,
            correction_note, code_scores, model_scores, final_scores,
            composite, gate_passes, prompt_version, model, status,
            retraction_status, approved_at, published_at, edition_date)
          values (@id::uuid, @candidate::uuid,
            cast(@tag as public.cancer_tag),
            cast(@stage as public.evidence_stage),
            cast(@jurisdiction as public.jurisdiction),
            cast(@pathway as public.approval_pathway), @supportive, @badge,
            @headline, @why, @layer2, @context, cast(@glossary as jsonb),
            cast(@source as jsonb), @note, cast(@scores as jsonb),
            cast(@scores as jsonb), cast(@scores as jsonb), 85, true,
            'draft-v1', 'test-model', cast(@status as public.editorial_status),
            cast(@retraction as public.retraction_status), now(),
            case when @status = 'published' then now() end,
            cast(@edition as date))
          ''',
          {
            'id': story.id,
            'candidate': c.id,
            'tag': story.cancerTag.wire,
            'stage': story.evidenceStage.wire,
            'jurisdiction': story.jurisdiction.wire,
            'pathway': story.approvalPathway.wire,
            'supportive': story.isSupportiveCare,
            'badge': story.badge,
            'headline': story.headline,
            'why': story.whyItMatters,
            'layer2': story.layerTwoBody,
            'context': story.studyContext,
            'glossary': jsonEncode([
              for (final g in story.glossary) g.toJson(),
            ]),
            'source': jsonEncode(story.primarySource),
            'note': story.correctionNote,
            'scores': jsonEncode(scores),
            'status': story.status.wire,
            'retraction': story.retraction.wire,
            'edition': story.editionDate?.toString(),
          },
        );
        if (retractedAt != null) {
          await rows(
            '''
            insert into public.decisions (draft_id, action, from_status,
              to_status, reason, editor_id, created_at)
            values (@id::uuid, 'retract', 'published', 'published',
              'The paper was retracted.', @editor::uuid,
              cast(@at as timestamptz))
            ''',
            {'id': story.id, 'editor': _requester, 'at': retractedAt},
          );
        }
      }

      Future<void> queue(CalendarDate date, List<String> ids) => rows(
        '''
        insert into public.editions (edition_date, status,
          requested_story_ids, requested_at, requested_by)
        values (cast(@date as date), 'queued', cast(@ids as uuid[]), now(),
          @by::uuid)
        on conflict (edition_date) do update set status = 'queued',
          requested_story_ids = excluded.requested_story_ids,
          requested_at = now(), requested_by = excluded.requested_by,
          last_error = null
        ''',
        {
          'date': date.toString(),
          'ids': '{${ids.join(',')}}',
          'by': _requester,
        },
      );

      PublishJob job() =>
          PublishJob(desk: desk, sources: sources, keys: key.keys);

      setUpAll(() async {
        admin = await Connection.openFromUrl(checkedDeskUrl(_adminUrl!));
        desk = await PostgresPublishDesk.open(_publisherUrl!);
        key = await TestKey.create();
        await rows('''
          insert into public.sources (id, name, lane, authority,
            license_tier, url)
          values ('pubmed_major_journals', 'PubMed', 'literature',
            'peer_reviewed_journal', 'abstract_only',
            'https://pubmed.ncbi.nlm.nih.gov/')
          on conflict (id) do nothing
        ''');
        await seed(goodStory(301));
        await seed(goodStory(302));
        await seed(goodStory(303));
        await seed(
          goodStory(
            304,
            headline:
                'A breakthrough medicine helped prevent vomiting after '
                'chemotherapy.',
          ),
        );
        await seed(
          goodStory(
            305,
            status: EditorialStatus.published,
            editionDate: today.addDays(-3),
            retraction: RetractionStatus.retracted,
          ),
          retractedAt: DateTime.now().toUtc().toIso8601String(),
        );
        await seed(
          goodStory(
            306,
            status: EditorialStatus.published,
            editionDate: today.addDays(-200),
            retraction: RetractionStatus.retracted,
          ),
          retractedAt: '2020-01-01T00:00:00Z',
        );
        await seed(
          goodStory(
            307,
            status: EditorialStatus.published,
            editionDate: today.addDays(-2),
          ),
        );
        await rows(
          "update public.candidates set doi = '10.5555/x' where id = @id::uuid",
          {'id': uuid(1307)},
        );
      });

      tearDownAll(() async {
        await desk.close();
        await admin.close();
        await key.delete();
      });

      test('reads the queue, stories and retractions', () async {
        await queue(today, [uuid(302), uuid(301)]);
        final queued = await desk.queuedEditions();
        expect(queued.single.date, today);
        expect(queued.single.storyIds, [uuid(302), uuid(301)]);
        expect(queued.single.claimed, isFalse);

        final stories = await desk.stories([uuid(301), uuid(302)]);
        final story = stories.firstWhere((s) => s.id == uuid(301));
        final fixture = goodStory(301);
        expect(story.status, EditorialStatus.approved);
        expect(story.headline, fixture.headline);
        expect(story.glossary.single.term, 'Placebo');
        expect(story.primarySource, fixture.primarySource);
        expect(story.modelScores, fixture.modelScores);
        expect(story.candidate.publicText, nauseaAbstract);
        expect(story.candidate.sourceId, 'pubmed_major_journals');
        expect(story.fetchedAt, fixture.fetchedAt);

        final others = await desk.otherApprovedStories({uuid(301), uuid(302)});
        expect([for (final e in others) e.id]..sort(), [uuid(303), uuid(304)]);
        expect(
          await desk.retractedSince(
            DateTime.now().toUtc().subtract(retractionNotice),
          ),
          [uuid(305)],
        );
      });

      test('publishes the queued edition end to end', () async {
        await queue(today, [uuid(302), uuid(301)]);
        final prepared = await job().prepare(OpenSslSigner(key.path));
        expect(prepared, isNotNull);
        final claimed = (await rows(
          'select status, publish_started_at from public.editions '
          'where edition_date = cast(@d as date)',
          {'d': today.toString()},
        )).single;
        expect(claimed['status'], 'publishing');
        expect(claimed['publish_started_at'], isNotNull);

        await job().confirm(
          prepared!.state,
          prepared.fileBytes,
          fetch: (_) async => (status: 200, body: prepared.fileBytes),
        );

        final edition = (await rows(
          '''
          select status, story_ids::text[] as ids,
            retracted_ids::text[] as retracted, key_id, payload_sha256,
            published_at, requested_story_ids
          from public.editions where edition_date = cast(@d as date)
          ''',
          {'d': today.toString()},
        )).single;
        expect(edition['status'], 'published');
        expect(edition['ids'], [uuid(302), uuid(301)]);
        expect(edition['retracted'], [uuid(305)]);
        expect(edition['key_id'], '2000-01');
        expect(edition['payload_sha256'], prepared.state.payloadSha256);
        expect(
          (edition['published_at'] as DateTime).toUtc(),
          prepared.state.publishedAt,
        );
        expect(edition['requested_story_ids'], isNull);

        final drafts = await rows(
          '''
          select d.id::text as id, d.status::text as status,
            d.edition_date::text as edition,
            c.text_purge_after is not null as purge
          from public.drafts d join public.candidates c on c.id = d.candidate_id
          where d.id = any (cast(@ids as uuid[]))
          ''',
          {'ids': '{${uuid(301)},${uuid(302)}}'},
        );
        for (final d in drafts) {
          expect(d['status'], 'published');
          expect(d['edition'], today.toString());
          expect(d['purge'], isTrue);
        }
        final decisions = await rows(
          'select editor_id::text as editor from public.decisions '
          "where action = 'publish' and draft_id = any (cast(@ids as uuid[]))",
          {'ids': '{${uuid(301)},${uuid(302)}}'},
        );
        expect(
          [for (final d in decisions) d['editor']],
          [_requester, _requester],
        );
        final run = (await rows(
          'select status, counts::text as counts from public.pipeline_runs '
          "where job = 'publish' order by id desc limit 1",
        )).single;
        expect(run['status'], 'succeeded');
        expect(jsonDecode(run['counts'] as String), containsPair('stories', 2));
      });

      test('a failing story leaves the live edition as it was', () async {
        await queue(today, [uuid(302), uuid(301), uuid(304)]);
        await expectLater(
          job().prepare(OpenSslSigner(key.path)),
          throwsA(isA<PublishFailure>()),
        );
        final edition = (await rows(
          '''
          select status, last_error, story_ids::text[] as ids,
            requested_story_ids::text[] as requested
          from public.editions where edition_date = cast(@d as date)
          ''',
          {'d': today.toString()},
        )).single;
        expect(edition['status'], 'failed');
        expect(edition['last_error'], contains('breakthrough in headline'));
        expect(edition['ids'], [uuid(302), uuid(301)]);
        expect(edition['requested'], [uuid(302), uuid(301), uuid(304)]);
        final draft = (await rows(
          'select status::text as status from public.drafts where id = @id::uuid',
          {'id': uuid(304)},
        )).single;
        expect(draft['status'], 'approved');
        final run = (await rows(
          'select status, stop_reason from public.pipeline_runs '
          "where job = 'publish' order by id desc limit 1",
        )).single;
        expect(run['status'], 'failed');
        expect(run['stop_reason'], contains('breakthrough'));
      });

      test('the publisher role can write nothing else', () async {
        final db = await Connection.openFromUrl(checkedDeskUrl(_publisherUrl!));
        addTearDown(db.close);
        for (final statement in [
          "update public.drafts set status = 'published'",
          "update public.editions set status = 'published'",
          'insert into public.decisions (draft_id, action, from_status, '
              "to_status, editor_id) values ('${uuid(303)}', 'approve', "
              "'needs_review', 'approved', '$_requester')",
          "select public.queue_edition(current_date, array['${uuid(303)}'::uuid])",
          "select public.flag_story('${uuid(301)}', 'x')",
          "insert into public.pipeline_runs (job) values ('nightly')",
          'select * from public.ai_ledger',
        ]) {
          await expectLater(
            db.execute(statement),
            throwsA(isA<ServerException>()),
            reason: statement,
          );
        }
      });

      test('the sweep, as the pipeline role, reads and flags', () async {
        final sweepDesk = await PostgresDesk.open(
          Platform.environment['DESK_TEST_DATABASE_URL']!,
        );
        addTearDown(sweepDesk.close);
        final stories = await sweepDesk.storiesToSweep(
          DateTime.now().toUtc().subtract(const Duration(days: 30)),
        );
        final ids = [for (final s in stories) s.id];
        expect(ids, contains(uuid(307)));
        expect(ids, isNot(contains(uuid(305))), reason: 'already retracted');
        expect(ids, isNot(contains(uuid(303))), reason: 'not published');
        expect(stories.firstWhere((s) => s.id == uuid(307)).doi, '10.5555/x');

        expect(
          await sweepDesk.flagStory(uuid(307), 'Weekly sweep: x.'),
          isTrue,
        );
        expect(
          await sweepDesk.flagStory(uuid(307), 'Weekly sweep: x.'),
          isFalse,
        );
        final flagged = (await rows(
          'select retraction_status::text as r, retraction_note, '
          'flagged_at is not null as at, status::text as status '
          'from public.drafts where id = @id::uuid',
          {'id': uuid(307)},
        )).single;
        expect(flagged['r'], 'flagged');
        expect(flagged['retraction_note'], 'Weekly sweep: x.');
        expect(flagged['at'], isTrue);
        expect(flagged['status'], 'published', reason: 'only a flag');
        await expectLater(
          sweepDesk.flagStory(uuid(303), 'Weekly sweep: x.'),
          throwsA(isA<ServerException>()),
          reason: 'only published stories are flagged',
        );

        final runId = await sweepDesk.startSweepRun(githubRunId: '42');
        await sweepDesk.finishRun(
          runId,
          status: RunStatus.succeeded,
          counts: const {'checked': 1, 'flagged': 1},
        );
        final run = (await rows(
          'select job, status, github_run_id from public.pipeline_runs '
          'where id = @id:int8',
          {'id': runId},
        )).single;
        expect(run['job'], 'sweep');
        expect(run['status'], 'succeeded');
        expect(run['github_run_id'], '42');
      });
    },
  );
}
