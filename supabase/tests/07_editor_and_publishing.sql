-- Phase 4: editing, corrections, redrafts, the edition queue, the publish
-- job's role and the sweep's retraction flag.
begin;

select tests.seed_people_and_source();
select set_config('tests.one', tests.seed_draft(n => 1)::text, true);
select set_config('tests.two', tests.seed_draft(n => 2)::text, true);
select set_config('tests.weak', tests.seed_draft(gate => false, n => 3)::text, true);
select set_config('tests.today', (now() at time zone 'UTC')::date::text, true);

create function tests.text_json(headline text, tag text default 'Lung')
returns jsonb
language sql
immutable
as $$
  select jsonb_build_object(
    'cancer_tag', tag, 'evidence_stage', 'phase3_trial', 'jurisdiction', 'us',
    'approval_pathway', 'none', 'is_supportive_care', false,
    'badge', 'Phase 3 trial', 'headline', headline,
    'why_it_matters', 'Why it matters.', 'layer_two_body', 'Layer two.',
    'study_context', 'Context.',
    'glossary', '[{"term": "Phase 3", "definition": "A large trial."}]'::jsonb
  );
$$;

create function tests.check_json(passes boolean default true)
returns jsonb
language sql
immutable
as $$
  select jsonb_build_object(
    'findings', '[]'::jsonb,
    'code_scores', '{"evidence_stage": 20}'::jsonb,
    'final_scores', '{"evidence_stage": 20}'::jsonb,
    'composite', case when passes then 81 else 60 end,
    'gate_passes', passes,
    'gate_reasons', case when passes then '[]'::jsonb else '["composite 60 is below 76"]'::jsonb end
  );
$$;

grant execute on all functions in schema tests to public;

-- The new functions are for editors, the publisher or the pipeline only.
do $$
begin
  assert has_function_privilege('authenticated',
    'public.edit_draft(uuid, timestamptz, jsonb, jsonb)', 'execute');
  assert not has_function_privilege('chairside_pipeline',
    'public.edit_draft(uuid, timestamptz, jsonb, jsonb)', 'execute');
  assert not has_function_privilege('chairside_publisher',
    'public.queue_edition(date, uuid[])', 'execute');
  assert not has_function_privilege('authenticated',
    'public.mark_edition_published(date, uuid[], uuid[], text, text, timestamptz)', 'execute');
  assert not has_function_privilege('chairside_pipeline',
    'public.mark_edition_published(date, uuid[], uuid[], text, text, timestamptz)', 'execute');
  assert has_function_privilege('chairside_publisher',
    'public.mark_edition_published(date, uuid[], uuid[], text, text, timestamptz)', 'execute');
  assert not has_function_privilege('authenticated', 'public.flag_story(uuid, text)', 'execute');
  assert not has_function_privilege('chairside_publisher', 'public.flag_story(uuid, text)', 'execute');
  assert has_function_privilege('chairside_pipeline', 'public.flag_story(uuid, text)', 'execute');
  assert not has_function_privilege('chairside_publisher',
    'public.transition_draft(uuid, text, timestamptz, text)', 'execute');
  assert not has_table_privilege('chairside_publisher', 'public.drafts', 'insert, update, delete');
  assert not has_table_privilege('chairside_publisher', 'public.editions', 'insert, update, delete');
  assert not has_table_privilege('chairside_publisher', 'public.ai_ledger', 'select');
  assert not has_table_privilege('chairside_publisher', 'public.editors', 'select');
  assert (select not rolcanlogin and not rolbypassrls and not rolsuper
    from pg_roles where rolname = 'chairside_publisher'), 'the publisher role is locked down';
end
$$;

set local role authenticated;

-- Only an active editor with aal2 edits.
-- (Without aal2 an editor cannot even read the draft, so these pass its id.)
select tests.sign_in(tests.editor_id(), 'aal1');
select tests.expect_error(
  $$select public.edit_draft(current_setting('tests.one')::uuid, now(),
    tests.text_json('New.'), tests.check_json())$$,
  'CH401'
);
select tests.sign_in(tests.stranger_id(), 'aal2');
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.one')::uuid])$$,
  'CH401'
);
select tests.sign_in(tests.editor_id(), 'aal2');

-- Editing: the text, the editor's check results and a decision row.
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.one')::uuid;
  d := public.edit_draft(d.id, d.updated_at,
    tests.text_json('An edited headline.', 'Breast'), tests.check_json());
  assert d.headline = 'An edited headline.', 'the headline changes';
  assert d.cancer_tag = 'Breast', 'the editor can correct the tag';
  assert d.composite = 81 and d.gate_passes, 'the check results are stored';
  assert d.status = 'needs_review', 'editing does not approve';
  assert (select count(*) from public.decisions where draft_id = d.id and action = 'edit') = 1,
    'the edit is recorded';
end
$$;
select tests.expect_error(
  $$select public.edit_draft(current_setting('tests.one')::uuid, '2000-01-01T00:00:00Z',
    tests.text_json('Stale.'), tests.check_json())$$,
  'CH409'
);
select tests.expect_error(
  $$select public.edit_draft(d.id, d.updated_at, tests.text_json('x') - 'badge', tests.check_json())
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  'CH422'
);
select tests.expect_error(
  $$select public.edit_draft(d.id, d.updated_at, tests.text_json('x', 'Liver'), tests.check_json())
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  'CH422'
);
select tests.expect_error(
  $$select public.edit_draft(d.id, d.updated_at, tests.text_json('x'), tests.check_json() - 'gate_passes')
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  'CH422'
);

-- Approve two stories; an approved draft is not edited in place.
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.one')::uuid;
  perform public.transition_draft(d.id, 'approve', d.updated_at);
  select * into d from public.drafts where id = current_setting('tests.two')::uuid;
  perform public.transition_draft(d.id, 'approve', d.updated_at);
end
$$;
select tests.expect_error(
  $$select public.edit_draft(d.id, d.updated_at, tests.text_json('x'), tests.check_json())
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  'CH422'
);

-- A redraft rejects the draft and sends its candidate back with the note.
select tests.expect_error(
  $$select public.request_redraft(d.id, d.updated_at, ' ')
    from public.drafts d where d.id = current_setting('tests.weak')::uuid$$,
  'CH422'
);
do $$
declare
  d public.drafts;
  c public.candidates;
begin
  select * into d from public.drafts where id = current_setting('tests.weak')::uuid;
  d := public.request_redraft(d.id, d.updated_at, 'Lead with the side effects.');
  assert d.status = 'rejected', 'the old draft is rejected';
  select * into c from public.candidates where id = d.candidate_id;
  assert c.status = 'awaiting_draft' and c.editor_note = 'Lead with the side effects.'
    and c.attempts = 0 and c.text_purge_after is null, 'the candidate waits for a new draft';
  assert (select reason from public.decisions where draft_id = d.id and action = 'redraft')
    = 'Lead with the side effects.', 'the note is the recorded reason';
end
$$;

-- Queuing checks the stories, their number, order, date and other queues.
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date, array[]::uuid[])$$,
  'CH422'
);
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.one')::uuid, current_setting('tests.one')::uuid])$$,
  'CH422'
);
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.weak')::uuid])$$,
  'CH422'
);
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date - 5,
    array[current_setting('tests.one')::uuid])$$,
  'CH422'
);
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array['00000000-0000-4000-8000-0000000000ff'::uuid])$$,
  'CH404'
);
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array_fill(current_setting('tests.one')::uuid, array[7]))$$,
  'CH422'
);
do $$
declare
  e public.editions;
begin
  e := public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.one')::uuid]);
  assert e.status = 'queued' and e.requested_by = tests.editor_id(), 'the edition is queued';
  e := public.queue_edition(current_setting('tests.today')::date + 1,
    array[current_setting('tests.two')::uuid]);
  perform tests.expect_error(
    format('select public.queue_edition(%L, %L)', current_setting('tests.today')::date + 1,
      array[current_setting('tests.one')::uuid]),
    'CH422'
  );
  e := public.cancel_queued_edition(current_setting('tests.today')::date + 1);
  assert e.status = 'cancelled' and e.requested_story_ids is null, 'a queue can be withdrawn';
end
$$;

-- The publish job: only exactly what was queued, then everything at once.
reset role;
select tests.sign_out();
set local role chairside_publisher;
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.two')::uuid])$$,
  '42501'
);
select tests.expect_error(
  $$update public.drafts set status = 'published' where id = current_setting('tests.two')::uuid$$,
  '42501'
);
select tests.expect_error(
  $$select public.mark_edition_published(current_setting('tests.today')::date,
    array[current_setting('tests.one')::uuid], '{}', '2026-12', repeat('a', 64), now())$$,
  'CH422'
);
select tests.expect_error(
  $$select public.start_publishing(current_setting('tests.today')::date + 1)$$,
  'CH422'
);
do $$
declare
  e public.editions;
begin
  assert (select count(*) from public.editions where status = 'queued') = 1,
    'the publisher reads the queue';
  e := public.start_publishing(current_setting('tests.today')::date);
  assert e.status = 'publishing' and e.publish_started_at is not null, 'the job claims the edition';
end
$$;

-- While the job holds the edition, the editor cannot change or cancel it.
reset role;
set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.two')::uuid])$$,
  'CH409'
);
select tests.expect_error(
  $$select public.cancel_queued_edition(current_setting('tests.today')::date)$$,
  'CH409'
);
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date + 1,
    array[current_setting('tests.one')::uuid])$$,
  'CH422'
);
reset role;
select tests.sign_out();
set local role chairside_publisher;
select tests.expect_error(
  $$select public.start_publishing(current_setting('tests.today')::date)$$,
  'CH422'
);
select tests.expect_error(
  $$select public.mark_edition_published(current_setting('tests.today')::date,
    array[current_setting('tests.two')::uuid], '{}', '2026-12', repeat('a', 64), now())$$,
  'CH409'
);
do $$
declare
  e public.editions;
  d public.drafts;
begin
  e := public.mark_edition_published(current_setting('tests.today')::date,
    array[current_setting('tests.one')::uuid], '{}', '2026-12', repeat('a', 64), now());
  assert e.status = 'published' and e.story_ids = array[current_setting('tests.one')::uuid]
    and e.key_id = '2026-12' and e.requested_story_ids is null
    and e.publish_started_at is null, 'the edition is published';
  select * into d from public.drafts where id = current_setting('tests.one')::uuid;
  assert d.status = 'published' and d.edition_date = current_setting('tests.today')::date
    and d.published_at is not null, 'the story is published';
  assert (select editor_id from public.decisions where draft_id = d.id and action = 'publish')
    = tests.editor_id(), 'the publish is recorded under the editor who queued it';
  perform tests.expect_error(
    format('select public.mark_edition_failed(%L, %L)', current_setting('tests.today'), 'x'),
    'CH422'
  );
end
$$;

-- Publishing a date again must keep its stories; an older date is refused.
reset role;
set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.two')::uuid])$$,
  'CH422'
);
select tests.expect_error(
  $$select public.queue_edition(current_setting('tests.today')::date - 1,
    array[current_setting('tests.two')::uuid])$$,
  'CH422'
);
select public.queue_edition(current_setting('tests.today')::date,
  array[current_setting('tests.two')::uuid, current_setting('tests.one')::uuid]);

-- The job never publishes an edition older than the one readers have.
reset role;
insert into public.editions (edition_date, status, requested_story_ids, requested_at)
values (current_setting('tests.today')::date - 1, 'queued',
  array[current_setting('tests.two')::uuid], now());
set local role chairside_publisher;
select tests.expect_error(
  $$select public.start_publishing(current_setting('tests.today')::date - 1)$$,
  'CH422'
);
select public.mark_edition_failed(current_setting('tests.today')::date - 1,
  'A newer edition was published first');

-- A claim left by a job that stopped no longer holds the edition.
reset role;
select tests.sign_out();
set local role chairside_publisher;
select public.start_publishing(current_setting('tests.today')::date);
reset role;
update public.editions set publish_started_at = now() - interval '31 minutes'
where edition_date = current_setting('tests.today')::date;
set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
select public.queue_edition(current_setting('tests.today')::date,
  array[current_setting('tests.two')::uuid, current_setting('tests.one')::uuid]);

-- A failure keeps what was live; cancelling returns to the published edition.
reset role;
select tests.sign_out();
set local role chairside_publisher;
select public.mark_edition_failed(current_setting('tests.today')::date,
  'Rule failed: headline has 25 words');
reset role;
set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
do $$
declare
  e public.editions;
begin
  select * into e from public.editions where edition_date = current_setting('tests.today')::date;
  assert e.status = 'failed' and e.last_error like 'Rule failed%', 'the failure is shown';
  assert e.story_ids = array[current_setting('tests.one')::uuid], 'the live edition is unchanged';
  e := public.cancel_queued_edition(e.edition_date);
  assert e.status = 'published' and e.requested_story_ids is null, 'back to the live edition';
end
$$;

-- Corrections: published stories only, with a note for readers.
select tests.expect_error(
  $$select public.correct_story(d.id, d.updated_at, ' ')
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  'CH422'
);
select tests.expect_error(
  $$select public.correct_story(d.id, d.updated_at, 'Fixed.')
    from public.drafts d where d.id = current_setting('tests.two')::uuid$$,
  'CH422'
);
select tests.expect_error(
  $$select public.correct_story(d.id, d.updated_at, 'Fixed.', tests.text_json('x'), tests.check_json(false))
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  'CH422'
);
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.one')::uuid;
  d := public.correct_story(d.id, d.updated_at,
    'An earlier version gave the wrong number of patients.',
    tests.text_json('A corrected headline.'), tests.check_json());
  assert d.correction_note = 'An earlier version gave the wrong number of patients.'
    and d.headline = 'A corrected headline.' and d.status = 'published', 'the story is corrected';
  assert (select count(*) from public.decisions where draft_id = d.id and action = 'correct') = 1,
    'the correction is recorded';
end
$$;

-- The sweep flags; only an editor clears or retracts.
reset role;
select tests.sign_out();
set local role chairside_pipeline;
select tests.expect_error(
  $$select public.flag_story(current_setting('tests.two')::uuid, 'Not published yet.')$$,
  'CH422'
);
select tests.expect_error(
  $$select public.flag_story(current_setting('tests.one')::uuid, ' ')$$,
  'CH422'
);
do $$
begin
  assert public.flag_story(current_setting('tests.one')::uuid,
    'Crossref lists a retraction notice.'), 'a new flag';
  assert not public.flag_story(current_setting('tests.one')::uuid, 'Again.'),
    'an existing flag is left alone';
end
$$;
select tests.expect_error(
  $$select public.transition_draft(d.id, 'clear_flag', d.updated_at, 'x')
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  '42501'
);

reset role;
set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
select tests.expect_error(
  $$select public.transition_draft(d.id, 'clear_flag', d.updated_at)
    from public.drafts d where d.id = current_setting('tests.one')::uuid$$,
  'CH422'
);
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.one')::uuid;
  assert d.retraction_status = 'flagged' and d.flagged_at is not null
    and d.retraction_note = 'Crossref lists a retraction notice.', 'the editor sees the flag';
  d := public.transition_draft(d.id, 'clear_flag', d.updated_at,
    'The notice is about a different paper.');
  assert d.retraction_status = 'clear', 'the flag is cleared';
  perform tests.expect_error(
    format('select public.transition_draft(%L, %L, %L, %L)', d.id, 'clear_flag',
      d.updated_at, 'Again.'),
    'CH422'
  );
  d := public.transition_draft(d.id, 'retract', d.updated_at, 'The paper was retracted.');
  assert d.retraction_status = 'retracted' and d.retraction_note = 'The paper was retracted.',
    'retracted with the reason';
end
$$;

-- A retracted story no longer has to stay in its edition.
do $$
declare
  e public.editions;
begin
  e := public.queue_edition(current_setting('tests.today')::date,
    array[current_setting('tests.two')::uuid]);
  assert e.status = 'queued', 'the edition can be published again without the retracted story';
end
$$;

rollback;
