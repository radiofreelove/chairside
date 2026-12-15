-- Editorial decisions go through public.transition_draft and
-- public.rate_draft, with optimistic concurrency, a decision row and the
-- audit log in the same transaction.
begin;

select tests.seed_people_and_source();
select set_config('tests.draft', tests.seed_draft(n => 1)::text, true);
select set_config('tests.failing', tests.seed_draft(gate => false, n => 2)::text, true);
select set_config('tests.published', tests.seed_draft(n => 3)::text, true);
update public.drafts
set status = 'published', approved_at = now(), published_at = now(),
  edition_date = '2026-12-15'
where id = current_setting('tests.published')::uuid;

set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');

-- Approve: status, approval time, decision row, audit row, purge date.
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.draft')::uuid;
  d := public.transition_draft(d.id, 'approve', d.updated_at);
  assert d.status = 'approved', 'approve sets approved';
  assert d.approved_at is not null, 'approve records when';
  assert (
    select count(*) from public.decisions
    where draft_id = d.id and action = 'approve' and from_status = 'needs_review'
      and to_status = 'approved' and editor_id = tests.editor_id()
  ) = 1, 'approve writes one decision row';
  assert exists (
    select 1 from public.audit_log
    where table_name = 'drafts' and row_id = d.id::text and action = 'update'
      and actor = tests.editor_id()::text
  ), 'approve is in the audit log under the editor';
  assert (select text_purge_after from public.candidates where id = d.candidate_id)
    = now() + interval '14 days', 'source text is kept 14 days after the decision';
end
$$;

-- A stale read, a move that is not allowed, an unknown action.
select tests.expect_error(
  $$select public.transition_draft(current_setting('tests.draft')::uuid, 'hold',
    '2000-01-01T00:00:00Z')$$,
  'CH409'
);
select tests.expect_error(
  $$select public.transition_draft(d.id, 'approve', d.updated_at)
    from public.drafts d where d.id = current_setting('tests.draft')::uuid$$,
  'CH422'
);
select tests.expect_error(
  $$select public.transition_draft(d.id, 'publish', d.updated_at)
    from public.drafts d where d.id = current_setting('tests.draft')::uuid$$,
  'CH422'
);
select tests.expect_error(
  $$select public.transition_draft('00000000-0000-4000-8000-0000000000ff', 'hold', now())$$,
  'CH404'
);

-- Reject needs a reason; reopen returns to review and clears the dates.
select tests.expect_error(
  $$select public.transition_draft(d.id, 'reject', d.updated_at, '  ')
    from public.drafts d where d.id = current_setting('tests.draft')::uuid$$,
  'CH422'
);
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.draft')::uuid;
  d := public.transition_draft(d.id, 'reject', d.updated_at, 'Overstates the result.');
  assert d.status = 'rejected', 'reject sets rejected';
  assert (select reason from public.decisions where draft_id = d.id and action = 'reject')
    = 'Overstates the result.', 'the reason is recorded';
  d := public.transition_draft(d.id, 'reopen', d.updated_at);
  assert d.status = 'needs_review', 'reopen returns to review';
  assert d.approved_at is null, 'reopen clears the approval time';
  assert (select text_purge_after from public.candidates where id = d.candidate_id) is null,
    'reopen keeps the source text';
  assert (select count(*) from public.decisions where draft_id = d.id) = 3,
    'every move is recorded';
end
$$;

-- A draft that failed the gate cannot be approved.
select tests.expect_error(
  $$select public.transition_draft(d.id, 'approve', d.updated_at)
    from public.drafts d where d.id = current_setting('tests.failing')::uuid$$,
  'CH422'
);

-- Retract needs a reason and happens once; archive follows.
select tests.expect_error(
  $$select public.transition_draft(d.id, 'retract', d.updated_at)
    from public.drafts d where d.id = current_setting('tests.published')::uuid$$,
  'CH422'
);
do $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = current_setting('tests.published')::uuid;
  d := public.transition_draft(d.id, 'retract', d.updated_at, 'The paper was retracted.');
  assert d.status = 'published' and d.retraction_status = 'retracted',
    'retract marks the story retracted';
  perform tests.expect_error(
    format('select public.transition_draft(%L, %L, %L, %L)', d.id, 'retract',
      d.updated_at, 'Again.'),
    'CH422'
  );
  d := public.transition_draft(d.id, 'archive', d.updated_at);
  assert d.status = 'archived', 'archive sets archived';
end
$$;

-- Ratings: one per editor per draft, 1 to 5.
do $$
declare
  r public.draft_ratings;
begin
  r := public.rate_draft(current_setting('tests.draft')::uuid, 4, 'Clear.');
  r := public.rate_draft(current_setting('tests.draft')::uuid, 5, null);
  assert (select count(*) from public.draft_ratings) = 1, 'a new rating replaces the old';
  assert r.rating = 5 and r.notes is null, 'the latest rating counts';
end
$$;
select tests.expect_error(
  $$select public.rate_draft(current_setting('tests.draft')::uuid, 6)$$,
  '23514'
);

-- Without the second factor, or off the allow list, nothing moves.
select tests.sign_in(tests.editor_id(), 'aal1');
select tests.expect_error(
  $$select public.transition_draft(current_setting('tests.draft')::uuid, 'hold', now())$$,
  'CH401'
);
select tests.expect_error(
  $$select public.rate_draft(current_setting('tests.draft')::uuid, 3)$$,
  'CH401'
);
select tests.sign_in(tests.stranger_id(), 'aal2');
select tests.expect_error(
  $$select public.transition_draft(current_setting('tests.draft')::uuid, 'hold', now())$$,
  'CH401'
);

reset role;
set local role anon;
select tests.expect_error(
  $$select public.transition_draft(current_setting('tests.draft')::uuid, 'hold', now())$$,
  '42501'
);

rollback;
