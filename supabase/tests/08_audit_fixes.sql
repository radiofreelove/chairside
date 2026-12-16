-- Audit fix checks:
-- - Holding or rejecting an approved draft clears approved_at, and holding
--   cancels any pending 14-day source text purge timer.
-- - Clearing a sweep flag clears retraction_note, saves cleared_flag_reason,
--   ignores a repeat flag with the same reason, and still flags a new reason.
-- - chairside_pipeline can write only nightly and sweep rows in pipeline_runs.
begin;

select tests.seed_people_and_source();
select set_config('tests.d1', tests.seed_draft(n => 1)::text, true);
select set_config('tests.d2', tests.seed_draft(n => 2)::text, true);
select set_config('tests.pub', tests.seed_draft(n => 3)::text, true);
update public.candidates
set license_tier = 'abstract_only'
where id in (select candidate_id from public.drafts);

update public.drafts
set status = 'published', approved_at = now(), published_at = now(),
  edition_date = '2026-12-15'
where id = current_setting('tests.pub')::uuid;

-- Approve then hold: approved_at and text_purge_after are cleared.
set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
do $$
declare
  d public.drafts;
  purge_at timestamptz;
begin
  select * into d from public.drafts where id = current_setting('tests.d1')::uuid;
  d := public.transition_draft(d.id, 'approve', d.updated_at);
  assert d.approved_at is not null, 'approve sets approved_at';
  d := public.transition_draft(d.id, 'hold', d.updated_at, 'Hold for review.');
  assert d.status = 'held' and d.approved_at is null, 'hold clears approved_at';
  select text_purge_after into purge_at from public.candidates where id = d.candidate_id;
  assert purge_at is null, 'hold clears text_purge_after';

  -- Approve then reject: approved_at is cleared, purge timer stays.
  select * into d from public.drafts where id = current_setting('tests.d2')::uuid;
  d := public.transition_draft(d.id, 'approve', d.updated_at);
  d := public.transition_draft(d.id, 'reject', d.updated_at, 'Not clear enough.');
  assert d.status = 'rejected' and d.approved_at is null, 'reject clears approved_at';
  select text_purge_after into purge_at from public.candidates where id = d.candidate_id;
  assert purge_at is not null, 'reject keeps 14-day purge timer';
end
$$;

-- A held draft's source text is not purged even after 15 days.
reset role;
select tests.sign_out();
update public.candidates
set text_purge_after = now() - interval '1 minute'
where text_purge_after is not null;

set local role chairside_pipeline;
do $$
declare
  purged integer;
  held_text text;
begin
  purged := public.purge_expired_source_text();
  assert purged = 1, format('only rejected candidate is purged, got %s', purged);
  select c.public_text into held_text
  from public.candidates c
  join public.drafts d on d.candidate_id = c.id
  where d.id = current_setting('tests.d1')::uuid;
  assert held_text = 'Public abstract text.', 'held candidate kept its source text';
end
$$;

-- Flagging, clearing, deduplicating same reason, and allowing a new reason.
do $$
begin
  assert public.flag_story(current_setting('tests.pub')::uuid,
    'Crossref lists a retraction notice.'), 'initial flag is raised';
end
$$;

reset role;
set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.pub')::uuid;
  d := public.transition_draft(d.id, 'clear_flag', d.updated_at,
    'Confirmed false positive with journal.');
  assert d.retraction_status = 'clear', 'status is clear';
  assert d.retraction_note is null, 'retraction_note is cleared';
  assert d.flagged_at is null, 'flagged_at is cleared';
  assert d.cleared_flag_reason = 'Crossref lists a retraction notice.',
    'cleared_flag_reason remembers the dismissed reason';
  assert (select reason from public.decisions
    where draft_id = d.id and action = 'clear_flag') =
    'Confirmed false positive with journal.', 'editor note is kept in decisions';
end
$$;

reset role;
select tests.sign_out();
set local role chairside_pipeline;
do $$
begin
  assert not public.flag_story(current_setting('tests.pub')::uuid,
    '  Crossref lists a retraction notice.  '),
    'same reason is not re-flagged';
  assert public.flag_story(current_setting('tests.pub')::uuid,
    'ClinicalTrials.gov now lists trial NCT00000001 as terminated'),
    'a new reason raises a fresh flag';
end
$$;

-- chairside_pipeline cannot insert a publish run row.
select tests.expect_error(
  $$insert into public.pipeline_runs (job) values ('publish')$$,
  '42501'
);

rollback;
